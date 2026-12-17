#!/usr/bin/env bash
# Comptes de démonstration du realm collector (US-008 AC3) et preuves d'identité jouées par l'API :
#   tools/comptes-demo.sh creer --contexte CONTEXTE     vendeur A, vendeur B, acheteur et admin, mots de passe générés
#                                                        pour la session, écrits dans tools/.session/comptes-demo.json
#   tools/comptes-demo.sh preuves --contexte CONTEXTE   AC3 (comptes présents), US-008 AC6 (rafraîchissement rejoué
#                                                        refusé), US-022 AC6 (OTP exigé de l'admin, pas du vendeur)
# Les mots de passe et les jetons ne sont jamais affichés ni passés en argument.

set -euo pipefail
# shellcheck source=lib.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

usage() {
  sed -n '2,6p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
  exit 2
}

MODE="${1:-}"
shift || true
CONTEXTE=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --contexte) CONTEXTE="${2:-}"; shift 2 ;;
    *) usage ;;
  esac
done
case "$MODE" in creer | preuves) ;; *) usage ;; esac
[ -n "$CONTEXTE" ] || usage
contexte_autorise "$CONTEXTE"

PORT_LOCAL=18181
REALM="collector"
COMPTES="$RACINE_TOOLS/.session/comptes-demo.json"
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
    jq -r '"header = \"Authorization: Bearer \(.access_token)\""' >"$TRAVAIL/admin.conf"
}

api() {
  local methode="$1" chemin="$2"
  shift 2
  curl -fsS --max-time 10 -K "$TRAVAIL/admin.conf" -X "$methode" -H 'Content-Type: application/json' \
    "$@" "http://127.0.0.1:$PORT_LOCAL/admin/realms/$REALM$chemin"
}

id_compte() { api GET "/users?username=$1&exact=true" | jq -r '.[0].id // empty'; }

creer_compte() {
  local nom="$1" role="$2" mdp="$3" id
  id="$(id_compte "$nom")"
  if [ -z "$id" ]; then
    jq -n --arg n "$nom" '{username: $n, enabled: true, email: "\($n)@collector.test", emailVerified: true,
      firstName: "Demo", lastName: $n}' | api POST /users --data-binary @- >/dev/null
    id="$(id_compte "$nom")"
  fi
  jq -n --arg m "$mdp" '{type: "password", value: $m, temporary: false}' |
    api PUT "/users/$id/reset-password" --data-binary @- >/dev/null
  api GET "/roles/$role" | jq -s '.' | api POST "/users/$id/role-mappings/realm" --data-binary @- >/dev/null
  if [ "$role" = admin ]; then
    api GET "/users/$id/credentials" | jq -r '.[] | select(.type == "otp") | .id' | tr -d '\r' |
      while read -r otp; do api DELETE "/users/$id/credentials/$otp" >/dev/null; done
    jq -n '{requiredActions: ["CONFIGURE_TOTP"]}' | api PUT "/users/$id" --data-binary @- >/dev/null
  fi
}

mot_de_passe() { printf '%s' "$(openssl rand -hex 12)Aa1!"; }

creer() {
  mkdir -p "$(dirname "$COMPTES")"
  jq -n --arg a "$(mot_de_passe)" --arg b "$(mot_de_passe)" --arg c "$(mot_de_passe)" --arg d "$(mot_de_passe)" \
    '[{nom: "demo-vendeur-a", role: "vendeur", mdp: $a}, {nom: "demo-vendeur-b", role: "vendeur", mdp: $b},
      {nom: "demo-acheteur", role: "acheteur", mdp: $c}, {nom: "demo-admin", role: "admin", mdp: $d}]' >"$COMPTES"
  while IFS=$'\t' read -r nom role mdp; do
    creer_compte "$nom" "$role" "$mdp"
    journal "compte $nom ($role) prêt"
  done < <(jq -r '.[] | [.nom, .role, .mdp] | @tsv' "$COMPTES")
  journal "mots de passe de la session dans tools/.session/comptes-demo.json (hors dépôt)"
}

ORIGINE=""
REDIRECTION=""
REDIRECTION_URI=""
EMETTEUR="http://127.0.0.1:$PORT_LOCAL"

