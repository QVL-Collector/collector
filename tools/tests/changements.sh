#!/usr/bin/env bash
set -euo pipefail

SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../ci" && pwd)/changements.sh"
TEMPORAIRE="$(mktemp -d)"
trap 'rm -rf "$TEMPORAIRE"' EXIT
ECHECS=0

DEPOT="$TEMPORAIRE/depot"
TOUS='["services/catalogue","services/interactions","services/place-de-marche","libs/commun","infra/identite"]'

g() { git -C "$DEPOT" -c core.autocrlf=false -c user.name=test -c user.email=test@example.invalid -c commit.gpgsign=false "$@"; }

ecrire() {
  local chemin
  for chemin in "$@"; do
    mkdir -p "$DEPOT/$(dirname "$chemin")"
    printf '%s\n' "$RANDOM$RANDOM" >> "$DEPOT/$chemin"
  done
}

git init -q -b main "$DEPOT"
ecrire tools/ci/changements.sh README.md web/package.json web/package-lock.json \
  services/catalogue/go.mod services/interactions/go.mod services/place-de-marche/go.mod \
  libs/commun/go.mod infra/identite/go.mod infra/k8s/base.yaml
cp "$SCRIPT" "$DEPOT/tools/ci/changements.sh"
g add -A
g commit -q -m base
g tag socle

filtrer() {
  (cd "$DEPOT" && env -u GITHUB_OUTPUT -u GITHUB_STEP_SUMMARY "$@" bash tools/ci/changements.sh 2>/dev/null) | tr -d '\r' | paste -sd' ' -
}

attendu() {
  printf 'modules_go=%s go=%s web=%s outillage=%s analyse=%s' "$1" "$2" "$3" "$4" "$5"
}

verifier() {
  local nom="$1" obtenu="$2" voulu="$3"
  if [ "$obtenu" = "$voulu" ]; then
    printf 'ok    %s\n' "$nom"
  else
    printf 'ÉCHEC %s : « %s », attendu « %s »\n' "$nom" "$obtenu" "$voulu"
    ECHECS=$((ECHECS + 1))
  fi
}

cas() {
  local nom="$1" voulu="$2"
  shift 2
  g checkout -q -B cas socle
  ecrire "$@"
  g add -A
  g commit -q -m cas
  verifier "$nom" "$(filtrer EVENEMENT=pull_request BASE=socle TETE=cas)" "$voulu"
}

cas "documentation seule : aucun job" "$(attendu '[]' false false false false)" \
  docs/a.md backlog/US-999.md presentation/plan.txt
cas "documentation d'un service : module testé, sans analyse" "$(attendu '["services/catalogue"]' true false false false)" \
  services/catalogue/README.md
cas "front seul" "$(attendu '[]' false true false true)" web/src/a.ts
cas "service isolé" "$(attendu '["services/catalogue"]' true false false true)" services/catalogue/main.go
cas "service amont de place-de-marche" "$(attendu '["services/interactions","services/place-de-marche"]' true false false true)" \
  services/interactions/main.go
cas "module d'infra amont de place-de-marche" "$(attendu '["services/place-de-marche","infra/identite"]' true false false true)" \
  infra/identite/main.go
cas "bibliothèque partagée : tous les modules Go" "$(attendu "$TOUS" true false false true)" libs/commun/a.go
cas "contrat : tous les modules Go et le front" "$(attendu "$TOUS" true true false true)" contracts/messages/a.json
cas "workflow : tout" "$(attendu "$TOUS" true true true true)" .github/workflows/ci.yml
cas "outillage de CI : tout" "$(attendu "$TOUS" true true true true)" tools/ci/autre.sh
cas "hook git : tout" "$(attendu "$TOUS" true true true true)" tools/git-hooks/pre-commit
cas "configuration golangci : tout" "$(attendu "$TOUS" true true true true)" .golangci.yml
cas "script hors CI : outillage seul" "$(attendu '[]' false false true true)" tools/up.sh
cas "script shell ailleurs : outillage seul" "$(attendu '[]' false false true true)" sandbox/XP01/lancer.sh
cas "manifeste k8s : outillage sans module Go" "$(attendu '[]' false false true true)" infra/k8s/base.yaml
cas "observabilité : outillage sans module Go" "$(attendu '[]' false false true true)" infra/observabilite/values.yaml
cas "fichier racine hors documentation : analyse seule" "$(attendu '[]' false false false true)" .gitignore

g checkout -q -B cas socle
ecrire docs/b.md
g add -A
g commit -q -m cas
g checkout -q -B evolue socle
ecrire web/src/b.ts services/catalogue/b.go
g add -A
g commit -q -m evolue
g checkout -q cas
verifier "diff depuis la base commune : changements de main ignorés" \
  "$(filtrer EVENEMENT=pull_request BASE=evolue TETE=cas)" "$(attendu '[]' false false false false)"

for evenement in push schedule workflow_dispatch; do
  verifier "$evenement : tout" "$(filtrer EVENEMENT="$evenement")" "$(attendu "$TOUS" true true true true)"
done

SORTIE="$TEMPORAIRE/sortie"
RESUME="$TEMPORAIRE/resume"
(cd "$DEPOT" && EVENEMENT=push GITHUB_OUTPUT="$SORTIE" GITHUB_STEP_SUMMARY="$RESUME" bash tools/ci/changements.sh >/dev/null)
verifier "sorties écrites dans GITHUB_OUTPUT" "$(tr -d '\r' < "$SORTIE" | paste -sd' ' -)" "$(attendu "$TOUS" true true true true)"
verifier "résumé écrit dans GITHUB_STEP_SUMMARY" "$(grep -c '^| ' "$RESUME")" 5

echoue() { if (cd "$DEPOT" && env -u GITHUB_OUTPUT "$@" bash tools/ci/changements.sh >/dev/null 2>&1); then printf non; else printf oui; fi; }

verifier "pull_request sans BASE refusé" "$(echoue EVENEMENT=pull_request TETE=cas)" oui
verifier "pull_request sans TETE refusé" "$(echoue EVENEMENT=pull_request BASE=socle)" oui
verifier "base inconnue refusée" "$(echoue EVENEMENT=pull_request BASE=0000000000000000000000000000000000000000 TETE=cas)" oui

g checkout -q -B cas socle
rm "$DEPOT/web/package-lock.json"
g add -A
g commit -q -m cas
verifier "front absent : web=false même si un contrat change" \
  "$(cd "$DEPOT" && ecrire contracts/a.json && g add -A && g commit -q -m contrat && filtrer EVENEMENT=pull_request BASE=socle TETE=cas)" \
  "$(attendu "$TOUS" true false false true)"

g checkout -q -B cas socle
ecrire services/Mauvais/go.mod
g add -A
g commit -q -m cas
verifier "nom de module invalide refusé" "$(echoue EVENEMENT=push)" oui

if [ "$ECHECS" -gt 0 ]; then
  printf '%s échec(s)\n' "$ECHECS"
  exit 1
fi
printf 'tous les cas passent\n'
