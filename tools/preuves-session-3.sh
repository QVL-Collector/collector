#!/usr/bin/env bash
set -euo pipefail
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

usage() {
  cat >&2 <<'AIDE'
Preuves de la session AWS 3 : une commande par preuve, sortie masquée (compte, adresses privées et publiques, jetons)
et archivée dans docs/mesures/<US>/<nom>-<date>.txt. Ordre et durées : docs/processus/session-aws-3.md.

  bash tools/preuves-session-3.sh up --fin-lab HH:MM [options de up.sh]       US-004 AC2
  bash tools/preuves-session-3.sh amorcage     --contexte CONTEXTE            US-010 AC3
  bash tools/preuves-session-3.sh base         --contexte CONTEXTE            US-009 AC10
  bash tools/preuves-session-3.sh flux-refus   --contexte CONTEXTE [--image REF]          US-007 AC4 (cas négatif)
  bash tools/preuves-session-3.sh flux-retour  --contexte CONTEXTE [--delai 3m]           US-007 AC5
  bash tools/preuves-session-3.sh incident     --contexte CONTEXTE [--duree-incident 150] US-014 AC3, AC4
  bash tools/preuves-session-3.sh presignees   --contexte CONTEXTE [--depuis AAAA-MM-JJTHH:MM:SSZ]  US-020 AC8
  bash tools/preuves-session-3.sh tir-poste    --contexte CONTEXTE [--verrou 90]          US-016 AC1, US-033 AC2, AC3
  bash tools/preuves-session-3.sh etalonnage   --contexte CONTEXTE [--reference DOSSIER]  US-033 AC1
  bash tools/preuves-session-3.sh reservations --contexte CONTEXTE            US-033 AC3

Contexte kubectl explicite : collector (EKS) ou k3d-* (banc local, CloudWatch remplacé par les journaux de Fluent Bit).
AIDE
  exit 2
}

PREUVE="${1:-}"
[ -n "$PREUVE" ] || usage
shift
CONTEXTE=""
IMAGE_NON_SIGNEE=""
DELAI_ECHEC="3m"
DUREE_INCIDENT=150
DEPUIS=""
REFERENCE="$DEPOT/docs/mesures/charge/2026-12-09T1632Z-aws"
VERROU_S=90
ARGS_UP=()
if [ "$PREUVE" = up ]; then
  ARGS_UP=("$@")
  set --
fi
while [ "$#" -gt 0 ]; do
  case "$1" in
    --contexte) CONTEXTE="${2:-}"; shift 2 ;;
    --image) IMAGE_NON_SIGNEE="${2:-}"; shift 2 ;;
    --delai) DELAI_ECHEC="${2:-}"; shift 2 ;;
    --duree-incident) DUREE_INCIDENT="${2:-}"; shift 2 ;;
    --depuis) DEPUIS="${2:-}"; shift 2 ;;
    --reference) REFERENCE="${2:-}"; shift 2 ;;
    --verrou) VERROU_S="${2:-}"; shift 2 ;;
    *) usage ;;
  esac
done
case "$PREUVE" in
  up) ;;
  amorcage | base | flux-refus | flux-retour | incident | presignees | tir-poste | etalonnage | reservations)
    [ -n "$CONTEXTE" ] || usage
    contexte_autorise "$CONTEXTE"
    ;;
  *) usage ;;