connexion() {
  local nom="$1" mdp="$2" verificateur defi page action retour code
  verificateur="$(openssl rand -hex 32)"
  defi="$(printf '%s' "$verificateur" | openssl dgst -sha256 -binary | base64 | tr '+/' '-_' | tr -d '=\n\r')"
  page="$(curl -fsS --max-time 10 -D "$TRAVAIL/entetes" \
    "$EMETTEUR/realms/$REALM/protocol/openid-connect/auth?client_id=collector-web&response_type=code&redirect_uri=$REDIRECTION_URI&scope=openid%20profile&state=$(openssl rand -hex 8)&code_challenge=$defi&code_challenge_method=S256")"
  action="$(printf '%s' "$page" | tr '\n' ' ' | grep -o '<form[^>]*id="kc-form-login"[^>]*>' |
    sed -n 's/.*action="\([^"]*\)".*/\1/p' | sed 's/&amp;/\&/g' | sed -E "s|^https?://[^/]+|$EMETTEUR|")"
  [ -n "$action" ] || echec "formulaire de connexion introuvable pour $nom"
  tr -d '\r' <"$TRAVAIL/entetes" | sed -n 's/^[Ss]et-[Cc]ookie: *\([^;]*\).*/\1/p' | paste -sd ';' |
    sed 's/;/; /g; s/.*/header = "Cookie: &"/' >"$TRAVAIL/pot.conf"
  retour="$(printf 'username=%s&password=%s&credentialId=' "$nom" "$mdp" |
    curl -sS --max-time 10 -K "$TRAVAIL/pot.conf" -o "$TRAVAIL/apres-mdp.html" -w '%{http_code} %{redirect_url}' \
      --data-binary @- "$action")"
  code="$(printf '%s' "$retour" | sed -n 's/.*[?&]code=\([^&]*\).*/\1/p')"
  if [ -z "$code" ]; then
    if [[ "${retour#* }" == *"/login-actions/"* ]]; then
      curl -sS --max-time 10 -K "$TRAVAIL/pot.conf" -o "$TRAVAIL/apres-mdp.html" \
        "$(printf '%s' "${retour#* }" | sed -E "s|^https?://[^/]+|$EMETTEUR|")"
    fi
    printf 'etape-suivante HTTP %s %s\n' "${retour%% *}" "$(tr '\n' ' ' <"$TRAVAIL/apres-mdp.html" | grep -oE 'id="(kc-otp-login-form|kc-totp-settings-form|otp|totp)"|name="(otp|totp)"|kc-totp-[a-z-]*|loginTotp[A-Za-z]*|id="kc-page-title"' | sort -u | paste -sd ',')"
    return 0
  fi
  printf 'grant_type=authorization_code&client_id=collector-web&code=%s&redirect_uri=%s&code_verifier=%s' \
    "$code" "$REDIRECTION_URI" "$verificateur" |
    curl -fsS --max-time 10 --data-binary @- "$EMETTEUR/realms/$REALM/protocol/openid-connect/token" >"$TRAVAIL/jetons.json"
  printf 'code-autorisation obtenu\n'
}

rafraichir() {
  printf 'grant_type=refresh_token&client_id=collector-web&refresh_token=%s' "$1" |
    curl -sS --max-time 10 -o "$TRAVAIL/rafraichi.json" -w '%{http_code}' --data-binary @- \
      "$EMETTEUR/realms/$REALM/protocol/openid-connect/token"
}

ROUGES=0
resultat() {
  printf '%-4s %-34s %s\n' "$1" "$2" "$3"
  [ "$1" = ok ] || ROUGES=$((ROUGES + 1))
}

