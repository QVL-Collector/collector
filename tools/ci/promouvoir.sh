#!/usr/bin/env bash
set -euo pipefail

SOURCE_ENV="${1:-}"
CIBLE_ENV="${2:-}"
case "$SOURCE_ENV>$CIBLE_ENV" in
  "dev>recette" | "recette>prod" | "dev>prod") ;;
  *) echo "usage : promouvoir.sh dev recette | promouvoir.sh recette prod | promouvoir.sh dev prod" >&2; exit 2 ;;
esac

: "${ENV_CLE:?}" "${GITHUB_REPOSITORY:?}" "${GITHUB_WORKFLOW_REF:?}"

RACINE="$(git rev-parse --show-toplevel)"
cd "$RACINE"

REGISTRE="ghcr.io/${GITHUB_REPOSITORY_OWNER:-${GITHUB_REPOSITORY%%/*}}"
REGISTRE="${REGISTRE,,}"
IDENTITE="https://github.com/${GITHUB_WORKFLOW_REF%@*}@refs/heads/main"
EMETTEUR="https://token.actions.githubusercontent.com"
BRANCHE_SOURCE="env/$SOURCE_ENV"
BRANCHE_CIBLE="env/$CIBLE_ENV"
FICHIER_SOURCE="deploy/$SOURCE_ENV/empreintes.yaml"
FICHIER_CIBLE="deploy/$CIBLE_ENV/empreintes.yaml"
CLE_HOTE_GITHUB="github.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl"
COSIGN=(docker compose -f tools/ci/outils.yml run --rm -T --user "$(id -u):$(id -g)" cosign)

TRAVAIL="$(mktemp -d)"
trap 'rm -rf "$TRAVAIL"' EXIT

git init -q "$TRAVAIL/source"
git -C "$TRAVAIL/source" remote add origin "https://github.com/$GITHUB_REPOSITORY.git"
git -C "$TRAVAIL/source" fetch -q --depth 1 origin "$BRANCHE_SOURCE"
git -C "$TRAVAIL/source" show "FETCH_HEAD:$FICHIER_SOURCE" | tr -d '\r' > "$TRAVAIL/empreintes.yaml"

SOURCE="$(sed -n 's|^source: ||p' "$TRAVAIL/empreintes.yaml")"
[[ "$SOURCE" =~ ^[0-9a-f]{40}$ ]] || { echo "::error::commit source illisible dans $BRANCHE_SOURCE"; exit 1; }

nombre=0
while read -r nom empreinte; do
  nom="${nom%:}"
  [[ "$empreinte" =~ ^$REGISTRE/$nom@sha256:[0-9a-f]{64}$ ]] || { echo "::error::empreinte inattendue pour $nom"; exit 1; }
  "${COSIGN[@]}" verify --certificate-identity "$IDENTITE" --certificate-oidc-issuer "$EMETTEUR" "$empreinte" >/dev/null
  echo "$nom : $empreinte (signature vérifiée)"
  nombre=$((nombre + 1))
done < <(sed -n 's|^  \([a-z-]*: .*\)$|\1|p' "$TRAVAIL/empreintes.yaml")
[[ "$nombre" -gt 0 ]] || { echo "::error::aucune empreinte dans $BRANCHE_SOURCE"; exit 1; }

git init -q "$TRAVAIL/cible"
git -C "$TRAVAIL/cible" remote add origin "https://github.com/$GITHUB_REPOSITORY.git"
if git -C "$TRAVAIL/cible" fetch -q --depth 1 origin "$BRANCHE_CIBLE" 2>/dev/null; then
  git -C "$TRAVAIL/cible" checkout -q -B "$BRANCHE_CIBLE" FETCH_HEAD
else
  echo "Branche $BRANCHE_CIBLE absente : création (première promotion)."
  git -C "$TRAVAIL/cible" checkout -q --orphan "$BRANCHE_CIBLE"
fi
find "$TRAVAIL/cible" -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
mkdir -p "$TRAVAIL/cible/$(dirname "$FICHIER_CIBLE")"
cp "$TRAVAIL/empreintes.yaml" "$TRAVAIL/cible/$FICHIER_CIBLE"
git -C "$TRAVAIL/cible" add -A
if git -C "$TRAVAIL/cible" diff --cached --quiet; then
  echo "Empreintes inchangées : rien à écrire sur $BRANCHE_CIBLE."
  exit 0
fi
git -C "$TRAVAIL/cible" -c user.name="github-actions[bot]" \
  -c user.email="41898282+github-actions[bot]@users.noreply.github.com" \
  commit -q -m "chore(env-$CIBLE_ENV): promouvoir les empreintes de sha-$SOURCE"
(umask 077 && printf '%s\n' "$ENV_CLE" > "$TRAVAIL/cle" && printf '%s\n' "$CLE_HOTE_GITHUB" > "$TRAVAIL/hotes")
GIT_SSH_COMMAND="ssh -i $TRAVAIL/cle -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile=$TRAVAIL/hotes" \
  git -C "$TRAVAIL/cible" push -q "git@github.com:$GITHUB_REPOSITORY.git" "HEAD:refs/heads/$BRANCHE_CIBLE"
echo "Empreintes de sha-$SOURCE promues de $BRANCHE_SOURCE vers $BRANCHE_CIBLE."
