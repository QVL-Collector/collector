#!/usr/bin/env bash
# Parcours Playwright contre le site déployé (US-008, US-010, US-020 AC8, US-023, US-025), sans compte ni appel AWS :
# rapport HTML et liste archivés dans docs/mesures/<dossier>/playwright-<horodatage>/, code retour de Playwright.
#   ./playwright-deploye.sh [--url https://collector.qvl-project.com] [--dossier US-020] [--article-photo UUID] [--grep MOTIF]

set -euo pipefail
# shellcheck source=lib.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

usage() {
  sed -n '4p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
  exit 2
}

URL="https://$DOMAINE"
DOSSIER="US-020"
ARTICLE_PHOTO=""
MOTIF=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --url) URL="${2:-}"; shift 2 ;;
    --dossier) DOSSIER="${2:-}"; shift 2 ;;
    --article-photo) ARTICLE_PHOTO="${2:-}"; shift 2 ;;
    --grep) MOTIF="${2:-}"; shift 2 ;;
    *) usage ;;
  esac
done
[[ "$URL" =~ ^https?://[A-Za-z0-9.-]+(:[0-9]+)?/?$ ]] || echec "--url : origine http(s) attendue, sans chemin"
[[ "$DOSSIER" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || echec "--dossier : nom de dossier simple attendu (ex. US-020)"

exiger_outils node npm npx
WEB="$DEPOT/web"
HORODATAGE="$(date -u +%Y%m%dT%H%M%SZ)"
ARCHIVE="$DEPOT/docs/mesures/$DOSSIER/playwright-$HORODATAGE"
mkdir -p "$ARCHIVE"

cd "$WEB"
[ -d node_modules/@playwright/test ] || npm ci --ignore-scripts --no-audit --no-fund
npx --no-install playwright install chromium >&2

ARGUMENTS=(-c playwright.deploye.config.ts)
[ -z "$MOTIF" ] || ARGUMENTS+=(--grep "$MOTIF")
journal "Playwright contre $URL, archive docs/mesures/$DOSSIER/playwright-$HORODATAGE"
set +e
COLLECTOR_URL="$URL" COLLECTOR_RAPPORT="$ARCHIVE/rapport-html" COLLECTOR_ARTICLE_PHOTO="$ARTICLE_PHOTO" FORCE_COLOR=0 \
  npx --no-install playwright test "${ARGUMENTS[@]}" 2>&1 | tee "$ARCHIVE/liste.txt"
STATUT="${PIPESTATUS[0]}"
set -e

{
  printf 'site;%s\n' "$URL"
  printf 'horodatage_utc;%s\n' "$HORODATAGE"
  printf 'commit;%s\n' "$(git -C "$DEPOT" rev-parse --short HEAD 2>/dev/null || printf inconnu)"
  printf 'playwright;%s\n' "$(npx --no-install playwright --version | tr -d '\r')"
  printf 'filtre;%s\n' "${MOTIF:-aucun}"
  printf 'code_retour;%s\n' "$STATUT"
} >"$ARCHIVE/resume.csv"

if [ "$STATUT" -eq 0 ]; then
  journal "vert : rapport dans docs/mesures/$DOSSIER/playwright-$HORODATAGE/rapport-html/index.html"
else
  journal "ROUGE (code $STATUT) : détail dans docs/mesures/$DOSSIER/playwright-$HORODATAGE/rapport-html/index.html"
fi
exit "$STATUT"