esac
[[ "$DUREE_INCIDENT" =~ ^[0-9]+$ ]] && [[ "$VERROU_S" =~ ^[0-9]+$ ]] || usage
[[ "$DELAI_ECHEC" =~ ^[0-9]+[sm]$ ]] || usage
[ -z "$DEPUIS" ] || [[ "$DEPUIS" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] || usage

POSTGRES_IMAGE="postgres:18.3@sha256:7e32e9833a6fb1c92c32552794cb6ed569d51b445a54907d35fc112ef39684db"
DEPOT_GIT="https://github.com/QVL-Collector/collector"
IDENTITE_SIGNATURE="$DEPOT_GIT/.github/workflows/ci.yml@refs/heads/main"
EMETTEUR_SIGNATURE="https://token.actions.githubusercontent.com"
CHARGE="$DEPOT/docs/mesures/charge"
TRAVAIL="$DOSSIER_SESSION/preuves"
JETONS_VENDEURS="$DEPOT/tests/charge/jetons-vendeurs.sh"
PORT_MARCHE=18086
PORT_TRANSACTIONS=18087
GROUPES=(/collector/app /collector/audit)
PIDS=()
KO=0
URL_MARCHE=""
URL_TRANSACTIONS=""
OPTIONS_EMETTEUR=()

kc() { kubectl --context "$CONTEXTE" --request-timeout=30s "$@" | tr -d '\r'; }
hm() { helm --kube-context "$CONTEXTE" "$@" | tr -d '\r'; }
aws_lab() { MSYS_NO_PATHCONV=1 AWS_REGION=us-east-1 aws --profile collector-lab --region us-east-1 "$@" --output json | tr -d '\r'; }
profil() { case "$CONTEXTE" in k3d-*) printf k3d ;; *) printf aws ;; esac; }
horodatage() { date -u +%Y-%m-%dT%H:%M:%SZ; }
heure() { date -u +%H:%M:%SZ; }
uuid() {
  local h
  h="$(openssl rand -hex 16)"
  printf '%s-%s-4%s-%x%s-%s' "${h:0:8}" "${h:8:4}" "${h:13:3}" $(((16#${h:16:1} & 3) | 8)) "${h:17:3}" "${h:20:12}"
}

resultat() {
  printf '%-3s %-34s %s\n' "$1" "$2" "$3"
  case "$1" in ok | --) ;; *) KO=$((KO + 1)) ;; esac
}

bilan() {
  if [ "$KO" -eq 0 ]; then
    printf '\nTous les contrôles sont verts.\n'
    return 0
  fi
  printf '\n%s contrôle(s) rouge(s).\n' "$KO"
  return 1
}

fichier_preuve() {
  local dossier="$DEPOT/docs/mesures/$1" f
  mkdir -p "$dossier"
  f="$dossier/$2-$(date -u +%Y-%m-%d).txt"
  [ ! -e "$f" ] || f="$dossier/$2-$(date -u +%Y-%m-%dT%H%M%SZ).txt"
  printf '%s' "$f"
}

archiver() {
  local us="$1" nom="$2" titre="$3" f code
  shift 3
  f="$(fichier_preuve "$us" "$nom")"
  {
    printf '# %s — %s\n' "$us" "$titre"
    printf 'Début %s ; contexte %s ; dépôt %s ; commande preuves-session-3.sh %s\n\n' "$(horodatage)" "${CONTEXTE:-aucun}" \
      "$(git -C "$DEPOT" rev-parse --short HEAD 2>/dev/null || printf '?')" "$PREUVE"
  } | masquer_preuve >"$f"
  set +e
  (
    set -e
    KO=0
    "$@"
  ) 2>&1 | masquer_preuve | tee -a "$f"
  code="${PIPESTATUS[0]}"
  set -e
  printf '\nFin %s ; verdict %s (code %s)\n' "$(horodatage)" "$([ "$code" -eq 0 ] && printf ok || printf ko)" "$code" | tee -a "$f"
  journal "preuve archivée : ${f#"$DEPOT"/}"
  return "$code"
}

relais() {
  local ns="$1" svc="$2" port="$3" limite
  kubectl --context "$CONTEXTE" -n "$ns" port-forward "svc/$svc" "$port:8080" >/dev/null 2>&1 &
  PIDS+=($!)
  limite=$(($(maintenant) + 30))
  until curl -s -o "$NUL" --max-time 3 "http://127.0.0.1:$port/"; do
    [ "$(maintenant)" -lt "$limite" ] || echec "port-forward $ns/$svc indisponible"
    sleep 1
  done
}

liberer() {
  local pid
  for pid in "${PIDS[@]}"; do kill "$pid" 2>/dev/null || true; done
  PIDS=()
}

preparer_urls() {
  if [ "$(profil)" = k3d ]; then
    relais place-de-marche place-de-marche "$PORT_MARCHE"
    relais transactions transactions "$PORT_TRANSACTIONS"
    URL_MARCHE="http://127.0.0.1:$PORT_MARCHE"
    URL_TRANSACTIONS="http://127.0.0.1:$PORT_TRANSACTIONS"
    OPTIONS_EMETTEUR=()
  else
    URL_MARCHE="https://$DOMAINE"
    URL_TRANSACTIONS="https://$DOMAINE"
    OPTIONS_EMETTEUR=(--emetteur "https://auth.$DOMAINE")
  fi
}

jetons_test() {
  mkdir -p "$TRAVAIL"
  bash "$JETONS_VENDEURS" --contexte "$CONTEXTE" --nombre "$1" --sortie "$2" "${OPTIONS_EMETTEUR[@]}" >/dev/null
}

entete_jeton() {
  (umask 077 && jq -r ".[$2].jeton" "$1" | sed 's/.*/header = "Authorization: Bearer &"/' >"$3")
}

retirer_comptes_test() {
  bash "$JETONS_VENDEURS" --contexte "$CONTEXTE" --retirer >/dev/null 2>&1 || true
}

job_psql() {
  local ns="$1" nom="$2" etiquette="$3" script="$4" delai="$5"
  shift 5
  local env_yaml="" paire
  for paire in "$@"; do
    env_yaml+="            - name: ${paire%%=*}"$'\n'
    env_yaml+="              valueFrom: { secretKeyRef: { name: ${paire#*=}, key: BASE_DE_DONNEES_URL } }"$'\n'
  done
  kc -n "$ns" create configmap "$nom" --from-file=preuve.sh="$(chemin_natif "$script")" --dry-run=client -o yaml |
    kc apply -f - >/dev/null
  kc apply -f - >/dev/null <<YAML
apiVersion: batch/v1
kind: Job
metadata:
  name: $nom
  namespace: $ns
spec:
  backoffLimit: 0
  ttlSecondsAfterFinished: 600
  activeDeadlineSeconds: $delai
  template:
    metadata:
      labels: { app.kubernetes.io/name: $etiquette }
    spec:
      restartPolicy: Never
      automountServiceAccountToken: false
      securityContext: { runAsNonRoot: true, runAsUser: 999, runAsGroup: 999, seccompProfile: { type: RuntimeDefault } }
      containers:
        - name: psql
          image: $POSTGRES_IMAGE
          command: ["sh", "/preuve/preuve.sh"]
          env:
$env_yaml          resources:
            requests: { cpu: 50m, memory: 32Mi }
            limits: { memory: 128Mi }
          securityContext: { allowPrivilegeEscalation: false, readOnlyRootFilesystem: true, capabilities: { drop: [ALL] } }
          volumeMounts:
            - { name: preuve, mountPath: /preuve, readOnly: true }
            - { name: autorites, mountPath: /etc/autorites-rds, readOnly: true }
      volumes:
        - name: preuve
          configMap: { name: $nom }
        - name: autorites
          configMap: { name: autorites-rds, optional: true }
YAML
}

retirer_job() {
  kc -n "$1" delete job "$2" --ignore-not-found --wait=false >/dev/null 2>&1 || true
  kc -n "$1" delete configmap "$2" --ignore-not-found >/dev/null 2>&1 || true
}

images_deployees() {
  kc get deployments -A -o json | jq -r '.items[]
    | select(.metadata.namespace | test("^(place-de-marche|controle|interactions|transactions|front|identite)$"))
    | "\(.metadata.namespace)/\(.metadata.name) \(.spec.template.spec.containers[0].image)"' | sort
}

nouveau_dossier_charge() { comm -13 <(printf '%s\n' "$1" | sort) <(ls -1 "$CHARGE" 2>/dev/null | sort) | grep -v autoscaler | tail -n 1 || true; }

exporter_tir() {
  local dossier="$1" debut="$2"
  [ -n "$dossier" ] || return 0
  bash "$RACINE_TOOLS/export-mesures.sh" --contexte "$CONTEXTE" --debut "$debut" --fin "$(horodatage)" \
    --dossier "$CHARGE/$dossier/prometheus" >/dev/null 2>&1 ||
    journal "ATTENTION : export Prometheus du tir en échec (relancer export-mesures.sh avant down.sh)"
}

ligne_tir() {
  local dossier="$1" source
  [ -f "$dossier/catalogue-resume.json" ] || {
    printf '| %s | ? | résumé k6 absent | | | | | |\n' "$(basename "$dossier")"
    return 0
  }
  source="$(sed -n '1s/.*source \([a-z]*\).*/\1/p' "$dossier/evenements.md" 2>/dev/null || true)"
  jq -r --arg t "$(basename "$dossier")" --arg s "${source:-?}" '"| \($t) | \($s) | \(.requetes) | \(.debit_moyen) | \(.p95_ms) | \(.mediane_ms) | \(.taux_erreur * 100) % | \(.controles_reussis * 100) % |"' \
    "$dossier/catalogue-resume.json"
}

comparer_tirs() {
  local d
  printf '| Tir | Source | Requêtes | Débit moyen (req/s) | p95 (ms) | Médiane (ms) | Erreurs | Contrôles réussis |\n'
  printf '|---|---|---|---|---|---|---|---|\n'
  for d in "$@"; do [ -z "$d" ] || ligne_tir "$d"; done
}

seuils_k6_respectes() {
  [ -f "$1/catalogue-resume.json" ] &&
    [ "$(jq '[.seuils[] | select(.respecte != true)] | length' "$1/catalogue-resume.json")" = 0 ] &&
    [ "$(jq '.seuils | length' "$1/catalogue-resume.json")" -ge 3 ]
}

preuve_up() {
  local debut fin code=0 https duree
  debut="$(horodatage)"
  printf 'Début du up : %s\n' "$debut"
  bash "$RACINE_TOOLS/up.sh" "${ARGS_UP[@]}" || code=$?
  fin="$(horodatage)"
  printf '\nFin du up : %s ; code de sortie de up.sh : %s ; durée totale : %s min\n' "$fin" "$code" \
    $((($(date -u -d "$fin" +%s) - $(date -u -d "$debut" +%s) + 59) / 60))
  printf '\nPhases horodatées de ce up (docs/mesures/sessions.csv) :\n'
  awk -F';' -v d="$debut" '$1 >= d && $3 == "up"' "$CSV_SESSIONS"
  https="$(awk -F';' -v d="$debut" '$1 >= d && $3 == "up" && $4 == "https-200"' "$CSV_SESSIONS" | tail -n 1)"
  duree="$(printf '%s' "$https" | cut -d';' -f5)"
  if [[ "$(printf '%s' "$https" | cut -d';' -f6)" == "premier HTTPS 200"* ]] && [ "${duree:-99999}" -le 2700 ]; then
    resultat ok US-004-AC2 "HTTPS 200 en $((duree / 60)) min $((duree % 60)) s après le début du up.sh (≤ 45 min, X4) ; lancement de la commande → 200 : $((($(date -u -d "${https%%;*}" +%s) - $(date -u -d "$debut" +%s)) / 60)) min"
  else
    resultat ko US-004-AC2 "pas de HTTPS 200 en 45 min au plus dans ce up (${https:-aucune phase https-200})"
  fi
  [ "$code" -eq 0 ] || printf 'Note : code %s de up.sh après le HTTPS 200 (contrôle après déploiement, AC9) : hors AC2.\n' "$code"
  bilan
}

releve_catalogue() {
  local page=1 corps total=0 lot
  lot="$TRAVAIL/catalogue.jsonl"
  mkdir -p "$TRAVAIL"
  : >"$lot"
  while :; do
    corps="$(curl -fsS --max-time 15 "$URL_MARCHE/marche/v1/articles?page=$page&taille=50")" || echec "catalogue public illisible"
    total="$(printf '%s' "$corps" | jq -r '.total')"
    printf '%s' "$corps" | jq -c '.elements[] | {id, titre}' >>"$lot"
    if [ "$(printf '%s' "$corps" | jq '.elements | length')" -eq 0 ] || [ $((page * 50)) -ge "$total" ]; then break; fi
    page=$((page + 1))
  done
  printf '%s;%s;%s;%s;%s\n' "$total" "$(grep -c . "$lot" || true)" "$(jq -r '.id' "$lot" | sort -u | grep -c . || true)" \
    "$(jq -r '.titre' "$lot" | sort -u | grep -c . || true)" "$(jq -r '.id' "$lot" | sort | sha256sum | cut -c1-16)"
}

afficher_releve() {
  IFS=';' read -r t n i ti e <<<"$2"
  printf '%-22s total annoncé %s ; articles lus %s ; identifiants distincts %s ; titres distincts %s ; empreinte des identifiants %s\n' \
    "$1" "$t" "$n" "$i" "$ti" "$e"
}

stabiliser_catalogue() {
  local precedent="" courant="" stables=0 limite
  limite=$(($(maintenant) + 240))
  while [ "$(maintenant)" -lt "$limite" ]; do
    courant="$(curl -fsS --max-time 15 "$URL_MARCHE/marche/v1/articles?taille=1" | jq -r '.total')"
    if [ "$courant" = "$precedent" ]; then stables=$((stables + 1)); else stables=0; fi
    [ "$stables" -lt 3 ] || return 0
    precedent="$courant"
    sleep 10
  done
  printf 'catalogue encore en mouvement après 4 min (total %s)\n' "$courant"
}

preuve_amorcage() {
  local avant apres passage options=(--contexte "$CONTEXTE" --amorcage-seul) releves=()
  [ "$(profil)" = aws ] || options+=(--profil k3d)
  preparer_urls
  trap liberer EXIT
  avant="$(releve_catalogue)"
  afficher_releve "avant :" "$avant"
  for passage in 1 2; do
    printf '\n== Amorçage du jeu de démonstration, passage %s (%s)\n' "$passage" "$(heure)"
    bash "$RACINE_TOOLS/demo.sh" "${options[@]}" || echec "amorçage du passage $passage en échec"
    stabiliser_catalogue
    apres="$(releve_catalogue)"
    releves+=("$apres")
    afficher_releve "après le passage $passage :" "$apres"
  done
  printf '\n'
  IFS=';' read -r t1 n1 _ ti1 e1 <<<"${releves[0]}"
  IFS=';' read -r t2 n2 i2 ti2 e2 <<<"${releves[1]}"
  [ "${avant%%;*}" -lt 20 ] ||
    printf 'Note : catalogue déjà garni avant le premier passage (%s articles) ; preuve complète juste après up.sh, catalogue vide.\n' "${avant%%;*}"
  if [ "$t1" -ge 20 ]; then resultat ok US-010-AC3-amorce "$t1 articles publiés après le premier passage"; else resultat ko US-010-AC3-amorce "$t1 articles publiés après le premier passage"; fi
  if [ "$e1" = "$e2" ] && [ "$t1" = "$t2" ] && [ "$n2" = "$i2" ]; then
    resultat ok US-010-AC3-meme-jeu "second passage : même jeu ($t2 articles, empreinte $e2), aucun identifiant en double"
  else
    resultat ko US-010-AC3-meme-jeu "jeu modifié par le second passage : $t1 → $t2 articles, empreinte $e1 → $e2"
  fi
  if [ $((n2 - ti2)) -le $((n1 - ti1)) ]; then
    resultat ok US-010-AC3-sans-doublon "titres en double : $((n1 - ti1)) après le passage 1, $((n2 - ti2)) après le passage 2"
  else
    resultat ko US-010-AC3-sans-doublon "titres en double : $((n1 - ti1)) → $((n2 - ti2))"
  fi
  bilan
}

script_base() {
  cat >"$1" <<'SCRIPT'
set +e
sleep 10
echo "== Rôles de la base marche, lus par le rôle de migration"
psql "$MIG" -X -A -t -F ' ' -c "SELECT 'role', rolname, rolsuper, rolcreatedb, rolcreaterole, rolcanlogin FROM pg_roles WHERE rolname IN ('marche_migration', 'marche_execution') ORDER BY rolname"
psql "$MIG" -X -A -t -c "SELECT 'proprietaire-base ' || pg_get_userbyid(datdba) FROM pg_database WHERE datname = current_database()"
psql "$MIG" -X -A -t -c "SELECT 'create-public-execution ' || has_schema_privilege('marche_execution', 'public', 'CREATE')"
psql "$MIG" -X -A -t -c "SELECT 'execution-membre-de-migration ' || pg_has_role('marche_execution', 'marche_migration', 'MEMBER')"
echo "== CREATE TABLE par le rôle d'exécution (transaction annulée)"
printf 'BEGIN;\nCREATE TABLE preuve_us009_ac10 (id integer);\nROLLBACK;\n' | psql "$EXE" -X -q -v ON_ERROR_STOP=1 2>&1
echo "code-creation $?"
echo "== Connexion sans TLS (sslmode=disable), rôle d'exécution"
psql "${EXE%%\?*}?sslmode=disable" -X -A -t -c "SELECT 'connecte-sans-tls'" 2>&1
echo "code-sans-tls $?"
echo "== Connexion avec TLS vérifié (sslmode=verify-full), rôle d'exécution"
psql "$EXE" -X -A -t -c "SELECT 'tls ' || ssl || ' ' || version FROM pg_stat_ssl WHERE pid = pg_backend_pid()" 2>&1
echo "code-tls $?"
exit 0
SCRIPT
}

preuve_base() {
  local job sortie
  job="preuve-base-$(date -u +%H%M%S)"
  mkdir -p "$TRAVAIL"
  script_base "$TRAVAIL/preuve-base.sh"
  trap 'retirer_job place-de-marche "$job"' EXIT
  printf 'Job %s (namespace place-de-marche, client psql, Secrets base-migration et base-execution du service)\n\n' "$job"
  job_psql place-de-marche "$job" place-de-marche-migration "$TRAVAIL/preuve-base.sh" 180 MIG=base-migration EXE=base-execution
  kc -n place-de-marche wait --for=condition=complete "job/$job" --timeout=4m >/dev/null || {
    kc -n place-de-marche logs "job/$job" || true
    echec "Job de preuve non terminé"
  }
  sortie="$(kc -n place-de-marche logs "job/$job")"
  printf '%s\n\n' "$sortie"
  if grep -qx 'role marche_execution f f f t' <<<"$sortie" && grep -qx 'role marche_migration f f f t' <<<"$sortie" &&
    grep -qx 'proprietaire-base marche_migration' <<<"$sortie" && grep -Eqx 'execution-membre-de-migration (f|false)' <<<"$sortie"; then
    resultat ok US-009-AC10-roles "marche_migration propriétaire de la base, marche_execution distinct, ni superutilisateur, ni CREATEDB, ni CREATEROLE"
  else
    resultat ko US-009-AC10-roles "rôles de la base marche inattendus"
  fi
  if grep -Eqx 'create-public-execution (f|false)' <<<"$sortie" && ! grep -qx 'code-creation 0' <<<"$sortie" &&
    grep -qi 'permission denied' <<<"$sortie"; then
    resultat ok US-009-AC10-creation "CREATE TABLE refusé au rôle d'exécution (permission denied for schema public)"
  else
    resultat ko US-009-AC10-creation "le rôle d'exécution a pu créer une table, ou refus d'un autre motif"
  fi
  if [ "$(profil)" = k3d ]; then
    resultat -- US-009-AC10-sans-tls "non applicable sur k3d (base locale sans TLS) ; preuve sur RDS (rds.force_ssl)"
  elif ! grep -qx 'code-sans-tls 0' <<<"$sortie" && grep -qiE 'no encryption|pg_hba|SSL' <<<"$sortie"; then
    resultat ok US-009-AC10-sans-tls "connexion sans TLS refusée par RDS"
  else
    resultat ko US-009-AC10-sans-tls "connexion sans TLS non refusée"
  fi
  if [ "$(profil)" = aws ]; then
    if grep -Eq '^tls (t|true) ' <<<"$sortie" && grep -qx 'code-tls 0' <<<"$sortie"; then
      resultat ok US-009-AC10-tls "connexion du rôle d'exécution chiffrée ($(sed -En 's/^tls (t|true) //p' <<<"$sortie"))"
    else
      resultat ko US-009-AC10-tls "connexion TLS du rôle d'exécution en échec"
    fi
  fi
  printf '\n== Job et Secret maître de l'"'"'amorçage après up\n'
  if [ -z "$(kc -n collector get jobs -l app.kubernetes.io/name=amorcage-base -o name)" ] &&
    ! kc get secrets -A -o custom-columns=NOM:.metadata.name --no-headers | grep -qx amorcage-base; then
    resultat ok US-009-AC10-nettoyage "aucun Job amorcage-base ni Secret amorcage-base (mot de passe maître) dans le cluster"
  else
    resultat ko US-009-AC10-nettoyage "Job ou Secret d'amorçage encore présent"
  fi
  bilan
}

artefact_non_signe() {
  local depot="${1%@*}" empreinte="${1#*@sha256:}" index
  index="$(docker buildx imagetools inspect "$depot:sha256-$empreinte" --format '{{json .Manifest}}' 2>/dev/null |
    jq -r '.digest // empty' 2>/dev/null || true)"
  if [[ "$index" =~ ^sha256:[0-9a-f]{64}$ ]]; then
    printf '%s@%s' "$depot" "$index"
  else
    printf '%s@sha256:%s' "$depot" "$(printf 'collector-us007-ac4-non-signee' | sha256sum | cut -c1-64)"
  fi
}

