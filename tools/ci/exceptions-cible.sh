#!/usr/bin/env bash
# Exceptions de .trivyignore applicables à une analyse (SEC-J6-01), écrites sur la sortie standard au format de Trivy.
# Usage : tools/ci/exceptions-cible.sh <fichier> [image]
#   avec une image : seuls les blocs dont le champ « images » cite son dépôt (sans étiquette, sans empreinte, sans docker.io/)
#   sans image     : seuls les blocs sans champ « images » (analyses config et fs)

set -euo pipefail

FICHIER="${1:?fichier des exceptions attendu}"
IMAGE="${2:-}"

depot() {
  local ref="${1%%@*}" dernier
  dernier="${ref##*/}"
  [[ "$dernier" == *:* ]] && ref="${ref%:*}"
  ref="${ref#docker.io/}"
  ref="${ref#index.docker.io/}"
  printf '%s\n' "${ref#library/}"
}

DEPOT=""
[[ -n "$IMAGE" ]] && DEPOT="$(depot "$IMAGE")"

[[ -f "$FICHIER" ]] || exit 0

tr -d '\r' < "$FICHIER" | awk -v depot="$DEPOT" '
  BEGIN { RS = ""; ORS = "\n\n" }
  {
    vise = 0; cite = 0
    n = split($0, lignes, "\n")
    for (i = 1; i <= n; i++) {
      if (lignes[i] ~ /^#[ \t]*images:/) {
        vise = 1
        liste = lignes[i]
        sub(/^#[ \t]*images:[ \t]*/, "", liste)
        m = split(liste, depots, /[ \t]+/)
        for (j = 1; j <= m; j++) if (depots[j] != "" && depots[j] == depot) cite = 1
      }
    }
    if ((depot == "" && !vise) || (depot != "" && cite)) print
  }
'
