#!/usr/bin/env bash
# Portée des exceptions Trivy par image (SEC-J6-01) : tools/ci/exceptions-cible.sh et tools/ci/verifier-exceptions.sh, sans Docker.
#   bash tools/tests/exceptions-trivy.sh

set -euo pipefail

RACINE="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CIBLE="$RACINE/tools/ci/exceptions-cible.sh"
VERIFIER="$RACINE/tools/ci/verifier-exceptions.sh"
TRAVAIL="$(mktemp -d)"
trap 'rm -rf "$TRAVAIL"' EXIT
ECHECS=0

bloc() {
  local images="$1" id="$2"
  printf '# composant: essai\n'
  [[ -n "$images" ]] && printf '# images: %s\n' "$images"
  printf '# justification: essai\n# mesure: essai\n# validation: Sécurité 2026-12-09, Martin 2026-12-09\n# creee: 2026-12-09\n%s exp:2026-12-23\n\n' "$id"
}

{
  printf '# En-tête\n#   # composant: exemple\n#   CVE-2026-0000 exp:2026-12-04\n\n'
  bloc "" AWS-0053
  bloc "cr.fluentbit.io/fluent/fluent-bit" CVE-2026-1
  bloc "grafana/grafana" CVE-2026-2
  bloc "collector/infra-identite ghcr.io/qvl-collector/keycloak" CVE-2026-3
  bloc "registry.k8s.io/autoscaling/cluster-autoscaler" CVE-2026-1
} > "$TRAVAIL/exceptions"

ids() { bash "$CIBLE" "$TRAVAIL/exceptions" "$@" | { grep -oE '^(CVE|AWS)-[0-9-]+' || true; } | sort -u | tr '\n' ' ' | sed 's/ $//'; }

cas() {
  local attendu="$1" nom="$2" obtenu
  shift 2
  obtenu="$(ids "$@")"
  if [ "$obtenu" = "$attendu" ]; then
    printf 'ok    %s\n' "$nom"
  else
    printf 'ÉCHEC %s : « %s », attendu « %s »\n' "$nom" "$obtenu" "$attendu"
    ECHECS=$((ECHECS + 1))
  fi
}

cas "AWS-0053" "config et fs : blocs sans images seulement"
cas "CVE-2026-1" "Fluent Bit par étiquette et empreinte" "cr.fluentbit.io/fluent/fluent-bit:5.2.1@sha256:8db4e4fc1009fd6dabac7e6a3366ad006ca0c3a140ea938db79044d52964943d"
cas "CVE-2026-2" "Grafana, préfixe docker.io retiré" "docker.io/grafana/grafana:13.3.2-distroless-slim@sha256:1725b68be6b62d7e81c8bee7829b26775b74126647c3d1b19029add4050cb8c5"
cas "CVE-2026-3" "Keycloak de la CI (module infra/identite)" "collector/infra-identite:ci"
cas "CVE-2026-3" "Keycloak publié" "ghcr.io/qvl-collector/keycloak@sha256:0000000000000000000000000000000000000000000000000000000000000000"
cas "CVE-2026-1" "même identifiant, autre image visée" "registry.k8s.io/autoscaling/cluster-autoscaler:v1.35.3"
cas "" "front : aucune exception d'image tierce" "collector/front:ci"
cas "" "service Go publié : aucune" "ghcr.io/qvl-collector/place-de-marche:abc"
cas "" "dépôt voisin non visé" "ghcr.io/autre/keycloak:1"
cas "" "registre local avec port" "localhost:5000/grafana:13"

if bash "$CIBLE" "$TRAVAIL/absent" collector/front:ci | grep -q .; then
  printf 'ÉCHEC fichier absent : sortie non vide\n'; ECHECS=$((ECHECS + 1))
else
  printf 'ok    fichier absent : aucune exception\n'
fi

mkdir -p "$TRAVAIL/depot"
git -C "$TRAVAIL/depot" init -q

verifier() {
  local attendu="$1" nom="$2" message="${4:-}" code=0 sortie
  sortie="$(cd "$TRAVAIL/depot" && AUJOURDHUI=2026-12-10 bash "$VERIFIER" "$3" 2>&1)" || code=$?
  if { [ "$attendu" = ok ] && [ "$code" -eq 0 ]; } || { [ "$attendu" = ko ] && [ "$code" -ne 0 ] && grep -qF "$message" <<<"$sortie"; }; then
    printf 'ok    %s\n' "$nom"
  else
    printf 'ÉCHEC %s : code %s\n%s\n' "$nom" "$code" "$sortie"
    ECHECS=$((ECHECS + 1))
  fi
}

verifier ok "verifier-exceptions accepte le champ images" "$TRAVAIL/exceptions"
printf '# composant: essai\n# images:\n# justification: essai\n# mesure: essai\n# validation: Sécurité 2026-12-09, Martin 2026-12-09\n# creee: 2026-12-09\nCVE-2026-9 exp:2026-12-23\n' > "$TRAVAIL/vide"
verifier ko "verifier-exceptions refuse un champ images vide" "$TRAVAIL/vide" "champ « images » vide"
verifier ok "registre .trivyignore du dépôt valide" "$RACINE/.trivyignore"

if (( ECHECS > 0 )); then
  printf '%d échec(s)\n' "$ECHECS"
  exit 1
fi
printf 'Portée des exceptions Trivy : tous les cas passent.\n'
