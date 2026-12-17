#!/usr/bin/env bash
# Vendeurs de test de la vague de soumissions (US-026 AC4, D13 MT5) : comptes créés juste avant le tir par l'API
# d'administration de Keycloak (port-forward, compte d'amorce lu dans le Secret), puis flux code + PKCE joué en HTTP
# pour chacun ; un jeton d'accès par vendeur (5 min) écrit hors dépôt, jamais affiché ni passé en argument.
#   tests/charge/jetons-vendeurs.sh --contexte CONTEXTE --nombre N --sortie FICHIER [--emetteur URL]
#   tests/charge/jetons-vendeurs.sh --contexte CONTEXTE --retirer
# --emetteur : origine publique de Keycloak (https://auth.<domaine>, par l'ALB) ; par défaut le port-forward (k3d).

set -euo pipefail
# shellcheck source=../../tools/lib.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")/../../tools" && pwd)/lib.sh"

usage() {
  sed -n '5,7p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
  exit 2
}

CONTEXTE=""
NOMBRE=0
SORTIE=""
EMETTEUR=""
RETIRER=0
while [ "$#" -gt 0 ]; do
  case "$1" in
    --contexte) CONTEXTE="${2:-}"; shift 2 ;;
    --nombre) NOMBRE="${2:-}"; shift 2 ;;
    --sortie) SORTIE="${2:-}"; shift 2 ;;
    --emetteur) EMETTEUR="${2:-}"; shift 2 ;;
    --retirer) RETIRER=1; shift ;;
    *) usage ;;
  esac
done
[ -n "$CONTEXTE" ] || usage
contexte_autorise "$CONTEXTE"
[ "$RETIRER" -eq 1 ] || { [[ "$NOMBRE" =~ ^[1-9][0-9]*$ ]] && [ -n "$SORTIE" ]; } || usage
case "$([ -z "$SORTIE" ] || chemin_natif "$(realpath -m "$(dirname "$SORTIE")")")" in
  "" | "$DEPOT"/tools/.session*) ;;
  "$DEPOT"*) echec "fichier de jetons dans le dépôt refusé (MT5) : utiliser tools/.session/ ou un dossier hors dépôt" ;;
esac

PORT_LOCAL=18180
REALM="collector"
PREFIXE="charge-vendeur-"
kc() { kubectl --context "$CONTEXTE" --request-timeout=30s "$@"; }

umask 077
TRAVAIL="$(chemin_natif "$(mktemp -d)")"
PF=""
nettoyer() {
  [ -z "$PF" ] || kill "$PF" 2>/dev/null || true
  rm -rf "$TRAVAIL"
}
trap nettoyer EXIT

ouvrir_keycloak() {
  local limite
  kc -n identite port-forward svc/keycloak "$PORT_LOCAL:8080" >/dev/null 2>&1 &
  PF=$!
  limite=$(($(maintenant) + 30))
  until curl -fs -o "$NUL" --max-time 3 "http://127.0.0.1:$PORT_LOCAL/realms/$REALM"; do
    [ "$(maintenant)" -lt "$limite" ] || echec "Keycloak injoignable par port-forward"
    sleep 1
  done
}

jeton_admin() {
  local mdp
  mdp="$(kc -n identite get secret keycloak -o jsonpath='{.data.KC_BOOTSTRAP_ADMIN_PASSWORD}' | base64 -d)"
  [ -n "$mdp" ] || echec "mot de passe d'amorce de Keycloak introuvable"
  printf 'grant_type=password&client_id=admin-cli&username=amorce&password=%s' "$mdp" |
    curl -fsS --max-time 10 --data-binary @- "http://127.0.0.1:$PORT_LOCAL/realms/master/protocol/openid-connect/token" |
    jq -r '.access_token' >"$TRAVAIL/admin"
  printf 'header = "Authorization: Bearer %s"\n' "$(cat "$TRAVAIL/admin")" >"$TRAVAIL/admin.conf"
}

api() {
  local methode="$1" chemin="$2"
  shift 2
  curl -fsS --max-time 10 -K "$TRAVAIL/admin.conf" -X "$methode" -H 'Content-Type: application/json' \
    "$@" "http://127.0.0.1:$PORT_LOCAL/admin/realms/$REALM$chemin"
}

retirer() {
  local id n=0
  while read -r id; do
    [ -n "$id" ] || continue
    api DELETE "/users/$id" >/dev/null
    n=$((n + 1))
  done < <(api GET "/users?search=$PREFIXE&max=1000&briefRepresentation=true" | jq -r --arg p "$PREFIXE" '.[] | select(.username | startswith($p)) | .id')
  journal "vendeurs de test retirés : $n"
}