cosign_brut() {
  if command -v cosign >/dev/null 2>&1; then
    cosign verify --certificate-identity "$IDENTITE_SIGNATURE" --certificate-oidc-issuer "$EMETTEUR_SIGNATURE" "$1"
  else
    docker compose -f "$(chemin_natif "$DEPOT/tools/ci/outils.yml")" run --rm -T -e DOCKER_CONFIG=/tmp/anonyme cosign verify \
      --certificate-identity "$IDENTITE_SIGNATURE" --certificate-oidc-issuer "$EMETTEUR_SIGNATURE" "$1"
  fi
}

etat_cluster() {
  if kc get namespace collector >/dev/null 2>&1; then
    images_deployees
    kc -n collector get helmrelease -o custom-columns=RELEASE:.metadata.name,PRETE:.status.conditions[0].status,MESSAGE:.status.conditions[0].message --no-headers 2>/dev/null || true
  else
    printf 'cluster %s injoignable : relevé sauté\n' "$CONTEXTE"
  fi
}

preuve_flux_refus() {
  local commit ref_saine ref_forgee nature sortie code=0 avant apres
  mkdir -p "$TRAVAIL"
  git -C "$DEPOT" fetch -q "$DEPOT_GIT" env/demo || echec "env/demo illisible"
  commit="$(git -C "$DEPOT" rev-parse FETCH_HEAD)"
  git -C "$DEPOT" show "$commit:deploy/demo/empreintes.yaml" | tr -d '\r' >"$TRAVAIL/empreintes-saines.yaml"
  ref_saine="$(sed -n 's|^  interactions: ||p' "$TRAVAIL/empreintes-saines.yaml")"
  [[ "$ref_saine" =~ /interactions@sha256:[0-9a-f]{64}$ ]] || echec "empreinte d'Interactions illisible dans env/demo"
  ref_forgee="${IMAGE_NON_SIGNEE:-$(artefact_non_signe "$ref_saine")}"
  [[ "$ref_forgee" =~ /interactions@sha256:[0-9a-f]{64}$ ]] || echec "--image : référence interactions@sha256:<64 hex> attendue"
  if [ -n "$IMAGE_NON_SIGNEE" ]; then
    nature="image fournie par --image"
  elif [[ "$ref_forgee" == *"$(printf 'collector-us007-ac4-non-signee' | sha256sum | cut -c1-64)" ]]; then
    nature="empreinte fabriquée, absente du registre, donc sans signature"
  else
    nature="index des signatures publié par cosign (sha256-<empreinte>) : artefact présent dans le dépôt GHCR d'Interactions, jamais signé"
  fi
  sed "s|^  interactions: .*|  interactions: $ref_forgee|" "$TRAVAIL/empreintes-saines.yaml" >"$TRAVAIL/empreintes-forgees.yaml"
  printf 'env/demo au commit %s\nEmpreinte saine d'"'"'Interactions : %s\nEmpreinte forgée : %s\nNature : %s\n\n' \
    "$commit" "$ref_saine" "$ref_forgee" "$nature"
  diff -u "$TRAVAIL/empreintes-saines.yaml" "$TRAVAIL/empreintes-forgees.yaml" | tail -n +3 || true
  printf '\n== cosign verify sur l'"'"'empreinte forgée (identité du workflow de main)\n'
  cosign_brut "$ref_forgee" </dev/null 2>&1 | tail -n 4 || true
  printf '\n== Application déployée avant\n'
  avant="$(etat_cluster)"
  printf '%s\n' "$avant"
  printf '\n== up-flux.sh avec le fichier forgé ; contexte fictif k3d-preuve-refus-sans-cluster : la vérification des signatures précède tout accès au cluster, un refus manqué échouerait sans rien déployer\n'
  sortie="$(bash "$RACINE_TOOLS/up-flux.sh" --contexte k3d-preuve-refus-sans-cluster --valeurs k3d --sans-flux \
    --empreintes "$(chemin_natif "$TRAVAIL/empreintes-forgees.yaml")" 2>&1)" || code=$?
  printf '%s\ncode de sortie de up-flux.sh : %s\n' "$sortie" "$code"
  printf '\n== Application déployée après\n'
  apres="$(etat_cluster)"
  printf '%s\n\n' "$apres"
  if [ "$code" -ne 0 ] && grep -qF "signature absente ou d'une autre identité : $ref_forgee" <<<"$sortie" &&
    grep -qF "AC4 : déploiement refusé" <<<"$sortie"; then
    resultat ok US-007-AC4-refus "empreinte non signée refusée par la vérification cosign avant tout déploiement"
  else
    resultat ko US-007-AC4-refus "refus de l'empreinte non signée non constaté"
  fi
  if [ "$(grep -c 'signature vérifiée :' <<<"$sortie" || true)" -ge 5 ]; then
    resultat ok US-007-AC4-autres "les autres images d'env/demo restent vérifiées (identité du workflow de main)"
  else
    resultat ko US-007-AC4-autres "les autres images d'env/demo n'ont pas été vérifiées"
  fi
  if [ "$avant" = "$apres" ]; then
    resultat ok US-007-AC4-version-saine "application inchangée sur $CONTEXTE après le refus"
  else
    resultat ko US-007-AC4-version-saine "état de l'application modifié pendant l'essai"
  fi
  bilan
}

