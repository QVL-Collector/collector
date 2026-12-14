#!/usr/bin/env bash
# Contrôle du realm (US-008 AC8) : tools/ci/verifier-realm.sh sur des realms fictifs, un conforme et un fautif par règle.
#   bash tools/tests/verifier-realm.sh

set -euo pipefail

RACINE="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
VERIFIER="$RACINE/tools/ci/verifier-realm.sh"
TRAVAIL="$(mktemp -d)"
trap 'rm -rf "$TRAVAIL"' EXIT
ECHECS=0

CONFORME='{
  "realm": "essai",
  "clients": [
    {
      "clientId": "web",
      "publicClient": true,
      "redirectUris": ["https://${DOMAINE:collector.example.org}/rappel", "https://localhost:5173/rappel"],
      "webOrigins": ["https://${DOMAINE:collector.example.org}", "https://localhost:5173"],
      "implicitFlowEnabled": false,
      "directAccessGrantsEnabled": false,
      "fullScopeAllowed": false,
      "attributes": {"post.logout.redirect.uris": "https://collector.example.org/##https://localhost:5173/"}
    },
    {
      "clientId": "service",
      "publicClient": false,
      "clientAuthenticatorType": "client-secret",
      "secret": "${SECRET_CLIENT_SERVICE}",
      "redirectUris": [],
      "webOrigins": [],
      "implicitFlowEnabled": false,
      "directAccessGrantsEnabled": false,
      "fullScopeAllowed": false,
      "attributes": {"client.secret.creation.time": "1700000000"}
    }
  ],
  "passwordPolicy": "length(12)",
  "users": [{"username": "service-account-service", "serviceAccountClientId": "service"}]
}'

printf '%s' "$CONFORME" > "$TRAVAIL/conforme.json"

cas() {
  local attendu="$1" nom="$2" filtre="$3" message="${4:-}" code=0 sortie
  jq "$filtre" "$TRAVAIL/conforme.json" > "$TRAVAIL/realm.json"
  sortie="$(bash "$VERIFIER" "$TRAVAIL/realm.json" 2>&1)" || code=$?
  if { [ "$attendu" = ok ] && [ "$code" -eq 0 ]; } || { [ "$attendu" = ko ] && [ "$code" -eq 1 ] && grep -qF "$message" <<<"$sortie"; }; then
    printf 'ok    %s\n' "$nom"
  else
    printf 'ÉCHEC %s : code %s\n%s\n' "$nom" "$code" "$sortie"
    ECHECS=$((ECHECS + 1))
  fi
}

cas ok "realm conforme" '.'
cas ko "redirection joker seul" '.clients[0].redirectUris += ["*"]' "URI de redirection non exacte « * »"
cas ko "redirection chemin terminant par *" '.clients[0].redirectUris = ["https://collector.example.org/*"]' "URI de redirection non exacte"
cas ko "redirection hôte à joker" '.clients[0].redirectUris = ["https://*.example.org/rappel"]' "URI de redirection non exacte"
cas ko "redirection « + »" '.clients[0].redirectUris = ["+"]' "URI de redirection non exacte « + »"
cas ko "redirection http" '.clients[0].redirectUris = ["http://collector.example.org/rappel"]' "URI de redirection non exacte"
cas ko "redirection relative" '.clients[0].redirectUris = ["/rappel"]' "URI de redirection non exacte"
cas ko "redirection avec requête" '.clients[0].redirectUris = ["https://collector.example.org/rappel?x=1"]' "URI de redirection non exacte"
cas ko "redirection à renvoi sans défaut" '.clients[0].redirectUris = ["${ORIGINE}/rappel"]' "URI de redirection non exacte"
cas ko "redirection dont le défaut est un joker" '.clients[0].redirectUris = ["https://${DOMAINE:*}/rappel"]' "URI de redirection non exacte"
cas ko "retour après déconnexion joker" '.clients[0].attributes["post.logout.redirect.uris"] = "https://collector.example.org/##*"' "URI de retour après déconnexion non exacte « * »"
cas ko "origine joker" '.clients[0].webOrigins += ["*"]' "origine non exacte « * »"
cas ko "origine « + »" '.clients[0].webOrigins = ["+"]' "origine non exacte « + »"
cas ko "origine avec chemin" '.clients[0].webOrigins = ["https://collector.example.org/"]' "origine non exacte"
cas ko "flux implicite actif" '.clients[0].implicitFlowEnabled = true' "web : flux implicite non désactivé"
cas ko "flux implicite absent" 'del(.clients[1].implicitFlowEnabled)' "service : flux implicite non désactivé"
cas ko "flux « mot de passe » actif" '.clients[0].directAccessGrantsEnabled = true' "web : flux « mot de passe » non désactivé"
cas ko "flux « mot de passe » absent" 'del(.clients[0].directAccessGrantsEnabled)' "flux « mot de passe » non désactivé"
cas ko "Full scope allowed actif" '.clients[1].fullScopeAllowed = true' "service : Full scope allowed non désactivé"
cas ko "Full scope allowed absent (vrai par défaut)" 'del(.clients[0].fullScopeAllowed)' "web : Full scope allowed non désactivé"
cas ko "secret de client en clair" '.clients[1].secret = "s3cr3t-en-clair"' "secret en clair : clients.1.secret"
cas ko "secret à valeur par défaut" '.clients[1].secret = "${SECRET_CLIENT_SERVICE:s3cr3t}"' "secret en clair : clients.1.secret"
cas ko "secret de fournisseur d'identité" '.identityProviders = [{"alias": "idp", "config": {"clientSecret": "abc"}}]' "secret en clair : identityProviders.0.config.clientSecret"
cas ko "mot de passe SMTP" '.smtpServer = {"password": "abc"}' "secret en clair : smtpServer.password"
cas ko "clé privée d'un composant" '.components = {"org.keycloak.keys.KeyProvider": [{"config": {"privateKey": ["MIIE"]}}]}' "secret en clair : components.org.keycloak.keys.KeyProvider.0.config.privateKey.0"
cas ko "identifiants d'utilisateur versionnés" '.users[0].credentials = [{"type": "password", "value": "abc"}]' "identifiants versionnés"
cas ok "secret vide accepté" '.clients[1].secret = ""'

if bash "$VERIFIER" "$TRAVAIL/absent.json" > /dev/null 2>&1; then
  printf 'ÉCHEC realm absent : accepté\n'; ECHECS=$((ECHECS + 1))
else
  printf 'ok    realm absent : refusé\n'
fi

if bash "$VERIFIER" > /dev/null; then
  printf 'ok    realm collector du dépôt conforme\n'
else
  printf 'ÉCHEC realm collector du dépôt refusé\n'; ECHECS=$((ECHECS + 1))
fi

if (( ECHECS > 0 )); then
  printf '%d échec(s)\n' "$ECHECS"
  exit 1
fi
printf 'Contrôle du realm : tous les cas passent.\n'
