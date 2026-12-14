#!/usr/bin/env bash
# Relecture MT7 d'un rapport de tir avant commit (US-016 AC7) : jetons (JWT, Bearer), adresses IPv4 hors plages privées et
# hors masques, identifiants AWS, paramètres de connexion (URL avec identifiants, mot de passe, secret client), y compris
# dans les données compressées (gzip, base64) du rapport HTML k6. Constats affichés tronqués, jamais en entier.
#   ./relire-rapports.sh CHEMIN [CHEMIN...]   (code 0 : aucun constat ; 1 : constats ; 2 : usage)

set -euo pipefail
export LC_ALL=C.UTF-8

usage() {
  sed -n '5p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
  exit 2
}
[ "$#" -gt 0 ] || usage
for chemin in "$@"; do [ -e "$chemin" ] || usage; done

MOTIFS=(
  'jeton-jwt|eyJ[A-Za-z0-9_-]{10,}'
  'jeton-bearer|(?i)bearer\s+(?!<jeton>)[A-Za-z0-9._~+/=-]{8,}'
  'en-tete-authorization|(?i)authorization["'"'"']?\s*[:=]\s*["'"'"']?(?!bearer\s+<jeton>)[A-Za-z][^"'"'"'\s,<]{2,}'
  'aws-cle|(?:AKIA|ASIA)[0-9A-Z]{16}'
  'aws-presignee|(?i)X-Amz-(?:Signature|Credential|Security-Token)=(?!<masque>)[^&"\s]+'
  'aws-compte|arn:aws:[a-z0-9-]*:[a-z0-9-]*:[0-9]{12}'
  'url-identifiants|[a-z][a-z0-9+.-]*://[^/\s:@"<]+:[^/\s@"<]+@'
  'mot-de-passe|(?i)(?:password|passwd|pwd|mot[ _-]?de[ _-]?passe|client[_-]?secret|api[_-]?key|pgpassword|secret)["'"'"']?\s*[:=]\s*["'"'"']?(?!<)[^\s"'"'"',<]{3,}'
)
IPV4='(?<![0-9.])(?:[0-9]{1,3}\.){3}[0-9]{1,3}(?![0-9]|\.[0-9])'

CONSTATS=0
FICHIERS=0

tronquer() { awk '{ print (length($0) > 6 ? substr($0, 1, 6) "…" : $0) " (" length($0) " caractères)" }'; }

ip_publique() {
  awk -F. '
    { for (i = 1; i <= 4; i++) if ($i > 255) next }
    $1 == 10 || $1 == 127 || $1 == 0 || $1 >= 224 { next }
    $1 == 169 && $2 == 254 { next }
    $1 == 172 && $2 >= 16 && $2 <= 31 { next }
    $1 == 192 && $2 == 168 { next }
    $1 == 100 && $2 >= 64 && $2 <= 127 { next }
    { print }'
}

signaler() {
  local etiquette="$1" type="$2" ligne="$3" extrait="$4"
  printf 'CONSTAT %s:%s : %s : %s\n' "$etiquette" "$ligne" "$type" "$extrait"
  CONSTATS=$((CONSTATS + 1))
}

correspondances() {
  local code=0
  printf '%s\n' "$1" | grep -noP -- "$2" || code=$?
  [ "$code" -le 1 ] || { echo "relire-rapports : grep en échec (code $code), relecture invalide" >&2; exit 2; }
}

relire_flux() {
  local etiquette="$1" texte="$2" entree type motif ligne valeur trouve
  for entree in "${MOTIFS[@]}"; do
    type="${entree%%|*}"
    motif="${entree#*|}"
    trouve="$(correspondances "$texte" "$motif")"
    while IFS=: read -r ligne valeur; do
      [ -n "$ligne" ] || continue
      signaler "$etiquette" "$type" "$ligne" "$(printf '%s\n' "$valeur" | tronquer)"
    done <<<"$trouve"
  done
  trouve="$(correspondances "$texte" "$IPV4")"
  while IFS=: read -r ligne valeur; do
    [ -n "$ligne" ] || continue
    [ -n "$(printf '%s\n' "$valeur" | ip_publique)" ] || continue
    signaler "$etiquette" "ip-publique" "$ligne" "$(printf '%s\n' "$valeur" | cut -d. -f1-2).x.x"
  done <<<"$trouve"
}

donnees_html() {
  awk '/<script id="data"/ { p = 1 } p { print } p && /<\/script>/ { exit }' "$1" |
    sed -E '1s/.*base64">//; s/<\/script>.*//' | tr -d ' \r\n' | base64 -d 2>/dev/null | gzip -dc 2>/dev/null || true
}

html_sans_donnees() {
  awk '/<script id="data"/ { p = 1 } !p { print } p && /<\/script>/ { p = 0; print "" }' "$1"
}

relire_fichier() {
  local fichier="$1"
  FICHIERS=$((FICHIERS + 1))
  case "$fichier" in
    *.html)
      relire_flux "$fichier" "$(html_sans_donnees "$fichier" | tr -d '\r')"
      if grep -q '<script id="data"' "$fichier"; then
        local donnees
        donnees="$(donnees_html "$fichier")"
        [ -n "$donnees" ] || signaler "$fichier" "donnees-illisibles" "-" "bloc gzip/base64 non décodé, relire à la main"
        relire_flux "$fichier#donnees-k6" "$donnees"
      fi
      ;;
    *) relire_flux "$fichier" "$(tr -d '\r' <"$fichier")" ;;
  esac
}

while IFS= read -r -d '' fichier; do
  relire_fichier "$fichier"
done < <(find "$@" -type f ! -name '.gitkeep' -print0 | sort -z)

printf 'Relecture MT7 : %d fichier(s), %d constat(s).\n' "$FICHIERS" "$CONSTATS"
[ "$CONSTATS" -eq 0 ]