historique_release() { hm -n collector history application --max 6 -o json | jq -r '.[] | "\(.revision)\t\(.updated[0:19])\t\(.status)\t\(.description)"'; }

restaurer_release() {
  [ -n "${TIMEOUT_AVANT:-}" ] || return 0
  kc -n collector patch helmrelease application --type merge \
    -p "{\"spec\":{\"timeout\":\"$TIMEOUT_AVANT\",\"values\":{\"images\":null}}}" >/dev/null || true
  TIMEOUT_AVANT=""
}

preuve_flux_retour() {
  local spec_avant spec_apres image_saine image_cassee rev_avant t0 t_echec=0 t_retour=0 t_deploye=0 histo limite derniere
  kc -n collector get helmrelease application >/dev/null 2>&1 || echec "HelmRelease application absente : Flux requis (up.sh sans --sans-flux)"
  kc -n collector wait --for=condition=Ready helmrelease/application --timeout=5m >/dev/null ||
    echec "HelmRelease application pas prête avant l'essai"
  spec_avant="$(kc -n collector get helmrelease application -o json | jq -S '.spec')"
  [ "$(printf '%s' "$spec_avant" | jq -r '.values.images // "absent"')" = absent ] || echec "spec.values.images déjà posé : état inattendu"
  image_saine="$(kc -n controle get deployment controle -o jsonpath='{.spec.template.spec.containers[0].image}')"
  image_cassee="${image_saine%@*}@sha256:$(printf 'collector-us007-ac5-version-en-echec' | sha256sum | cut -c1-64)"
  rev_avant="$(hm -n collector history application --max 1 -o json | jq -r '.[-1].revision')"
  printf 'Version saine : révision %s, Contrôle sur %s\nVersion en échec : Contrôle sur %s (empreinte absente du registre), délai Helm %s\n\nHistorique avant :\n' \
    "$rev_avant" "$image_saine" "$image_cassee" "$DELAI_ECHEC"
  historique_release
  TIMEOUT_AVANT="$(printf '%s' "$spec_avant" | jq -r '.timeout // "10m"')"
  trap restaurer_release EXIT
  t0="$(maintenant)"
  kc -n collector patch helmrelease application --type merge \
    -p "{\"spec\":{\"timeout\":\"$DELAI_ECHEC\",\"values\":{\"images\":{\"controle\":\"$image_cassee\"}}}}" >/dev/null
  printf '\n%s : nouvelle version publiée dans la HelmRelease (Flux réconcilie)\n' "$(heure)"
  limite=$((t0 + $(secondes_duree "$DELAI_ECHEC") + 600))
  while [ "$(maintenant)" -lt "$limite" ]; do
    histo="$(hm -n collector history application --max 4 -o json 2>/dev/null || printf '[]')"
    if [ "$t_deploye" -eq 0 ] && kc -n controle get replicasets -o json |
      jq -e --arg i "$image_cassee" 'any(.items[]; .spec.template.spec.containers[0].image == $i)' >/dev/null 2>&1; then
      t_deploye="$(maintenant)"
      printf '%s : Deployment controle passé sur l'"'"'image en échec (+%s s)\n' "$(heure)" $((t_deploye - t0))
    fi
    if [ "$t_echec" -eq 0 ] && printf '%s' "$histo" | jq -e --argjson r "$rev_avant" 'any(.[]; .revision > $r and .status == "failed")' >/dev/null; then
      t_echec="$(maintenant)"
      printf '%s : mise à niveau en échec (+%s s)\n' "$(heure)" $((t_echec - t0))
    fi
    derniere="$(printf '%s' "$histo" | jq -c '.[-1]')"
    if printf '%s' "$derniere" | jq -e --argjson r "$rev_avant" '.revision > $r and .status == "deployed" and (.description | test("Rollback"))' >/dev/null; then
      t_retour="$(maintenant)"
      printf '%s : retour arrière déployé (+%s s) : %s\n' "$(heure)" $((t_retour - t0)) "$(printf '%s' "$derniere" | jq -r '.description')"
      break
    fi
    sleep 5
  done
  printf '\nHistorique après :\n'
  historique_release
  printf '\nConditions de la HelmRelease :\n'
  kc -n collector get helmrelease application -o json | jq -r '.status.conditions[]? | "\(.type)=\(.status) \(.reason) : \(.message)"'
  kc -n controle rollout status deployment/controle --timeout=3m >/dev/null 2>&1 || true
  printf '\nContrôle après le retour arrière : %s\n\n' "$(kc -n controle get deployment controle -o jsonpath='{.spec.template.spec.containers[0].image} {.status.readyReplicas}/{.spec.replicas} prêt(s)')"
  if [ "$t_echec" -gt 0 ]; then
    resultat ok US-007-AC5-echec "version en échec à la réconciliation après $((t_echec - t0)) s (Deployment modifié : $([ "$t_deploye" -gt 0 ] && printf oui || printf 'non, échec au crochet'))"
  else
    resultat ko US-007-AC5-echec "aucune révision en échec observée"
  fi
  if [ "$t_retour" -gt 0 ]; then
    resultat ok US-007-AC5-retour "retour arrière automatique par Flux $((t_retour - t0)) s après la publication, $((t_retour - (t_echec > 0 ? t_echec : t0))) s après l'échec"
  else
    resultat ko US-007-AC5-retour "aucun retour arrière observé"
  fi
  if [ "$(kc -n controle get deployment controle -o jsonpath='{.spec.template.spec.containers[0].image}')" = "$image_saine" ] &&
    kc -n controle rollout status deployment/controle --timeout=10s >/dev/null 2>&1; then
    resultat ok US-007-AC5-version-saine "Contrôle revenu sur l'image précédente, disponible"
  else
    resultat ko US-007-AC5-version-saine "Contrôle pas revenu sur l'image précédente"
  fi
  printf '\n== Restauration de la HelmRelease (délai %s, valeur d'"'"'essai retirée)\n' "$TIMEOUT_AVANT"
  restaurer_release
  trap - EXIT
  if kc -n collector wait --for=condition=Ready helmrelease/application --timeout=12m >/dev/null; then
    spec_apres="$(kc -n collector get helmrelease application -o json | jq -S '.spec')"
    if [ "$spec_apres" = "$spec_avant" ]; then
      resultat ok US-007-AC5-restauration "spec de la HelmRelease identique à l'origine, release prête"
    else
      resultat ko US-007-AC5-restauration "spec de la HelmRelease différente de l'origine"
    fi
  else
    resultat ko US-007-AC5-restauration "HelmRelease non prête 12 min après la restauration"
  fi
  historique_release
  bilan
}