preuves() {
  local mdp_vendeur mdp_admin sortie premier code1 code2 erreur
  [ -f "$COMPTES" ] || echec "comptes de démonstration absents : tools/comptes-demo.sh creer d'abord"
  ORIGINE="$(kc -n identite get deployment keycloak -o jsonpath='{.spec.template.spec.containers[0].env[?(@.name=="KC_HOSTNAME")].value}')"
  REDIRECTION="https://${ORIGINE#https://auth.}/rappel"
  REDIRECTION_URI="$(jq -rn --arg r "$REDIRECTION" '$r | @uri')"

  echo "== US-008 AC3 : comptes du realm $REALM (mots de passe générés pour la session, jamais affichés)"
  api GET "/users?briefRepresentation=false&max=200" | jq -r '.[] | select(.username | startswith("demo-")) |
    [.username, (if .enabled then "actif" else "inactif" end), ((.requiredActions // []) | join(",") | if . == "" then "-" else . end)] | @tsv' |
    sort | tee "$TRAVAIL/comptes.txt"
  while IFS=$'\t' read -r nom role; do
    printf '%s roles=%s\n' "$nom" "$(api GET "/users/$(id_compte "$nom")/role-mappings/realm" | jq -r '[.[].name] | sort | join(",")')"
  done < <(jq -r '.[] | [.nom, .role] | @tsv' "$COMPTES") | tee "$TRAVAIL/roles.txt"
  if [ "$(wc -l <"$TRAVAIL/comptes.txt")" -eq 4 ] && grep -q '^demo-admin roles=.*admin' "$TRAVAIL/roles.txt" &&
    [ "$(grep -c '^demo-vendeur-[ab] roles=.*vendeur' "$TRAVAIL/roles.txt")" -eq 2 ] && grep -q '^demo-acheteur roles=.*acheteur' "$TRAVAIL/roles.txt" &&
    ! git -C "$DEPOT" grep -qF "$(jq -r '.[0].mdp' "$COMPTES")"; then
    resultat ok US-008-AC3 "vendeur A, vendeur B, acheteur et admin présents avec leur rôle ; mot de passe absent du dépôt"
  else
    resultat ko US-008-AC3 "comptes ou rôles inattendus"
  fi

  echo
  echo "== US-022 AC6 : connexion par le flux code + PKCE du client collector-web"
  mdp_vendeur="$(jq -r '.[] | select(.nom == "demo-vendeur-a") | .mdp' "$COMPTES")"
  mdp_admin="$(jq -r '.[] | select(.nom == "demo-admin") | .mdp' "$COMPTES")"
  sortie="$(connexion demo-admin "$mdp_admin")"
  printf 'demo-admin, après le mot de passe : %s\n' "$sortie"
  if [[ "$sortie" == etape-suivante*otp* || "$sortie" == etape-suivante*totp* ]]; then
    resultat ok US-022-AC6-admin "second facteur (OTP) exigé de l'admin après le mot de passe, aucun code d'autorisation"
  else
    resultat ko US-022-AC6-admin "aucun second facteur demandé à l'admin"
  fi
  sortie="$(connexion demo-vendeur-a "$mdp_vendeur")"
  printf 'demo-vendeur-a, après le mot de passe : %s\n' "$sortie"
  if [ "$sortie" = "code-autorisation obtenu" ]; then
    resultat ok US-022-AC6-vendeur "aucun second facteur pour le vendeur : code d'autorisation dès le mot de passe"
  else
    resultat ko US-022-AC6-vendeur "étape inattendue pour le vendeur"
  fi

  echo
  echo "== US-008 AC6 : rotation du jeton de rafraîchissement (jetons jamais affichés)"
  premier="$(jq -r '.refresh_token // empty' "$TRAVAIL/jetons.json" 2>/dev/null || true)"
  if [ -z "$premier" ]; then
    resultat ko US-008-AC6 "aucun jeton de rafraîchissement obtenu pour le vendeur"
    return
  fi
  code1="$(rafraichir "$premier")"
  printf 'premier usage du jeton de rafraîchissement : HTTP %s, nouveau jeton émis : %s\n' "$code1" \
    "$(jq -r 'if (.refresh_token // "") != "" then "oui" else "non" end' "$TRAVAIL/rafraichi.json")"
  code2="$(rafraichir "$premier")"
  erreur="$(jq -r '.error // "-"' "$TRAVAIL/rafraichi.json")"
  printf 'rejeu du même jeton : HTTP %s, erreur %s (%s)\n' "$code2" "$erreur" "$(jq -r '.error_description // "-"' "$TRAVAIL/rafraichi.json")"
  if [ "$code1" = 200 ] && [ "$code2" = 400 ] && [ "$erreur" = invalid_grant ]; then
    resultat ok US-008-AC6 "jeton de rafraîchissement déjà utilisé refusé au rejeu (invalid_grant, rotation)"
  else
    resultat ko US-008-AC6 "rejeu non refusé ou premier usage en échec"
  fi
}

exiger_outils kubectl curl jq openssl base64
ouvrir_keycloak
jeton_admin
if [ "$MODE" = creer ]; then
  creer
  exit 0
fi
{
  printf "# US-008 AC3 et AC6, US-022 AC6 — comptes de démonstration et preuves d'identité par l'API\n"
  printf 'Début %s ; contexte %s ; dépôt %s\n\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$CONTEXTE" "$(git -C "$DEPOT" rev-parse --short HEAD)"
  preuves
  echo
  if [ "$ROUGES" -eq 0 ]; then echo "Tous les contrôles sont verts."; else echo "$ROUGES contrôle(s) rouge(s)."; fi
} 2>&1 | masquer_preuve | { mkdir -p "$DEPOT/docs/mesures/US-008"; tee "$DEPOT/docs/mesures/US-008/identite-api-$(date -u +%Y-%m-%d).txt"; }