creer_vendeur() {
  local nom="$1" mdp="$2" id
  jq -n --arg n "$nom" --arg m "$mdp" '{username: $n, enabled: true, email: "\($n)@collector.test", emailVerified: true,
    firstName: "Charge", lastName: $n, credentials: [{type: "password", value: $m, temporary: false}]}' |
    api POST /users --data-binary @- >/dev/null
  id="$(api GET "/users?username=$nom&exact=true" | jq -r '.[0].id')"
  api POST "/users/$id/role-mappings/realm" --data-binary "@$TRAVAIL/roles.json" >/dev/null
}

jeton_vendeur() {
  local nom="$1" mdp="$2" verificateur defi etat page action retour code
  verificateur="$(openssl rand -hex 32)"
  defi="$(printf '%s' "$verificateur" | openssl dgst -sha256 -binary | base64 | tr '+/' '-_' | tr -d '=\n\r')"
  etat="$(openssl rand -hex 8)"
  page="$(curl -fsS --max-time 10 -D "$TRAVAIL/entetes" \
    "$EMETTEUR/realms/$REALM/protocol/openid-connect/auth?client_id=collector-web&response_type=code&redirect_uri=$REDIRECTION_URI&scope=openid%20profile&state=$etat&code_challenge=$defi&code_challenge_method=S256")"
  action="$(printf '%s' "$page" | tr '\n' ' ' | grep -o '<form[^>]*id="kc-form-login"[^>]*>' |
    sed -n 's/.*action="\([^"]*\)".*/\1/p' | sed 's/&amp;/\&/g' | sed -E "s|^https?://[^/]+|$EMETTEUR|")"
  [ -n "$action" ] || echec "formulaire de connexion introuvable pour $nom"
  tr -d '\r' <"$TRAVAIL/entetes" | sed -n 's/^[Ss]et-[Cc]ookie: *\([^;]*\).*/\1/p' | paste -sd ';' |
    sed 's/;/; /g; s/.*/header = "Cookie: &"/' >"$TRAVAIL/pot.conf"
  retour="$(printf 'username=%s&password=%s&credentialId=' "$nom" "$mdp" |
    curl -sS --max-time 10 -K "$TRAVAIL/pot.conf" -o "$NUL" -w '%{redirect_url}' --data-binary @- "$action")"
  code="$(printf '%s' "$retour" | sed -n 's/.*[?&]code=\([^&]*\).*/\1/p')"
  [ -n "$code" ] && [[ "$retour" == "$REDIRECTION"* ]] || echec "aucun code d'autorisation pour $nom"
  printf 'grant_type=authorization_code&client_id=collector-web&code=%s&redirect_uri=%s&code_verifier=%s' \
    "$code" "$REDIRECTION_URI" "$verificateur" |
    curl -fsS --max-time 10 --data-binary @- "$EMETTEUR/realms/$REALM/protocol/openid-connect/token" |
    jq -c --arg n "$nom" '{vendeur: $n, jeton: .access_token}'
}

exiger_outils kubectl curl jq openssl base64
ouvrir_keycloak
jeton_admin
if [ "$RETIRER" -eq 1 ]; then
  retirer
  exit 0
fi

ORIGINE="$(kc -n identite get deployment keycloak -o jsonpath='{.spec.template.spec.containers[0].env[?(@.name=="KC_HOSTNAME")].value}')"
DOMAINE_SITE="${ORIGINE#https://auth.}"
REDIRECTION="https://$DOMAINE_SITE/rappel"
REDIRECTION_URI="$(jq -rn --arg r "$REDIRECTION" '$r | @uri')"
EMETTEUR="${EMETTEUR:-http://127.0.0.1:$PORT_LOCAL}"
EMETTEUR="${EMETTEUR%/}"
{ api GET /roles/vendeur; api GET /roles/acheteur; } | jq -s '.' >"$TRAVAIL/roles.json"

SERIE="$(date -u +%H%M%S)"
mkdir -p "$(dirname "$SORTIE")"
: >"$TRAVAIL/jetons.jsonl"
(umask 077 && : >"$TRAVAIL/vendeurs")
for i in $(seq 1 "$NOMBRE"); do
  nom="$PREFIXE$SERIE-$i"
  jeton_admin
  mdp="$(openssl rand -hex 16)"
  creer_vendeur "$nom" "$mdp"
  printf '%s %s\n' "$nom" "$mdp" >>"$TRAVAIL/vendeurs"
done
while read -r -u 3 nom mdp; do
  jeton_vendeur "$nom" "$mdp" >>"$TRAVAIL/jetons.jsonl"
done 3<"$TRAVAIL/vendeurs"
rm -f "$TRAVAIL/vendeurs"
unset mdp
jq -s '.' "$TRAVAIL/jetons.jsonl" >"$SORTIE"
journal "$NOMBRE vendeurs de test prêts, jetons d'accès (5 min) dans $(basename "$SORTIE") ; retrait : --retirer"