secondes_duree() { awk -v d="$1" 'BEGIN { n = d + 0; if (d ~ /m$/) n *= 60; print int(n) }'; }

journaux_k3d() {
  kc -n journaux logs -l app.kubernetes.io/name=fluent-bit --since=30m --tail=-1 --max-log-requests=10 | grep -F "$1" |
    jq -r '[.journal.time // "", .groupe // "", .origine // "", .journal.level // "", .journal.event // "", .journal.msg // "",
      .journal.article_id // "", (.journal.revision // "" | tostring), .journal.issue // ""] | @tsv' 2>/dev/null | sort || true
}

insights() {
  local requete="$1" debut="$2" fin="$3" id reponse statut _
  shift 3
  id="$(aws_lab logs start-query --log-group-names "$@" --start-time "$debut" --end-time "$fin" --query-string "$requete" | jq -r '.queryId')"
  for _ in $(seq 1 60); do
    reponse="$(aws_lab logs get-query-results --query-id "$id")"
    statut="$(printf '%s' "$reponse" | jq -r '.status')"
    case "$statut" in
      Complete) printf '%s' "$reponse"; return 0 ;;
      Failed | Cancelled | Timeout | Unknown) return 1 ;;
    esac
    sleep 2
  done
  return 1
}

parcours_aws() {
  insights "fields @timestamp, @log, origine, journal.level, journal.event, journal.msg, journal.article_id, journal.revision, journal.issue | filter journal.correlation_id = '$1' | sort @timestamp asc | limit 200" \
    "$2" "$(($(maintenant) + 60))" "${GROUPES[@]}" |
    jq -r '.results[] | map({(.field): .value}) | add | [."@timestamp", (."@log" // "" | split(":") | last), .origine // "",
      ."journal.level" // "", ."journal.event" // "", ."journal.msg" // "", ."journal.article_id" // "", ."journal.revision" // "",
      ."journal.issue" // ""] | @tsv'
}

reprendre_controle() {
  kc -n controle annotate scaledobject controle autoscaling.keda.sh/paused-replicas- >/dev/null 2>&1 || true
}

attendre_prets() {
  local ns="$1" voulu="$2" limite prets
  limite=$(($(maintenant) + $3))
  while [ "$(maintenant)" -lt "$limite" ]; do
    prets="$(kc -n "$ns" get deployment "$ns" -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)"
    if [ "$voulu" -eq 0 ]; then [ -z "$prets" ] || [ "$prets" -eq 0 ] && return 0; else [ "${prets:-0}" -ge "$voulu" ] && return 0; fi
    sleep 2
  done
  return 1
}

preuve_incident() {
  local correlation t_debut t_arret t_soumission t_reprise reponse code article revision parcours limite etat i
  preparer_urls
  if [ "$(profil)" = aws ]; then
    aws_lab sts get-caller-identity >/dev/null || echec "profil collector-lab indisponible (identifiants du lab à jour ?)"
  fi
  correlation="$(uuid)"
  t_debut="$(maintenant)"
  mkdir -p "$TRAVAIL"
  trap 'reprendre_controle; liberer; retirer_comptes_test; rm -f "$TRAVAIL/vendeur.json" "$TRAVAIL/vendeur.conf"' EXIT
  printf 'Identifiant de corrélation de l'"'"'incident : %s\n' "$correlation"
  jetons_test 1 "$TRAVAIL/vendeur.json"
  entete_jeton "$TRAVAIL/vendeur.json" 0 "$TRAVAIL/vendeur.conf"
  printf '\n%s : incident provoqué, Contrôle arrêté (KEDA en pause à 0 réplica)\n' "$(heure)"
  kc -n controle annotate scaledobject controle autoscaling.keda.sh/paused-replicas=0 --overwrite >/dev/null
  attendre_prets controle 0 180 || echec "Contrôle toujours en marche 3 min après la pause"
  t_arret="$(maintenant)"
  printf '%s : Contrôle arrêté (%s)\n' "$(heure)" "$(kc -n controle get deployment controle -o jsonpath='{.spec.replicas} réplica voulu, {.status.readyReplicas} prêt')"
  reponse="$(curl -s --max-time 15 -w '\n%{http_code}' -K "$TRAVAIL/vendeur.conf" -H "X-Correlation-Id: $correlation" \
    -H 'Content-Type: application/json' -X POST "$URL_MARCHE/marche/v1/vendeur/articles" \
    --data '{"titre":"Incident de contrôle US-014","description":"Article de preuve de la session AWS 3, état correct.","categorieId":"figurines","prix":{"montantCentimes":2500,"devise":"EUR"},"fraisDePort":{"montantCentimes":500,"devise":"EUR"}}')"
  code="${reponse##*$'\n'}"
  [ "$code" = 201 ] || echec "brouillon refusé ($code)"
  article="$(printf '%s' "${reponse%$'\n'*}" | jq -r '.id')"
  revision="$(printf '%s' "${reponse%$'\n'*}" | jq -r '.revision')"
  code="$(curl -s -o "$NUL" --max-time 15 -w '%{http_code}' -K "$TRAVAIL/vendeur.conf" -H "X-Correlation-Id: $correlation" \
    -H 'Content-Type: application/json' -X POST "$URL_MARCHE/marche/v1/vendeur/articles/$article/soumission" --data "{\"revision\":$revision}")"
  t_soumission="$(maintenant)"
  printf '%s : article %s (révision %s) soumis pendant l'"'"'arrêt : %s\n' "$(heure)" "$article" "$revision" "$code"
  [ "$code" = 202 ] || echec "soumission refusée ($code)"
  for i in $(seq 30 30 "$DUREE_INCIDENT"); do
    sleep 30
    etat="$(curl -s --max-time 10 -K "$TRAVAIL/vendeur.conf" "$URL_MARCHE/marche/v1/vendeur/articles/$article" | jq -r '.etat // "?"' 2>/dev/null || printf '?')"
    printf '%s : +%s s, article %s\n' "$(heure)" "$i" "$etat"
  done
  sleep $((DUREE_INCIDENT % 30))
  printf '%s : reprise, pause KEDA retirée\n' "$(heure)"
  reprendre_controle
  attendre_prets controle 1 300 || echec "Contrôle non revenu 5 min après la reprise"
  t_reprise="$(maintenant)"
  printf '%s : Contrôle de nouveau prêt (arrêt de %s s)\n' "$(heure)" $((t_reprise - t_arret))
  limite=$(($(maintenant) + 120))
  etat="en_controle"
  while [ "$etat" = en_controle ] && [ "$(maintenant)" -lt "$limite" ]; do
    sleep 5
    etat="$(curl -s --max-time 10 -K "$TRAVAIL/vendeur.conf" "$URL_MARCHE/marche/v1/vendeur/articles/$article" | jq -r '.etat // "?"' 2>/dev/null || printf '?')"
  done
  printf '%s : article %s\n' "$(heure)" "$etat"
  printf '\n== Événements Kubernetes du Contrôle pendant l'"'"'incident\n'
  kc -n controle get events --sort-by=.lastTimestamp -o custom-columns=HEURE:.lastTimestamp,OBJET:.involvedObject.name,RAISON:.reason,MESSAGE:.message --no-headers |
    grep -iE 'scal|killing|started|created' | tail -n 8 || true
  printf '\n== Parcours de %s dans les journaux centralisés (%s)\n' "$correlation" "$([ "$(profil)" = aws ] && printf 'CloudWatch Logs Insights, /collector/app et /collector/audit' || printf 'Fluent Bit, k3d')"
  printf 'horodatage\tgroupe\torigine\tniveau\tévénement\tmessage\tarticle\trévision\tissue\n'
  limite=$(($(maintenant) + 420))
  parcours=""
  while [ "$(maintenant)" -lt "$limite" ]; do
    if [ "$(profil)" = aws ]; then parcours="$(parcours_aws "$correlation" $((t_debut - 300)) || true)"; else parcours="$(journaux_k3d "$correlation")"; fi
    grep -q 'controle.resultat_applique' <<<"$parcours" && break
    sleep 20
  done
  printf '%s\n\n' "$parcours"
  if [ "$(cut -f3 <<<"$parcours" | cut -d/ -f1 | sort -u | grep -cE '^(place-de-marche|controle)$' || true)" -ge 2 ]; then
    resultat ok US-014-AC3-parcours "$(grep -c . <<<"$parcours") événements de la Place de marché et du Contrôle retrouvés par l'identifiant"
  else
    resultat ko US-014-AC3-parcours "parcours incomplet : services $(cut -f3 <<<"$parcours" | cut -d/ -f1 | sort -u | paste -sd, -)"
  fi
  if grep -q 'controle.demande_relancee' <<<"$parcours"; then
    resultat ok US-014-AC3-cause "demande relancée faute de résultat (controle.demande_relancee) pendant l'arrêt du Contrôle, résultat seulement après la reprise"
  elif [ "$DUREE_INCIDENT" -lt 130 ]; then
    resultat ko US-014-AC3-cause "incident plus court que le délai de relance (2 min) : relancer avec --duree-incident 150"
  else
    resultat ko US-014-AC3-cause "aucune relance journalisée pendant l'arrêt"
  fi
  if awk -F'\t' -v a="$article" '$2 ~ /audit$/ && $5 == "controle.resultat_applique" && $7 == a && $8 != "" && $9 != ""' <<<"$parcours" | grep -q .; then
    resultat ok US-014-AC4-audit "événement d'audit horodaté dans /collector/audit : article, révision $revision, issue $(awk -F'\t' '$5 == "controle.resultat_applique" { print $9; exit }' <<<"$parcours")"
  else
    resultat ko US-014-AC4-audit "aucun événement d'audit controle.resultat_applique pour l'article $article"
  fi
  printf 'Durées : arrêt → soumission %s s ; soumission → reprise %s s\n' $((t_soumission - t_arret)) $((t_reprise - t_soumission))
  bilan
}

