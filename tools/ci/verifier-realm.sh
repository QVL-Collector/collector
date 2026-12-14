#!/usr/bin/env bash
# Contrôle du JSON du realm versionné (US-008 AC8, D06) : échoue au premier écart sur l'un des clients.
#   bash tools/ci/verifier-realm.sh [infra/identite/realm-collector.json]
#
# Règles, appliquées à chaque client du JSON sans exception :
#   - redirectUris et attribut post.logout.redirect.uris (séparés par ##) : URI https exactes,
#     hôte, port facultatif, chemin sans joker, sans « + », sans requête ni fragment ;
#   - webOrigins : origines https exactes (schéma, hôte, port facultatif), ni « * » ni « + » ;
#   - implicitFlowEnabled, directAccessGrantsEnabled (flux « mot de passe ») et fullScopeAllowed
#     explicitement à false : absents, Keycloak applique ses valeurs par défaut (fullScopeAllowed vaut true) ;
#   - secrets : toute chaîne du realm dont la clé finit par secret, password, privateKey, secretData ou
#     credentialData est vide ou un renvoi entier ${VARIABLE} sans valeur par défaut, résolu à l'import ;
#     aucun users[].credentials versionné.
# Les renvois ${VARIABLE:défaut} des URI sont remplacés par leur valeur par défaut avant contrôle ;
# un renvoi sans valeur par défaut dans une URI n'est pas vérifiable, donc refusé.
# Clients intégrés de Keycloak (account, admin-cli, broker, realm-management, security-admin-console,
# account-console) : créés par Keycloak à l'import, ils ne sont pas versionnés ; s'ils l'étaient,
# ils seraient soumis aux mêmes règles (admin-cli devrait alors désactiver le flux « mot de passe »).

set -euo pipefail

RACINE="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FICHIER="${1:-$RACINE/infra/identite/realm-collector.json}"

[[ -f "$FICHIER" ]] || { echo "Realm introuvable : $FICHIER" >&2; exit 2; }

ECARTS="$(jq -r '
  def deplier: gsub("\\$\\{[A-Za-z0-9_.-]+:(?<d>[^}]*)\\}"; .d);
  def chemin: "[A-Za-z0-9._~%/-]*";
  def uri_exacte: deplier | test("^https://[A-Za-z0-9-]+(\\.[A-Za-z0-9-]+)*(:[0-9]{1,5})?(/" + chemin + ")?$");
  def origine_exacte: deplier | test("^https://[A-Za-z0-9-]+(\\.[A-Za-z0-9-]+)*(:[0-9]{1,5})?$");
  def renvoi: test("^\\$\\{[A-Za-z0-9_.-]+\\}$");

  ( .clients // [] | .[] | (.clientId // "?") as $id |
    ( (.redirectUris // [])[] | select(uri_exacte | not) | "\($id) : URI de redirection non exacte « \(.) »" ),
    ( (.attributes["post.logout.redirect.uris"] // "") | split("##")[] | select(. != "") | select(uri_exacte | not)
      | "\($id) : URI de retour après déconnexion non exacte « \(.) »" ),
    ( (.webOrigins // [])[] | select(origine_exacte | not) | "\($id) : origine non exacte « \(.) »" ),
    ( select(.implicitFlowEnabled != false) | "\($id) : flux implicite non désactivé (implicitFlowEnabled doit valoir false)" ),
    ( select(.directAccessGrantsEnabled != false) | "\($id) : flux « mot de passe » non désactivé (directAccessGrantsEnabled doit valoir false)" ),
    ( select(.fullScopeAllowed != false) | "\($id) : Full scope allowed non désactivé (fullScopeAllowed doit valoir false)" )
  ),
  ( paths(type == "string") as $p
    | ($p | map(select(type == "string")) | last // "") as $cle
    | select($cle | test("(secret|password|privatekey|secretdata|credentialdata)$"; "i"))
    | select(getpath($p) as $v | ($v == "" or ($v | renvoi)) | not)
    | "secret en clair : \($p | map(tostring) | join("."))" ),
  ( .users // [] | .[] | select((.credentials // []) | length > 0) | "utilisateur \(.username // "?") : identifiants versionnés (credentials)" )
' "$FICHIER" | tr -d '\r')"

if [[ -n "$ECARTS" ]]; then
  while IFS= read -r ECART; do
    echo "::error file=${FICHIER#"$RACINE"/}::$ECART"
  done <<< "$ECARTS"
  echo "Realm refusé : $(wc -l <<< "$ECARTS" | tr -d ' ') écart(s)." >&2
  exit 1
fi
echo "Realm conforme : $(jq -r '.clients // [] | length' "$FICHIER" | tr -d '\r') client(s), URI et origines exactes, flux implicite et « mot de passe » inactifs, Full scope allowed inactif, aucun secret en clair."
