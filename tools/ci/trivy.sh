#!/usr/bin/env bash
# Porte Trivy (D10, ES-05, US-003 AC3 et AC5) : analyse, rapport SARIF, compteurs I6, décision bloquante.
#
# Usage : tools/ci/trivy.sh <fs|config|image> <cible> <nom>
#   fs      dépendances d'un verrou (web/) ; bloque une vulnérabilité critique ou élevée corrigeable
#   config  configuration en code (infra/, Dockerfile, manifests, charts) ; bloque une mauvaise configuration critique ou élevée
#           un chart accompagné de valeurs-*.yaml est rendu par helm avec chacun de ces fichiers (images de tools/ci/images.txt
#           à des empreintes fictives) puis analysé rendu ; un chart que Trivy saute (« Skipping chart ») fait échouer la porte
#   image   image construite ; bloque une vulnérabilité critique ou élevée corrigeable et tout secret embarqué
# Exceptions : .trivyignore (validé par tools/ci/verifier-exceptions.sh), restreint à la cible par tools/ci/exceptions-cible.sh :
#   une image ne reçoit que les blocs dont le champ « images » cite son dépôt ; config et fs, que les blocs sans ce champ.
# Journal public : seuls des compteurs sont affichés (MQ5) ; le détail part dans l'onglet sécurité (SARIF).

set -euo pipefail
export MSYS_NO_PATHCONV=1

MODE="${1:?mode attendu : fs, config ou image}"
CIBLE="${2:?cible attendue}"
NOM="${3:?nom de rapport attendu}"

RACINE="$(git rev-parse --show-toplevel)"
cd "$RACINE"
mkdir -p rapports .cache/trivy
chmod 0777 rapports

case "$MODE" in
  fs) ARGS=(fs --scanners vuln) ;;
  config) ARGS=(config --skip-dirs sandbox --skip-dirs rapports --skip-dirs .cache --skip-dirs node_modules) ;;
  image) ARGS=(image --scanners "vuln,secret") ;;
  *) echo "mode inconnu : $MODE" >&2; exit 2 ;;
esac

TRIVY=(docker compose -f tools/ci/outils.yml run --rm -T trivy)
JSON="rapports/trivy-$NOM.json"
EXCEPTIONS="rapports/trivyignore-$NOM"
RENDU="rapports/rendu-$NOM"
JOURNAL="rapports/trivy-$NOM.log"

if [[ "$MODE" == image ]]; then
  bash tools/ci/exceptions-cible.sh .trivyignore "$CIBLE" > "$EXCEPTIONS"
else
  bash tools/ci/exceptions-cible.sh .trivyignore > "$EXCEPTIONS"
fi

rendre_charts() {
  local chart relatif valeurs fichier
  local -a empreintes=()
  while IFS='|' read -r image _; do
    [[ -n "$image" ]] && empreintes+=(--set "images.$image=ghcr.io/qvl-collector/$image@sha256:$(printf '%064d' 0)")
  done < tools/ci/images.txt
  rm -rf "$RENDU"
  mkdir -p "$RENDU"
  while IFS= read -r chart; do
    chart="${chart%/Chart.yaml}"
    compgen -G "$chart/valeurs-*.yaml" > /dev/null || continue
    relatif="${chart#"$CIBLE"/}"
    ARGS+=(--skip-dirs "$relatif")
    for valeurs in "$chart"/valeurs-*.yaml; do
      fichier="$RENDU/${relatif//\//-}-$(basename "$valeurs")"
      helm template collector "$chart" -f "$valeurs" "${empreintes[@]}" > "$fichier"
    done
  done < <(find "$CIBLE" -name Chart.yaml -not -path '*/sandbox/*' -not -path '*/node_modules/*' -not -path '*/rapports/*' -not -path '*/.cache/*' | sort)
}

analyser() {
  if ! "${TRIVY[@]}" "$@" 2> "$JOURNAL"; then
    cat "$JOURNAL" >&2
    exit 1
  fi
  if grep -q "Skipping chart" "$JOURNAL"; then
    grep "Skipping chart" "$JOURNAL" | sed -E 's/.*(file_path="[^"]*").*/::error::Trivy config : chart non analysé (Skipping chart) \1/'
    exit 1
  fi
}

if [[ "$MODE" == config ]]; then
  rendre_charts
  analyser "${ARGS[@]}" --ignorefile "/$EXCEPTIONS" --format json --output "/$JSON.depot" "$CIBLE"
  if compgen -G "$RENDU/*.yaml" > /dev/null; then
    analyser config --ignorefile "/$EXCEPTIONS" --format json --output "/$JSON.rendu" "/$RENDU"
    jq -s '.[0] + {Results: ([.[].Results // []] | add)}' "$JSON.depot" "$JSON.rendu" > "$JSON"
  else
    mv "$JSON.depot" "$JSON"
  fi
  rm -rf "$RENDU" "$JSON.depot" "$JSON.rendu" "$JOURNAL"
else
  "${TRIVY[@]}" "${ARGS[@]}" --quiet --ignorefile "/$EXCEPTIONS" --format json --output "/$JSON" "$CIBLE"
fi
"${TRIVY[@]}" convert --quiet --format sarif --output "/rapports/trivy-$NOM.sarif" "/$JSON"

jq --arg outil "trivy-$NOM" '
  def par_severite: group_by(.Severity) | map({key: .[0].Severity, value: length}) | from_entries;
  def grave: .Severity == "CRITICAL" or .Severity == "HIGH";
  [.Results[]?.Vulnerabilities[]?] as $v
  | [.Results[]?.Misconfigurations[]? | select(.Status == "FAIL")] as $m
  | [.Results[]?.Secrets[]?] as $s
  | {
      outil: $outil,
      vulnerabilites: ($v | par_severite),
      vulnerabilites_bloquantes: ([$v[] | select(grave and ((.FixedVersion // "") != ""))] | length),
      mauvaises_configurations: ($m | par_severite),
      mauvaises_configurations_bloquantes: ([$m[] | select(grave)] | length),
      secrets: ($s | length)
    }
  | .bloquants = .vulnerabilites_bloquantes + .mauvaises_configurations_bloquantes + .secrets
' < "$JSON" > "rapports/i6-trivy-$NOM.json"

cat "rapports/i6-trivy-$NOM.json"
BLOQUANTS="$(jq '.bloquants' < "rapports/i6-trivy-$NOM.json")"
rm -f "$JSON" "$EXCEPTIONS"

if (( BLOQUANTS > 0 )); then
  echo "::error::Trivy ($MODE, $NOM) : $BLOQUANTS constat(s) bloquant(s) ; détail dans l'onglet sécurité du dépôt"
  exit 1
fi
echo "Trivy ($MODE, $NOM) : aucun constat bloquant."