compter_aws() {
  aws_lab logs filter-log-events --log-group-name "$1" --start-time "$(($2 * 1000))" --end-time "$(($3 * 1000))" \
    --filter-pattern "\"$4\"" | jq '.events | length'
}

compte_insights() {
  local requete="$1" debut="$2" fin="$3"
  shift 3
  insights "$requete" "$debut" "$fin" "$@" | jq -r '[.results[0][]? | select(.field == "n") | .value][0] // "0"'
}

preuve_presignees() {
  local debut fin ids id generees=0 n csp total motif cas ligne groupe
  preparer_urls
  charger_session
  if [ -n "$DEPUIS" ]; then debut="$(date -u -d "$DEPUIS" +%s)"; else debut="${DEBUT_ALLUMAGE:-$(($(maintenant) - 4 * 3600))}"; fi
  printf 'Fenêtre de recherche : depuis %s (%s)\n' "$(date -u -d "@$debut" +%Y-%m-%dT%H:%M:%SZ)" "$([ -n "$DEPUIS" ] && printf -- '--depuis' || printf 'début de l'"'"'allumage de la session')"
  if [ "$(profil)" = aws ]; then
    printf '\n== Politique de sécurité du contenu servie par le front\n'
    csp="$(curl -sSI --max-time 15 "$URL_MARCHE/" | tr -d '\r' | sed -n 's/^[Cc]ontent-[Ss]ecurity-[Pp]olicy: *//p')"
    printf '%s\n' "$csp" | tr ';' '\n' | sed 's/^ *//' | grep -E '^img-src' || true
    if printf '%s' "$csp" | tr ';' '\n' | grep -E '^ *img-src' | grep -qE 'https://collector-photos-[0-9a-f]{10}\.s3[.a-z0-9-]*\.amazonaws\.com'; then
      resultat ok US-020-AC8-csp "img-src limité au bucket des photos (hôte exact) et à l'origine du site"
    else
      resultat ko US-020-AC8-csp "img-src sans l'hôte du bucket des photos"
    fi
  fi
  printf '\n== URL présignées générées pendant la fenêtre (fiches publiques avec photo)\n'
  ids="$(curl -fsS --max-time 15 "$URL_MARCHE/marche/v1/articles?taille=10" | jq -r '.elements[].id')"
  for id in $ids; do
    n="$(curl -s --max-time 15 "$URL_MARCHE/marche/v1/articles/$id/photos" | grep -o 'X-Amz-Signature' | grep -c . || true)"
    generees=$((generees + n))
  done
  printf '%s URL présignée(s) servie(s) par l'"'"'API sur %s fiche(s) (non reproduites ici)\n' "$generees" "$(grep -c . <<<"$ids" || true)"
  if [ "$generees" -gt 0 ]; then
    resultat ok US-020-AC8-generees "URL présignées réellement émises dans la fenêtre : la recherche n'est pas vide par construction"
  else
    resultat ko US-020-AC8-generees "aucune URL présignée émise : amorcer le catalogue (photos) puis rejouer"
  fi
  printf '\nAttente de 90 s : acheminement Fluent Bit → CloudWatch\n'
  sleep 90
  fin="$(maintenant)"
  printf '\n== Occurrences dans les journaux du %s au %s\n' "$(date -u -d "@$debut" +%H:%M:%SZ)" "$(date -u -d "@$fin" +%H:%M:%SZ)"
  total=0
  if [ "$(profil)" = aws ]; then
    printf 'groupe;événements de la fenêtre;X-Amz-Signature;X-Amz-Credential;X-Amz-Security-Token;insensible à la casse\n'
    for groupe in "${GROUPES[@]}"; do
      ligne="$groupe;$(compte_insights 'stats count(*) as n' "$debut" "$fin" "$groupe")"
      for motif in X-Amz-Signature X-Amz-Credential X-Amz-Security-Token; do
        cas="$(compter_aws "$groupe" "$debut" "$fin" "$motif")"
        ligne+=";$cas"
        total=$((total + cas))
      done
      cas="$(compte_insights 'filter @message like /(?i)x-amz-(signature|credential|security-token)/ | stats count(*) as n' "$debut" "$fin" "$groupe")"
      ligne+=";$cas"
      total=$((total + cas))
      printf '%s\n' "$ligne"
    done
    n="$(compte_insights 'stats count(*) as n' "$debut" "$fin" "${GROUPES[@]}")"
  else
    n="$(kc -n journaux logs -l app.kubernetes.io/name=fluent-bit --since=4h --tail=-1 --max-log-requests=10 | grep -c . || true)"
    total="$(kc -n journaux logs -l app.kubernetes.io/name=fluent-bit --since=4h --tail=-1 --max-log-requests=10 | grep -ciE 'x-amz-(signature|credential|security-token)' || true)"
    printf 'journaux Fluent Bit (k3d) : %s lignes, %s occurrence(s)\n' "$n" "$total"
  fi
  if [ "$total" -eq 0 ] && [ "${n:-0}" -gt 0 ]; then
    resultat ok US-020-AC8-journaux "aucune URL présignée dans $n événements journalisés de la fenêtre"
  elif [ "$total" -eq 0 ]; then
    resultat ko US-020-AC8-journaux "aucun événement journalisé dans la fenêtre : recherche vide"
  else
    resultat ko US-020-AC8-journaux "$total occurrence(s) de paramètres présignés dans les journaux"
  fi
  bilan
}

