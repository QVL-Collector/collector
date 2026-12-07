#!/usr/bin/env bash
# Masquage de seconde couche de Fluent Bit (US-014 AC5, MO3), sans cluster : le script Lua de
# infra/observabilite/tiers/journaux.yaml traite un enregistrement d'essai dans l'image Fluent Bit épinglée.
#   bash tools/tests/masquage-journaux.sh

set -euo pipefail
export MSYS_NO_PATHCONV=1

RACINE="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
VALEURS="$RACINE/infra/observabilite/tiers/journaux.yaml"
IMAGE="$(awk '/^  repository:/ { r = $2 } /^  tag:/ { t = $2 } /^  digest:/ { d = $2 } END { print r ":" t "@" d }' "$VALEURS")"
TRAVAIL="$(mktemp -d)"
trap 'rm -rf "$TRAVAIL"' EXIT
ECHECS=0

awk '/^  collector\.lua: \|$/ { garder = 1; next } garder && /^[^ ]/ { garder = 0 } garder { sub(/^    /, ""); print }' \
  "$VALEURS" >"$TRAVAIL/collector.lua"
DOSSIER="$TRAVAIL"
command -v cygpath >/dev/null 2>&1 && DOSSIER="$(cygpath -m "$TRAVAIL")"

ENTREE="$(jq -cn '{
  journal: {
    msg: "corps {\"password\":\"piege01\"} et {\"Password\" : \"piege02\"} client {\"client_secret\":\"piege03\"}",
    panic: "{Login:bob Password:piege04} puis Password: piege05",
    password: "piege06",
    client_secret: "piege07",
    entetes: { Authorization: "Basic piege08", Accept: "application/json" },
    url: "/connexion?password=piege09&suite=1",
    service: "controle",
    event: "commande.validee"
  }
}' | tr -d '\r')"

SORTIE="$(docker run --rm -v "$DOSSIER:/t:ro" "$IMAGE" -q \
  -i dummy -p "dummy=$ENTREE" -p samples=1 \
  -F lua -m '*' -p script=/t/collector.lua -p call=collector \
  -o stdout -m '*' -p format=json_lines \
  -o exit -m '*' -p flush_count=1 2>&1 | tr -d '\r' | grep '^{' | head -n 1)"

cas() {
  local nom="$1" filtre="$2"
  if printf '%s' "$SORTIE" | jq -e "$filtre" >/dev/null 2>&1; then
    printf 'ok    %s\n' "$nom"
  else
    printf 'ÉCHEC %s\n' "$nom"
    ECHECS=$((ECHECS + 1))
  fi
}

[ -n "$SORTIE" ] || { echo "ÉCHEC aucune sortie de Fluent Bit"; exit 1; }

for n in 01 02 03 04 05 06 07 08 09; do
  cas "valeur piégée piege$n absente" "tostring | contains(\"piege$n\") | not"
done
cas "JSON dans un texte : \"password\":\"…\"" '.journal.msg | contains("\"password\":\"[masqué]\"")'
cas "JSON dans un texte, clé composée : \"client_secret\":\"…\"" '.journal.msg | contains("\"client_secret\":\"[masqué]\"")'
cas "structure Go : Password:…" '.journal.panic | contains("Password:[masqué]")'
cas "champ JSON à clé sensible : journal.password" '.journal.password == "[masqué]"'
cas "champ JSON à clé sensible : journal.client_secret" '.journal.client_secret == "[masqué]"'
cas "champ imbriqué à clé sensible : Authorization" '.journal.entetes.Authorization == "[masqué]"'
cas "paramètre d'URL password=" '.journal.url == "/connexion?password=[masqué]&suite=1"'
cas "champ ordinaire conservé : service" '.journal.service == "controle" and .journal.event == "commande.validee"'
cas "champ voisin conservé : Accept" '.journal.entetes.Accept == "application/json"'
cas "classe app posée" '.classe == "app"'

[ "$ECHECS" -eq 0 ] || { echo "$ECHECS cas en échec"; exit 1; }
echo "masquage de seconde couche : tous les cas passent"
