#!/usr/bin/env bash
# Cas positifs et négatifs de tools/relire-rapports.sh (relecture MT7, US-016 AC7), sans AWS ni cluster.
#   bash tools/tests/relire-rapports.sh

set -euo pipefail

SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/relire-rapports.sh"
TRAVAIL="$(mktemp -d)"
trap 'rm -rf "$TRAVAIL"' EXIT
ECHECS=0

verifier() {
  local nom="$1" contenu="$2" attendu="$3" fichier="$TRAVAIL/$1.md" code=0 sortie
  printf '%s\n' "$contenu" >"$fichier"
  sortie="$(bash "$SCRIPT" "$fichier" 2>&1)" || code=$?
  if [ "$code" = "$attendu" ] && ! grep -qF -- "$4" <<<"$sortie"; then
    printf 'ok    %s\n' "$nom"
  else
    printf 'ÉCHEC %s : code %s, attendu %s\n%s\n' "$nom" "$code" "$attendu" "$sortie"
    ECHECS=$((ECHECS + 1))
  fi
}

ENTETE="ey""JhbGciOiJSUzI1NiJ9"
CHARGE="ey""JzdWIiOiJhY2hldGV1ciJ9"
JWT="$ENTETE.$CHARGE.c2lnbmF0dXJl"
CLE_AWS="AKI""AABCDEFGHIJKLMNOP"
VALEUR_BEARER="abcd""efgh12345678"
MOT_DE_PASSE="Sup3r""S3cret"
URL_BASE="postgres://marche_execution:""motdepasse1@hote:5432/marche"
verifier propre "p95 101,3 ms ; poste <ip>/32 ; nœud ip-<ip-privee>.ec2.internal ; k6 2.4.0 ; v1.35.9" 0 "CONSTAT"
verifier ip-privees "10.30.24.138 172.20.0.10 192.168.1.31 127.0.0.1 169.254.169.254" 0 "CONSTAT"
verifier ip-publique "tir depuis 203.0.113.7" 1 "203.0.113.7"
verifier jwt "token=$JWT" 1 "$JWT"
verifier bearer "Authorization: Bearer $VALEUR_BEARER" 1 "$VALEUR_BEARER"
verifier bearer-masque "Authorization: Bearer <jeton>" 0 "CONSTAT"
verifier url-identifiants "$URL_BASE" 1 "motdepasse1"
verifier url-masquee "postgres://<identifiants>@hote:5432/marche" 0 "CONSTAT"
verifier mot-de-passe "password: \"$MOT_DE_PASSE\"" 1 "$MOT_DE_PASSE"
verifier aws-cle "$CLE_AWS" 1 "$CLE_AWS"
verifier presignee-masquee "?X-Amz-Credential=<masque>&X-Amz-Signature=<masque>" 0 "CONSTAT"

DONNEES="$(printf '{"event":"param","data":{"cible":"https://198.51.100.9/"}}' | gzip -c | base64 | tr -d '\n')"
printf '<html><script id="data" type="application/json; charset=utf-8; gzip; base64">%s</script></html>\n' "$DONNEES" >"$TRAVAIL/rapport.html"
code=0
sortie="$(bash "$SCRIPT" "$TRAVAIL/rapport.html" 2>&1)" || code=$?
if [ "$code" = 1 ] && grep -q 'donnees-k6.*ip-publique.*198\.51\.x\.x' <<<"$sortie" && ! grep -qF "198.51.100.9" <<<"$sortie"; then
  printf 'ok    %s\n' html-donnees-compressees
else
  printf 'ÉCHEC html-donnees-compressees : code %s\n%s\n' "$code" "$sortie"
  ECHECS=$((ECHECS + 1))
fi

[ "$ECHECS" -eq 0 ] || exit 1