preuve_reservations() {
  local sortie code=0 total
  sortie="$(bash "$RACINE_TOOLS/demo.sh" --contexte "$CONTEXTE" --reservations 2>&1)" || code=$?
  printf 'Requête (rôle de migration de transactions, Job éphémère) : commandes d'"'"'un même article dont les fenêtres de réservation se chevauchent\n\n%s\n\n' "$sortie"
  total="$(sed -n 's/.*US-033 AC3 : \([0-9]*\) commande(s) en base.*/\1/p' <<<"$sortie" | tail -n 1)"
  if [ "$code" -eq 0 ] && [ "${total:-0}" -gt 0 ]; then
    resultat ok US-033-AC3 "$total commande(s) en base, aucune double réservation"
  elif [ "$code" -eq 0 ]; then
    resultat ko US-033-AC3 "aucune commande en base : réserver pendant un tir (tir-poste) avant ce contrôle"
  else
    resultat ko US-033-AC3 "double réservation constatée ou contrôle en échec"
  fi
  bilan
}

preuve_reservation_pendant_tir() {
  local article reponse code1 code2 code3 commande1 commande3 reserve
  preparer_urls
  trap 'liberer; rm -f "$TRAVAIL"/acheteur-*.conf "$TRAVAIL/acheteurs.json"' EXIT
  jetons_test 2 "$TRAVAIL/acheteurs.json"
  entete_jeton "$TRAVAIL/acheteurs.json" 0 "$TRAVAIL/acheteur-1.conf"
  entete_jeton "$TRAVAIL/acheteurs.json" 1 "$TRAVAIL/acheteur-2.conf"
  article="$(curl -fsS --max-time 15 "$URL_MARCHE/marche/v1/articles?taille=50" | jq -r '[.elements[] | select(.reserve == false)][0].id // empty')"
  [ -n "$article" ] || echec "aucun article publié réservable"
  printf '%s : article %s, deux acheteurs de test, pendant le tir\n' "$(heure)" "$article"
  reponse="$(curl -s --max-time 15 -w '\n%{http_code}' -K "$TRAVAIL/acheteur-1.conf" -H 'Content-Type: application/json' \
    -X POST "$URL_TRANSACTIONS/transactions/v1/commandes" --data "{\"articleId\":\"$article\"}")"
  code1="${reponse##*$'\n'}"
  commande1="$(printf '%s' "${reponse%$'\n'*}" | jq -r '.id // empty' 2>/dev/null || true)"
  code2="$(curl -s -o "$NUL" --max-time 15 -w '%{http_code}' -K "$TRAVAIL/acheteur-2.conf" -H 'Content-Type: application/json' \
    -X POST "$URL_TRANSACTIONS/transactions/v1/commandes" --data "{\"articleId\":\"$article\"}")"
  reponse="$(curl -s --max-time 15 -w '\n%{http_code}' -K "$TRAVAIL/acheteur-1.conf" -H 'Content-Type: application/json' \
    -X POST "$URL_TRANSACTIONS/transactions/v1/commandes" --data "{\"articleId\":\"$article\"}")"
  code3="${reponse##*$'\n'}"
  commande3="$(printf '%s' "${reponse%$'\n'*}" | jq -r '.id // empty' 2>/dev/null || true)"
  reserve="$(curl -fsS --max-time 15 "$URL_MARCHE/marche/v1/articles/$article" | jq -r '.reserve')"
  printf 'acheteur 1 : %s (commande %s)\nacheteur 2, même article : %s\nacheteur 1, nouvel essai : %s (commande %s)\nfiche publique : reserve=%s\n\n' \
    "$code1" "${commande1:-?}" "$code2" "$code3" "${commande3:-?}" "$reserve"
  if [ "$code1" = 201 ] && [ -n "$commande1" ]; then resultat ok US-033-AC3-reservation "réservation et commande créées pendant le tir"; else resultat ko US-033-AC3-reservation "réservation refusée ($code1)"; fi
  if [ "$code2" = 409 ]; then resultat ok US-033-AC3-second-acheteur "second acheteur refusé (409, article indisponible)"; else resultat ko US-033-AC3-second-acheteur "second acheteur : $code2 (409 attendu)"; fi
  if [ "$code3" = 200 ] && [ "$commande3" = "$commande1" ]; then resultat ok US-033-AC3-rejeu "nouvel essai du même acheteur : même commande (200)"; else resultat ko US-033-AC3-rejeu "nouvel essai : $code3"; fi
  if [ "$reserve" = true ]; then resultat ok US-033-AC3-fiche "article affiché réservé"; else resultat ko US-033-AC3-fiche "article non marqué réservé"; fi
  bilan
}

script_verrou() {
  cat >"$1" <<SCRIPT
set -e
sleep 10
printf 'BEGIN;\nSET lock_timeout = %s;\nLOCK TABLE notification IN EXCLUSIVE MODE;\nSELECT %s, now();\nSELECT pg_sleep(%s);\nCOMMIT;\n' "'10s'" "'verrou-pose'" "$VERROU_S" |
  psql "\$MIG" -X -A -t -v ON_ERROR_STOP=1
echo verrou-leve
SCRIPT
}

releve_interactions() {
  kc -n interactions get deployment,hpa -o json | jq -r '
    def nombre: if type == "string" then (if endswith("m") then (.[:-1] | tonumber) / 1000 elif endswith("k") then (.[:-1] | tonumber) * 1000 else tonumber end) else . end;
    ([.items[] | select(.kind == "Deployment" and .metadata.name == "interactions")][0] // {}) as $d |
    ([.items[] | select(.kind == "HorizontalPodAutoscaler" and .metadata.name == "keda-hpa-interactions")][0] // {}) as $h |
    ($h.status.currentMetrics[0].external.current.averageValue // null) as $v |
    [($d.spec.replicas // 0), ($d.status.readyReplicas // 0),
     (if $v == null then -1 else (($v | nombre) * ($h.status.currentReplicas // 1) | floor) end)] | @tsv'
}

preuve_interactions_keda() {
  local job seuil t0 t_seuil=0 t_deux=0 t_leve=0 t_retour=0 voulus prets file initial limite
  job="preuve-verrou-$(date -u +%H%M%S)"
  seuil="$(kc -n interactions get scaledobject interactions -o jsonpath='{.spec.triggers[0].metadata.value}')"
  initial="$(releve_interactions)"
  printf 'Seuil KEDA de la file interactions.publication-decidee : %s message(s) par consommateur\nAvant : %s consommateur(s) voulu(s), %s prêt(s), file %s\n' \
    "$seuil" "$(cut -f1 <<<"$initial")" "$(cut -f2 <<<"$initial")" "$(cut -f3 <<<"$initial")"
  printf 'Ralentissement du consommateur : la table notification est verrouillée en écriture %s s (Job %s, rôle de migration), Interactions reste à 1 consommateur prêt mais n'"'"'acquitte plus, les décisions de la vague s'"'"'accumulent\n\n' "$VERROU_S" "$job"
  mkdir -p "$TRAVAIL"
  script_verrou "$TRAVAIL/preuve-verrou.sh"
  trap 'retirer_job interactions "$job"' EXIT
  job_psql interactions "$job" interactions-migration "$TRAVAIL/preuve-verrou.sh" $((VERROU_S + 120)) MIG=base-migration
  t0="$(maintenant)"
  printf 'heure\tvoulus\tprêts\tfile (vue par le HPA de KEDA)\n'
  limite=$((t0 + VERROU_S + 600))
  while [ "$(maintenant)" -lt "$limite" ]; do
    IFS=$'\t' read -r voulus prets file <<<"$(releve_interactions || printf '0\t0\t-1')"
    printf '%s\t%s\t%s\t%s\n' "$(heure)" "$voulus" "$prets" "$file"
    if [ "$t_leve" -eq 0 ] && [ -n "$(kc -n interactions get job "$job" -o jsonpath='{.status.succeeded}{.status.failed}' 2>/dev/null || true)" ]; then
      t_leve="$(maintenant)"
      printf '%s\tverrou levé, Job %s terminé\n' "$(heure)" "$job"
    fi
    [ "$t_seuil" -gt 0 ] || [ "${file:--1}" -le "$seuil" ] || t_seuil="$(maintenant)"
    [ "$t_deux" -gt 0 ] || [ "${prets:-0}" -lt 2 ] || t_deux="$(maintenant)"
    if [ "$t_deux" -gt 0 ] && [ "$t_leve" -gt 0 ] && [ "${voulus:-0}" -eq 1 ] && [ "${prets:-0}" -eq 1 ] && [ "${file:-1}" -le 0 ]; then
      t_retour="$(maintenant)"
      break
    fi
    sleep 3
  done
  printf '\n'
  if [ "$(cut -f2 <<<"$initial")" = 1 ]; then resultat ok US-033-AC2-depart "Interactions à 1 consommateur prêt avant la vague"; else resultat ko US-033-AC2-depart "départ à $(cut -f2 <<<"$initial") consommateur(s) prêt(s)"; fi
  if [ "$t_seuil" -gt 0 ] && [ "$t_deux" -gt 0 ] && [ $((t_deux - t_seuil)) -le 60 ]; then
    resultat ok US-033-AC2-montee "file au-dessus du seuil KEDA ($seuil) à +$((t_seuil - t0)) s, second consommateur prêt $((t_deux - t_seuil)) s plus tard (≤ 60 s)"
  elif [ "$t_seuil" -eq 0 ]; then
    resultat ko US-033-AC2-montee "file jamais au-dessus du seuil KEDA ($seuil) : vague trop faible ou verrou non posé"
  else
    resultat ko US-033-AC2-montee "second consommateur prêt $([ "$t_deux" -gt 0 ] && printf '%s s après le franchissement' $((t_deux - t_seuil)) || printf 'jamais')"
  fi
  if [ "$t_retour" -gt 0 ]; then
    resultat ok US-033-AC2-retour "retour à 1 consommateur, file vidée, $((t_retour - t_leve)) s après la levée du verrou"
  else
    resultat ko US-033-AC2-retour "pas de retour à 1 consommateur avec une file vide"
  fi
  bilan
}

afficher_tir() {
  local journal="$1" dossier="$2" code="$3"
  cat "$journal"
  if [ -n "$dossier" ]; then
    printf '\n== %s\n' "docs/mesures/charge/$dossier/evenements.md"
    cat "$CHARGE/$dossier/evenements.md"
    printf '\n'
    comparer_tirs "$CHARGE/$dossier"
  fi
  printf '\ncode de sortie de demo.sh : %s\n\n' "$code"
  if [ -n "$dossier" ] && grep -q 'code de sortie k6 0 (seuils respectés)' "$CHARGE/$dossier/evenements.md" && seuils_k6_respectes "$CHARGE/$dossier"; then
    resultat ok US-016-AC1 "k6 lancé depuis le poste à travers l'ALB (https://$DOMAINE) : code de sortie 0, seuils respectés"
  else
    resultat ko US-016-AC1 "k6 du poste : seuil dépassé ou tir incomplet"
  fi
  if [ -n "$dossier" ] && grep -q 'US-027 AC5 : test de limitation rejoué après le tir, 429' "$CHARGE/$dossier/evenements.md"; then
    resultat ok US-027-AC5 "429 obtenu après le retrait de la limite de tir"
  else
    resultat ko US-027-AC5 "429 non obtenu après le tir"
  fi
  bilan
}

commande_tir_poste() {
  local avant debut pid code=0 rc=0 dossier="" limite options=(--contexte "$CONTEXTE" --source poste) suivi journal_tir
  [ "$(profil)" = aws ] || options+=(--profil k3d)
  exiger_outils k6 kubectl helm jq curl openssl
  mkdir -p "$TRAVAIL"
  journal_tir="$TRAVAIL/tir-poste.log"
  avant="$(ls -1 "$CHARGE" 2>/dev/null || true)"
  debut="$(horodatage)"
  bash "$RACINE_TOOLS/demo.sh" "${options[@]}" >"$journal_tir" 2>&1 &
  pid=$!
  trap 'kill -TERM "$pid" 2>/dev/null || true' INT TERM
  tail -n +1 -f "$journal_tir" 2>/dev/null | masquer_preuve >&2 &
  suivi=$!
  journal "tir depuis le poste lancé (demo.sh --source poste), attente de la vague de soumissions"
  limite=$(($(maintenant) + 1200))
  while kill -0 "$pid" 2>/dev/null && [ "$(maintenant)" -lt "$limite" ]; do
    [ -n "$dossier" ] || dossier="$(nouveau_dossier_charge "$avant")"
    if [ -n "$dossier" ] && grep -q 'vague de soumissions :' "$CHARGE/$dossier/evenements.md" 2>/dev/null; then break; fi
    sleep 3
  done
  if kill -0 "$pid" 2>/dev/null && [ -n "$dossier" ]; then
    archiver US-033 reservation-pendant-tir "Réservation pendant le tir de charge (AC3)" preuve_reservation_pendant_tir || rc=1
    archiver US-033 interactions-keda "Mise à l'échelle KEDA d'Interactions pendant une vague de décisions (AC2)" preuve_interactions_keda || rc=1
  else
    rc=1
    journal "ATTENTION : vague de soumissions non observée, réservation et Interactions non joués pendant ce tir"
  fi
  wait "$pid" || code=$?
  trap - INT TERM
  kill "$suivi" 2>/dev/null || true
  [ -n "$dossier" ] || dossier="$(nouveau_dossier_charge "$avant")"
  exporter_tir "$dossier" "$debut"
  archiver US-016 tir-poste "Tir k6 depuis le poste à travers l'ALB (AC1)" afficher_tir "$journal_tir" "$dossier" "$code" || rc=1
  archiver US-033 double-reservation "Aucune double réservation en base après le tir (AC3)" preuve_reservations || rc=1
  return "$rc"
}

preuve_etalonnage() {
  local avant debut code=0 dossier options=(--contexte "$CONTEXTE" --source cluster --perte aucune --sans-vague --sans-amorcage)
  [ "$(profil)" = aws ] || options+=(--profil k3d)
  avant="$(ls -1 "$CHARGE" 2>/dev/null || true)"
  debut="$(horodatage)"
  printf 'Tir d'"'"'étalonnage : demo.sh %s\n\n' "${options[*]}"
  bash "$RACINE_TOOLS/demo.sh" "${options[@]}" || code=$?
  dossier="$(nouveau_dossier_charge "$avant")"
  exporter_tir "$dossier" "$debut"
  [ -n "$dossier" ] || echec "archive du tir d'étalonnage introuvable"
  printf '\n== Comparaison (mêmes seuils : p95 < 500 ms, erreurs < 1 %%, contrôles ≥ 99 %%)\n'
  comparer_tirs "$CHARGE/$dossier" "$REFERENCE"
  printf '\nÉtalonnage : docs/mesures/charge/%s ; tir principal à quatre services : %s\n\n' "$dossier" "${REFERENCE#"$DEPOT"/}"
  if [ "$code" -eq 0 ] && seuils_k6_respectes "$CHARGE/$dossier"; then
    resultat ok US-033-AC1-etalonnage "tir d'étalonnage, code de sortie 0, seuils d'US-016 respectés"
  else
    resultat ko US-033-AC1-etalonnage "tir d'étalonnage : code $code"
  fi
  if seuils_k6_respectes "$REFERENCE"; then
    resultat ok US-033-AC1-quatre-services "tir à quatre services (vague, perte d'un pod) aux mêmes seuils : code 0 ; écarts reportés au relevé d'indicateurs"
  else
    resultat ko US-033-AC1-quatre-services "résumé du tir de référence absent ou seuil dépassé ($REFERENCE)"
  fi
  bilan
}

exiger_outils kubectl jq curl openssl git sha256sum sed awk
case "$PREUVE" in
  up) archiver US-004 up "Allumage chronométré, HTTPS 200 en 45 min au plus (AC2)" preuve_up ;;
  amorcage) archiver US-010 amorcage-double "Amorçage du jeu de démonstration rejoué sans doublon (AC3)" preuve_amorcage ;;
  base) archiver US-009 roles-base "Rôles de la base, refus côté base, TLS exigé, amorçage nettoyé (AC10)" preuve_base ;;
  flux-refus) archiver US-007 refus-non-signee "Empreinte non signée refusée, version saine conservée (AC4, cas négatif)" preuve_flux_refus ;;
  flux-retour) archiver US-007 retour-arriere "Retour arrière automatique de Flux sur une version en échec (AC5)" preuve_flux_retour ;;
  incident) archiver US-014-015 incident-correlation "Incident provoqué retrouvé par son identifiant de corrélation (US-014 AC3, AC4)" preuve_incident ;;
  presignees) archiver US-020 journaux-presignees "Aucune URL présignée dans les journaux, CSP limitée au bucket (AC8)" preuve_presignees ;;
  reservations) archiver US-033 double-reservation "Aucune double réservation en base (AC3)" preuve_reservations ;;
  etalonnage) archiver US-033 etalonnage "Tir d'étalonnage et comparaison au tir à quatre services (AC1)" preuve_etalonnage ;;
  tir-poste) commande_tir_poste ;;
esac
