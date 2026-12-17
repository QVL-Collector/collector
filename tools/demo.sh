#!/usr/bin/env bash
# Démonstration et tirs de charge (US-016, US-017, US-026, US-033 ; D13) : catalogue en paliers (nominal, montée, pic,
# descente), perte d'un pod ou d'un nœud au pic, vague de soumissions par des vendeurs de test pendant le pic ; suivi
# toutes les 5 s (pods, HPA, consommateurs KEDA, files, nœuds), délais relevés, retour au repos attendu, mesures
# archivées dans docs/mesures/charge/<date>/ (adresses masquées, MT7).
#   tools/demo.sh --contexte CONTEXTE [--profil k3d|aws] [--perte pod|noeud|aucune] [--sans-vague] [--sans-amorcage]
#                 [--source cluster|poste] [--base URL] [--emetteur URL] [--adresse-tir IP] [--repos-min N]
#   tools/demo.sh --contexte CONTEXTE --reservations
#   tools/demo.sh --contexte CONTEXTE --autoscaler
#   tools/demo.sh --contexte CONTEXTE [--profil k3d|aws] --amorcage-seul   (US-010 AC3 : amorçage du catalogue seul)
# --source : générateur du tir de consultation, Job k6 dans le cluster (défaut) ou k6 du poste par l'ALB (--base).
# La vague et l'amorçage partent toujours du poste (jetons hors dépôt, adresse du tir admise par la limite de débit).
# En fin de tir, la limite de débit nominale est rétablie et rejouée (429 attendu, US-027 AC5 ; D13).
# --autoscaler : pods de lest en attente faute de place, délai jusqu'au nœud prêt, retour au plancher (US-016 AC4).
# Débits et durées du profil surchargés par DEBIT_NOMINAL, DEBIT_PIC, NOMINAL, MONTEE, PIC, DESCENTE, FIN,
# DEBIT_VAGUE, DUREE_VAGUE, VENDEURS, ARTICLES_AMORCE, SEUIL_PERTE ; lest par LEST_CPU_M (millicœurs par pod).

set -euo pipefail
# shellcheck source=lib.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

usage() {
  sed -n '6,16p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
  exit 2
}

CONTEXTE=""
PROFIL=aws
PERTE=pod
VAGUE=1
AMORCAGE=1
SOURCE=cluster
BASE=""
EMETTEUR=""
ADRESSE_TIR=""
REPOS_MIN=""
RESERVATIONS=0
AUTOSCALER=0
AMORCAGE_SEUL=0
while [ "$#" -gt 0 ]; do
  case "$1" in
    --contexte) CONTEXTE="${2:-}"; shift 2 ;;
    --profil) PROFIL="${2:-}"; shift 2 ;;
    --perte) PERTE="${2:-}"; shift 2 ;;
    --sans-vague) VAGUE=0; shift ;;
    --sans-amorcage) AMORCAGE=0; shift ;;
    --source) SOURCE="${2:-}"; shift 2 ;;
    --base) BASE="${2:-}"; shift 2 ;;
    --emetteur) EMETTEUR="${2:-}"; shift 2 ;;
    --adresse-tir) ADRESSE_TIR="${2:-}"; shift 2 ;;
    --repos-min) REPOS_MIN="${2:-}"; shift 2 ;;
    --reservations) RESERVATIONS=1; shift ;;
    --autoscaler) AUTOSCALER=1; shift ;;
    --amorcage-seul) AMORCAGE_SEUL=1; shift ;;
    *) usage ;;
  esac
done
[ -n "$CONTEXTE" ] || usage
contexte_autorise "$CONTEXTE"
case "$PROFIL" in k3d | aws) ;; *) usage ;; esac
case "$PERTE" in pod | noeud | aucune) ;; *) usage ;; esac
case "$SOURCE" in cluster | poste) ;; *) usage ;; esac

K6_IMAGE="grafana/k6:2.4.0@sha256:d41bb79cd8de5a7ad619b53570e3712633e8bff0937010a5c6c57a4747e7a276"
POSTGRES_IMAGE="postgres:18.3@sha256:7e32e9833a6fb1c92c32552794cb6ed569d51b445a54907d35fc112ef39684db"
PAUSE_IMAGE="registry.k8s.io/pause:3.10.1@sha256:278fb9dbcca9518083ad1e11276933a2e96f23de604a3a08cc3c80002767d24c"
DOSSIER_CHARGE="$DEPOT/tests/charge"
BASE_CLUSTER="http://place-de-marche.place-de-marche.svc:8080"
PORT_TIR=18082
PORT_VAGUE=18083
PORT_SONDE=18084
SONDE_REQUETES=60
ARTICLE_SONDE="00000000-0000-0000-0000-000000000000"
: "${LEST_CPU_M:=900}"
PORT_TABLEAU=5665

if [ "$PROFIL" = k3d ]; then
  : "${DEBIT_NOMINAL:=5}" "${DEBIT_PIC:=60}" "${NOMINAL:=30s}" "${MONTEE:=30s}" "${PIC:=3m}" "${DESCENTE:=20s}" "${FIN:=20s}"
  : "${DEBIT_VAGUE:=20}" "${DUREE_VAGUE:=90s}" "${VENDEURS:=10}" "${ARTICLES_AMORCE:=60}" "${SEUIL_PERTE:=3}"
  REPOS_MIN="${REPOS_MIN:-6}"
else
  : "${DEBIT_NOMINAL:=30}" "${DEBIT_PIC:=300}" "${NOMINAL:=1m}" "${MONTEE:=1m}" "${PIC:=4m}" "${DESCENTE:=30s}" "${FIN:=30s}"
  : "${DEBIT_VAGUE:=30}" "${DUREE_VAGUE:=2m}" "${VENDEURS:=20}" "${ARTICLES_AMORCE:=200}" "${SEUIL_PERTE:=4}"
  REPOS_MIN="${REPOS_MIN:-10}"
  BASE="${BASE:-https://$DOMAINE}"
  EMETTEUR="${EMETTEUR:-https://auth.$DOMAINE}"
fi

kc() { kubectl --context "$CONTEXTE" --request-timeout=30s "$@" | tr -d '\r'; }
hm() { helm --kube-context "$CONTEXTE" "$@"; }
secondes() { awk -v d="$1" 'BEGIN { n = d + 0; if (d ~ /m$/) n *= 60; if (d ~ /h$/) n *= 3600; print int(n) }'; }

HORODATAGE="$(date -u +%Y-%m-%dT%H%MZ)"
ARCHIVE="$DEPOT/docs/mesures/charge/$HORODATAGE-$PROFIL"
SESSION_TIR="$DOSSIER_SESSION/charge-$HORODATAGE"
CSV="$ARCHIVE/suivi.csv"
EVENEMENTS="$ARCHIVE/evenements.md"
PIDS=()
NOEUD_DRAINE=""
ADRESSE_POSEE=0
CODE_SONDE=0

nettoyer() {
  local pid
  for pid in "${PIDS[@]}"; do kill "$pid" 2>/dev/null || true; done
  [ -z "$NOEUD_DRAINE" ] || kc uncordon "$NOEUD_DRAINE" >/dev/null 2>&1 || true
  if [ "$ADRESSE_POSEE" -eq 1 ]; then
    if ! (retirer_adresse_tir); then
      journal "ATTENTION : limite de débit du tir peut-être encore posée ; vider placeDeMarche.limiteDebit.tirAdresse avant d'ouvrir l'ALB"
    elif ! (sonder_limitation); then
      journal "ATTENTION (US-027 AC5) : 429 non obtenu après le retrait de la limite de tir"
    fi
  fi
  kc delete -f "$(chemin_natif "$DOSSIER_CHARGE/k8s/tir.yaml")" --ignore-not-found --wait=false >/dev/null 2>&1 || true
  if [ -f "$SESSION_TIR/vendeurs" ]; then
    bash "$DOSSIER_CHARGE/jetons-vendeurs.sh" --contexte "$CONTEXTE" --retirer >/dev/null 2>&1 || true
  fi
  rm -rf "$SESSION_TIR"
}

evenement() {
  journal "$*"
  printf -- '- %s : %s\n' "$(date -u +%H:%M:%SZ)" "$*" | masquer_ip >>"$EVENEMENTS"
}

port_forward() {
  local ns="$1" cible="$2" port="$3" limite
  kubectl --context "$CONTEXTE" -n "$ns" port-forward "$cible" "$port:8080" >/dev/null 2>&1 &
  PIDS+=($!)
  limite=$(($(maintenant) + 30))
  until curl -s -o "$NUL" --max-time 3 "http://127.0.0.1:$port/sante"; do
    [ "$(maintenant)" -lt "$limite" ] || echec "port-forward $ns/$cible indisponible"
    sleep 1
  done
}

etat() {
  local ressources noeuds attente
  ressources="$(kc get deployments,hpa -A -o json)"
  noeuds="$(kc get nodes -o json | jq '[.items[] | select(.spec.unschedulable != true) |
    select(any(.status.conditions[]; .type == "Ready" and .status == "True"))] | length')"
  attente="$(kc get pods -A --field-selector=status.phase=Pending -o json |
    jq '[.items[] | select(any(.status.conditions[]?; .type == "PodScheduled" and .status == "False"))] | length')"
  printf '%s' "$ressources" | jq -r --arg h "$(date -u +%H:%M:%S)" --arg n "$noeuds" --arg a "$attente" '
    def d($ns): [.items[] | select(.kind == "Deployment" and .metadata.namespace == $ns and .metadata.name == $ns)][0] // {};
    def h($ns; $nom): [.items[] | select(.kind == "HorizontalPodAutoscaler" and .metadata.namespace == $ns and .metadata.name == $nom)][0] // {};
    def cpu($ns): (h($ns; $ns).status.currentMetrics[0].resource.current.averageUtilization // "");
    def nombre: if type == "string" and endswith("m") then (.[:-1] | tonumber) / 1000 elif type == "string" then tonumber else . end;
    def file($ns): (h($ns; "keda-hpa-\($ns)") as $x | ($x.status.currentMetrics[0].external.current.averageValue // null) as $v |
      if $v == null then "" else (($v | nombre) * ($x.status.currentReplicas // 1) | floor) end);
    [$h, (d("place-de-marche").spec.replicas // 0), (d("place-de-marche").status.readyReplicas // 0), cpu("place-de-marche"),
     (d("front").status.readyReplicas // 0), cpu("front"),
     (d("controle").spec.replicas // 0), (d("controle").status.readyReplicas // 0), file("controle"),
     (d("interactions").spec.replicas // 0), (d("interactions").status.readyReplicas // 0), file("interactions"),
     $n, $a] | map(tostring) | join(";")'
}

suivre() {
  local ligne
  printf 'horodatage;pdm_voulus;pdm_prets;pdm_cpu;front_prets;front_cpu;controle_voulus;controle_prets;controle_file;interactions_voulus;interactions_prets;interactions_file;noeuds_prets;pods_non_planifies\n' >"$CSV"
  while :; do
    ligne="$(etat 2>/dev/null || true)"
    if [ -n "$ligne" ]; then
      printf '%s\n' "$ligne" >>"$CSV"
      printf '%s' "$ligne" | awk -F';' '{ printf "[%s] marche %s/%s pods (cpu %s%%) | front %s | controle %s/%s (file %s) | interactions %s/%s (file %s) | noeuds %s | non planifiés %s\n",
        $1, $3, $2, $4, $5, $8, $7, $9, $11, $10, $12, $13, $14 }' >&2
    fi
    sleep 5
  done
}

valeur_deploiement() {
  kc -n "$1" get deployment "$1" -o jsonpath="{.spec.template.spec.containers[0].env[?(@.name==\"$2\")].value}"
}

poser_tir_adresse() {
  local adresse="$1" limite
  if kc -n collector get helmrelease application >/dev/null 2>&1; then
    kc -n collector patch helmrelease application --type merge \
      -p "{\"spec\":{\"values\":{\"placeDeMarche\":{\"limiteDebit\":{\"tirAdresse\":\"$adresse\"}}}}}" >/dev/null
    kc -n collector annotate helmrelease application --overwrite "reconcile.fluxcd.io/requestedAt=$(date -u +%s)" >/dev/null
  else
    hm upgrade application "$(chemin_natif "$DEPOT/infra/application")" -n collector --reuse-values \
      --set "placeDeMarche.limiteDebit.tirAdresse=$adresse" --wait --timeout 10m >/dev/null
  fi
  limite=$(($(maintenant) + 600))
  until [ "$(valeur_deploiement place-de-marche LIMITE_DEBIT_TIR_ADRESSE || true)" = "$adresse" ]; do
    [ "$(maintenant)" -lt "$limite" ] || echec "limite de débit du tir non appliquée (adresse « $adresse » attendue)"
    sleep 5
  done
  kc -n place-de-marche rollout status deployment/place-de-marche --timeout=5m >/dev/null
}

appliquer_adresse_tir() {
  ADRESSE_POSEE=1
  if [ "$(valeur_deploiement place-de-marche LIMITE_DEBIT_TIR_ADRESSE)" = "$ADRESSE_TIR" ]; then
    journal "limite de débit du tir déjà posée pour l'adresse du poste (D13 voie b)"
    return 0
  fi
  poser_tir_adresse "$ADRESSE_TIR"
  journal "limite de débit du tir posée pour l'adresse du poste (D13 voie b), Place de marché redéployée"
}

retirer_adresse_tir() {
  [ "$ADRESSE_POSEE" -eq 1 ] || return 0
  poser_tir_adresse ""
  ADRESSE_POSEE=0
  evenement "limite de débit du tir retirée (tirAdresse vide), Place de marché redéployée avec la limite nominale"
}

sonder_limitation() {
  local base codes="" i options=()
  mkdir -p "$SESSION_TIR"
  [ -z "$EMETTEUR" ] || options+=(--emetteur "$EMETTEUR")
  if [ "$PROFIL" = k3d ]; then
    port_forward place-de-marche svc/place-de-marche "$PORT_SONDE"
    base="http://127.0.0.1:$PORT_SONDE"
  else
    base="${BASE_VAGUE:-https://$DOMAINE}"
  fi
  : >"$SESSION_TIR/vendeurs"
  bash "$DOSSIER_CHARGE/jetons-vendeurs.sh" --contexte "$CONTEXTE" --nombre 1 --sortie "$SESSION_TIR/sonde.json" \
    "${options[@]}" >/dev/null
  (umask 077 && jq -r '.[0].jeton' "$SESSION_TIR/sonde.json" | sed 's/.*/header = "Authorization: Bearer &"/' >"$SESSION_TIR/sonde.conf")
  codes="$(seq 1 "$SONDE_REQUETES" | xargs -P 8 -I{} curl -s -o "$NUL" -w '%{http_code} ' --max-time 5 \
    -K "$SESSION_TIR/sonde.conf" -X POST -H 'Content-Type: application/json' --data '{"revision":1}' \
    "$base/marche/v1/vendeur/articles/$ARTICLE_SONDE/soumission" || true)"
  i="$(tr ' ' '\n' <<<"$codes" | grep -c '^429$' || true)"
  if [ "$i" -gt 0 ]; then
    evenement "US-027 AC5 : test de limitation rejoué après le tir, $i réponses 429 sur $SONDE_REQUETES requêtes en rafale (limite nominale rétablie)"
    return 0
  fi
  CODE_SONDE=1
  evenement "US-027 AC5 : aucun 429 en $SONDE_REQUETES requêtes après le tir (codes :$(tr ' ' '\n' <<<"$codes" | grep . | sort | uniq -c | awk '{ printf " %s×%s", $1, $2 }'))"
  return 1
}

preparer_vague() {
  mkdir -p "$SESSION_TIR"
  if [ "$PROFIL" = k3d ]; then
    port_forward place-de-marche svc/place-de-marche "$PORT_VAGUE"
    BASE_VAGUE="http://127.0.0.1:$PORT_VAGUE"
  else
    BASE_VAGUE="$BASE"
  fi
}

jetons() {
  local options=()
  [ -z "$EMETTEUR" ] || options+=(--emetteur "$EMETTEUR")
  : >"$SESSION_TIR/vendeurs"
  bash "$DOSSIER_CHARGE/jetons-vendeurs.sh" --contexte "$CONTEXTE" --nombre "$VENDEURS" \
    --sortie "$SESSION_TIR/jetons.json" "${options[@]}"
}

k6_poste() {
  local script="$1" sortie="$2"
  shift 2
  env "$@" k6 run --no-color --quiet "$(chemin_natif "$DOSSIER_CHARGE/$script")" >"$sortie" 2>&1
}

total_catalogue() {
  curl -fsS --max-time 10 --retry 6 --retry-delay 5 --retry-all-errors "$BASE_VAGUE/marche/v1/articles" | jq -r '.total // 0'
}

amorcer() {
  local total limite
  total="$(total_catalogue)"
  if [ "$total" -ge 20 ]; then
    journal "catalogue déjà garni ($total articles publiés), amorçage sauté"
    return 0
  fi
  jetons
  evenement "amorçage : $ARTICLES_AMORCE articles soumis par $VENDEURS vendeurs de test"
  k6_poste soumissions.js "$SESSION_TIR/amorcage.txt" BASE="$BASE_VAGUE" JETONS="$(chemin_natif "$SESSION_TIR/jetons.json")" \
    AMORCAGE=1 NOMBRE="$ARTICLES_AMORCE" || { tail -n 20 "$SESSION_TIR/amorcage.txt" >&2; echec "amorçage du catalogue en échec"; }
  limite=$(($(maintenant) + 180))
  until [ "$(total_catalogue)" -ge 20 ]; do
    [ "$(maintenant)" -lt "$limite" ] || echec "catalogue toujours vide 3 min après l'amorçage (Contrôle, canal ?)"
    sleep 5
  done
  evenement "catalogue garni : $(total_catalogue) articles publiés"
}

script_resume() { sed -n '/^<<<RESUME$/,/^RESUME>>>$/p' "$1" | sed '1d;$d'; }

lancer_tir() {
  local env_tir=(BASE DEBIT_NOMINAL DEBIT_PIC NOMINAL MONTEE PIC DESCENTE FIN) v pod limite
  if [ "$SOURCE" = poste ]; then
    [ -n "$BASE" ] || { port_forward place-de-marche svc/place-de-marche "$PORT_TIR"; BASE="http://127.0.0.1:$PORT_TIR"; }
    (
      code=0
      k6_poste catalogue.js "$SESSION_TIR/catalogue.txt" K6_WEB_DASHBOARD=true \
        K6_WEB_DASHBOARD_EXPORT="$(chemin_natif "$ARCHIVE/catalogue-rapport.html")" BASE="$BASE" DEBIT_NOMINAL="$DEBIT_NOMINAL" \
        DEBIT_PIC="$DEBIT_PIC" NOMINAL="$NOMINAL" MONTEE="$MONTEE" PIC="$PIC" DESCENTE="$DESCENTE" FIN="$FIN" || code=$?
      printf '%s' "$code" >"$SESSION_TIR/catalogue.code"
    ) &
    PID_TIR=$!
    evenement "tir de consultation lancé depuis le poste, tableau de bord k6 : http://127.0.0.1:$PORT_TABLEAU"
    return 0
  fi
  BASE="$BASE_CLUSTER"
  kc apply -f "$(chemin_natif "$DOSSIER_CHARGE/k8s/tir.yaml")" >/dev/null
  kc -n charge create configmap tir-scripts --from-file=catalogue.js="$(chemin_natif "$DOSSIER_CHARGE/catalogue.js")" \
    --from-file=resume.js="$(chemin_natif "$DOSSIER_CHARGE/resume.js")" --dry-run=client -o yaml | kc apply -f - >/dev/null
  JOB_TIR="tir-catalogue-$(date -u +%H%M%S)"
  {
    printf 'apiVersion: batch/v1\nkind: Job\nmetadata:\n  name: %s\n  namespace: charge\nspec:\n' "$JOB_TIR"
    printf '  backoffLimit: 0\n  ttlSecondsAfterFinished: 3600\n  template:\n    metadata:\n      labels: { app.kubernetes.io/name: k6 }\n'
    printf '    spec:\n      restartPolicy: Never\n      automountServiceAccountToken: false\n'
    printf '      securityContext: { runAsNonRoot: true, runAsUser: 12345, runAsGroup: 12345, seccompProfile: { type: RuntimeDefault } }\n'
    printf '      affinity:\n        podAntiAffinity:\n          preferredDuringSchedulingIgnoredDuringExecution:\n'
    printf '            - weight: 100\n              podAffinityTerm:\n                topologyKey: kubernetes.io/hostname\n'
    printf '                namespaces: [place-de-marche]\n                labelSelector: { matchLabels: { app.kubernetes.io/name: place-de-marche } }\n'
    printf '      containers:\n        - name: k6\n          image: %s\n          command: [sh, -c]\n' "$K6_IMAGE"
    printf '          args: ["k6 run --no-color --quiet /scripts/catalogue.js; s=$?; echo \\"<<<HTML\\"; gzip -c /tmp/rapport.html | base64; echo \\"HTML>>>\\"; exit $s"]\n'
    printf '          env:\n            - { name: K6_WEB_DASHBOARD, value: "true" }\n            - { name: K6_WEB_DASHBOARD_EXPORT, value: /tmp/rapport.html }\n'
    for v in "${env_tir[@]}"; do printf '            - { name: %s, value: "%s" }\n' "$v" "${!v}"; done
    printf '          resources:\n            requests: { cpu: 250m, memory: 128Mi }\n            limits: { cpu: "1", memory: 512Mi }\n'
    printf '          securityContext: { allowPrivilegeEscalation: false, readOnlyRootFilesystem: true, capabilities: { drop: [ALL] } }\n'
    printf '          volumeMounts:\n            - { name: scripts, mountPath: /scripts, readOnly: true }\n            - { name: tmp, mountPath: /tmp }\n'
    printf '      volumes:\n        - name: scripts\n          configMap: { name: tir-scripts }\n        - name: tmp\n          emptyDir: { sizeLimit: 64Mi }\n'
  } | kc apply -f - >/dev/null
  limite=$(($(maintenant) + 60))
  until pod="$(kc -n charge get pods -l "job-name=$JOB_TIR" -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)" && [ -n "$pod" ]; do
    [ "$(maintenant)" -lt "$limite" ] || echec "pod k6 non créé"
    sleep 2
  done
  kc -n charge wait --for=condition=Ready "pod/$pod" --timeout=3m >/dev/null || echec "pod k6 non démarré"
  kubectl --context "$CONTEXTE" -n charge port-forward "pod/$pod" "$PORT_TABLEAU:$PORT_TABLEAU" >/dev/null 2>&1 &
  PIDS+=($!)
  evenement "tir de consultation lancé dans le cluster (Job $JOB_TIR), tableau de bord k6 : http://127.0.0.1:$PORT_TABLEAU"
}

tir_termine() {
  if [ "$SOURCE" = poste ]; then
    if kill -0 "$PID_TIR" 2>/dev/null; then return 1; fi
  else
    [ -n "$(kc -n charge get job "$JOB_TIR" -o jsonpath='{.status.succeeded}{.status.failed}')" ]
  fi
}

recuperer_tir() {
  local code
  if [ "$SOURCE" = poste ]; then
    wait "$PID_TIR" 2>/dev/null || true
    code="$(cat "$SESSION_TIR/catalogue.code" 2>/dev/null || printf 1)"
  else
    kc -n charge logs "job/$JOB_TIR" >"$SESSION_TIR/catalogue.txt"
    sed -n '/^<<<HTML$/,/^HTML>>>$/p' "$SESSION_TIR/catalogue.txt" | sed '1d;$d' | base64 -d 2>/dev/null |
      gzip -dc >"$ARCHIVE/catalogue-rapport.html" 2>/dev/null || true
    code=1
    [ "$(kc -n charge get job "$JOB_TIR" -o jsonpath='{.status.succeeded}')" != 1 ] || code=0
  fi
  script_resume "$SESSION_TIR/catalogue.txt" | masquer_ip >"$ARCHIVE/catalogue-resume.json"
  sed '/^<<<RESUME$/,$d' "$SESSION_TIR/catalogue.txt" | masquer_ip >&2
  CODE_TIR="$code"
  evenement "tir de consultation terminé, code de sortie k6 $code ($([ "$code" = 0 ] && printf 'seuils respectés' || printf 'seuil dépassé'))"
}

lancer_vague() {
  jetons
  evenement "vague de soumissions : $DEBIT_VAGUE soumissions/s pendant $DUREE_VAGUE, un vendeur par utilisateur virtuel ($VENDEURS)"
  (
    code=0
    k6_poste soumissions.js "$SESSION_TIR/vague.txt" BASE="$BASE_VAGUE" JETONS="$(chemin_natif "$SESSION_TIR/jetons.json")" \
      DEBIT_VAGUE="$DEBIT_VAGUE" DUREE_VAGUE="$DUREE_VAGUE" || code=$?
    printf '%s' "$code" >"$SESSION_TIR/vague.code"
  ) &
  PID_VAGUE=$!
}

recuperer_vague() {
  [ -n "${PID_VAGUE:-}" ] || return 0
  wait "$PID_VAGUE" 2>/dev/null || true
  script_resume "$SESSION_TIR/vague.txt" | masquer_ip >"$ARCHIVE/vague-resume.json"
  evenement "vague de soumissions terminée, code de sortie k6 $(cat "$SESSION_TIR/vague.code" 2>/dev/null || printf '?')"
}

pods_prets_pdm() {
  kc -n place-de-marche get pods -l app.kubernetes.io/name=place-de-marche \
    -o jsonpath='{range .items[*]}{.metadata.name} {.status.containerStatuses[0].ready}{"\n"}{end}' | awk '$2 == "true" { print $1 }'
}

perdre_pod() {
  local prets victime nombre t0 limite
  prets="$(pods_prets_pdm || true)"
  victime="$(head -n 1 <<<"$prets")"
  if [ -z "$victime" ]; then
    evenement "perte d'un pod : aucun pod prêt, perte sautée"
    return 0
  fi
  nombre="$(grep -c . <<<"$prets")"
  t0="$(maintenant)"
  kc -n place-de-marche delete pod "$victime" --force --grace-period=0 >/dev/null 2>&1 || {
    evenement "perte d'un pod : suppression de $victime refusée"
    return 0
  }
  evenement "perte d'un pod : $victime supprimé de force ($nombre pods prêts)"
  limite=$((t0 + 180))
  until [ "$({ pods_prets_pdm || true; } | grep -vxF "$victime" | grep -c . || true)" -ge "$nombre" ]; do
    [ "$(maintenant)" -lt "$limite" ] || { evenement "perte d'un pod : $nombre pods prêts non retrouvés en 180 s"; return 0; }
    sleep 1
  done
  evenement "perte d'un pod : retour à $nombre pods prêts en $(($(maintenant) - t0)) s (X10 : 60 s au plus)"
}

perdre_noeud() {
  local occupes noeud t0
  occupes="$(kc get pods -A -o json | jq -r '.items[] | select(
      (.metadata.namespace == "canal") or (.metadata.namespace == "base-locale") or (.metadata.namespace == "identite") or
      (.metadata.namespace == "charge") or (.metadata.namespace == "keda")) | .spec.nodeName // empty' | sort -u || true)"
  noeud="$(kc -n place-de-marche get pods -l app.kubernetes.io/name=place-de-marche -o jsonpath='{range .items[*]}{.spec.nodeName}{"\n"}{end}' |
    sort | uniq -c | sort -rn | awk '{ print $2 }' | grep -vxF -f <(printf '%s\n' "$occupes" | grep .) | head -n 1 || true)"
  [ -n "$noeud" ] || { evenement "perte d'un nœud : aucun nœud de la Place de marché sans broker, base, Keycloak, KEDA ni k6 ; drain sauté"; return 0; }
  t0="$(maintenant)"
  NOEUD_DRAINE="$noeud"
  evenement "perte d'un nœud : drain de $noeud (évictions, budget d'interruption respecté)"
  if kc drain "$noeud" --ignore-daemonsets --delete-emptydir-data --timeout=300s >"$SESSION_TIR/drain.txt" 2>&1; then
    evenement "perte d'un nœud : $noeud vidé en $(($(maintenant) - t0)) s ; refus du budget pendant le drain : $(grep -c 'disruption budget' "$SESSION_TIR/drain.txt" || true)"
  else
    evenement "perte d'un nœud : drain de $noeud non terminé en 300 s ($(grep -c 'disruption budget' "$SESSION_TIR/drain.txt" || true) refus du budget)"
  fi
}

attendre_repos() {
  local limite min_pdm t0 ligne
  min_pdm="$(kc -n place-de-marche get hpa place-de-marche -o jsonpath='{.spec.minReplicas}' 2>/dev/null || printf 1)"
  t0="$(maintenant)"
  limite=$((t0 + REPOS_MIN * 60))
  evenement "attente du retour au repos (Place de marché $min_pdm réplicas, Contrôle et Interactions 1), $REPOS_MIN min au plus"
  while [ "$(maintenant)" -lt "$limite" ]; do
    ligne="$(tail -n 1 "$CSV")"
    if printf '%s' "$ligne" | awk -F';' -v m="$min_pdm" '{ exit !($2 == m && $7 == 1 && $10 == 1) }'; then
      evenement "repos atteint $(($(maintenant) - t0)) s après la fin du tir"
      return 0
    fi
    sleep 10
  done
  evenement "repos non atteint en $REPOS_MIN min : $(tail -n 1 "$CSV")"
}

bilan() {
  local debut_pic="$1" debut_vague="$2" fin_tir="$3" cible
  cible="$(kc -n place-de-marche get hpa place-de-marche -o jsonpath='{.spec.metrics[0].resource.target.averageUtilization}' 2>/dev/null || true)"
  awk -F';' -v pic="$debut_pic" -v vague="$debut_vague" -v fin="$fin_tir" -v cible="${cible:-0}" '
    function s(h) { split(h, t, ":"); return t[1] * 3600 + t[2] * 60 + t[3] }
    NR == 2 { init = $2; ci = $7; ii = $10 }
    NR > 1 {
      x = s($1)
      if (!seuil && cible > 0 && $4 != "" && $4 + 0 >= cible) seuil = x
      if (!seuil && cible == 0 && $2 > init) seuil = x
      if (seuil && !pret && $3 > init) pret = x
      if ($2 > maxp) maxp = $2
      if (vague > 0 && x >= vague && !cs && $7 >= 2) cs = x
      if (vague > 0 && x >= vague && !c2 && $8 >= 2) c2 = x
      if (vague > 0 && x >= vague && !is && $10 >= 2) is = x
      if (vague > 0 && x >= vague && !i2 && $11 >= 2) i2 = x
      if ($7 > maxc) maxc = $7
      if ($10 > maxi) maxi = $10
      if ($14 > attente) attente = $14
      if ($13 > maxn) maxn = $13
      if (x >= fin && !retour && $2 == init) retour = x
      if (x >= fin && !retourc && $7 == ci && c2) retourc = x
    }
    END {
      printf "| Mesure | Valeur | Attendu |\n|---|---|---|\n"
      printf "| Place de marché au repos | %d réplicas | 2 (AWS) |\n", init
      printf "| %s → nouveau pod prêt | %s | ≤ 90 s (US-016 AC2) |\n", (cible > 0 ? "CPU ≥ cible du HPA (" cible " %)" : "Montée décidée par le HPA"), (seuil && pret) ? (pret - seuil) " s" : "non observé"
      printf "| Place de marché au plus | %d réplicas | ≤ 6 (US-016 AC2) |\n", maxp
      printf "| Retour à %d réplicas après le tir | %s | ≤ 10 min (US-016 AC3) |\n", init, retour ? (retour - fin) " s" : "non observé"
      printf "| Contrôle : seuil KEDA franchi → 2 consommateurs prêts | %s | ≤ 60 s (US-026 AC1) |\n", c2 ? (c2 - cs) " s (" (c2 - vague) " s après le début de la vague)" : "non observé"
      printf "| Contrôle au plus | %d consommateurs | ≤ 3 (US-026 AC1) |\n", maxc
      printf "| Contrôle de retour à %d | %s | après refroidissement (US-026 AC2) |\n", ci, retourc ? (retourc - fin) " s après la fin du tir" : "non observé"
      printf "| Interactions : seuil KEDA franchi → 2 consommateurs prêts | %s | ≤ 60 s (US-033 AC2) |\n", i2 ? (i2 - is) " s (" (i2 - vague) " s après le début de la vague)" : "non observé"
      printf "| Interactions au plus | %d consommateurs | ≤ 2 |\n", maxi
      printf "| Nœuds prêts au plus | %d | ≤ 4 |\n", maxn
      printf "| Pods non planifiables au plus | %d | 0 hors drain |\n", attente
    }' "$CSV"
}

noeuds_prets() {
  kc get nodes -o json | jq '[.items[] | select(any(.status.conditions[]; .type == "Ready" and .status == "True"))] | length'
}

repliques_lest() {
  kc get nodes -o json >"$SESSION_TIR/noeuds.json"
  kc get pods -A --field-selector=status.phase!=Succeeded,status.phase!=Failed -o json >"$SESSION_TIR/pods.json"
  jq -n --slurpfile n "$SESSION_TIR/noeuds.json" --slurpfile p "$SESSION_TIR/pods.json" --argjson lest "$LEST_CPU_M" '
    def milli: if endswith("m") then .[:-1] | tonumber else tonumber * 1000 end;
    ($p[0].items | map(select(.spec.nodeName != null)) | group_by(.spec.nodeName)
      | map({key: .[0].spec.nodeName, value: (map([.spec.containers[].resources.requests.cpu // "0" | milli] | add) | add)})
      | from_entries) as $demandes
    | [$n[0].items[] | select(.spec.unschedulable != true)
        | ((.status.allocatable.cpu | milli) - ($demandes[.metadata.name] // 0)) / $lest | floor | if . < 0 then 0 else . end]
    | add + 1'
}

poser_lest() {
  kc apply -f - >/dev/null <<YAML
apiVersion: apps/v1
kind: Deployment
metadata:
  name: lest
  namespace: charge
spec:
  replicas: $1
  selector:
    matchLabels: { app.kubernetes.io/name: lest }
  template:
    metadata:
      labels: { app.kubernetes.io/name: lest }
    spec:
      automountServiceAccountToken: false
      terminationGracePeriodSeconds: 0
      securityContext: { runAsNonRoot: true, runAsUser: 65535, runAsGroup: 65535, seccompProfile: { type: RuntimeDefault } }
      containers:
        - name: pause
          image: $PAUSE_IMAGE
          resources:
            requests: { cpu: ${LEST_CPU_M}m, memory: 16Mi }
            limits: { memory: 32Mi }
          securityContext: { allowPrivilegeEscalation: false, readOnlyRootFilesystem: true, capabilities: { drop: [ALL] } }
YAML
}

lest_en_attente() {
  kc -n charge get pods -l app.kubernetes.io/name=lest --field-selector=status.phase=Pending -o json |
    jq '[.items[] | select(any(.status.conditions[]?; .type == "PodScheduled" and .status == "False"))] | length'
}

scenario_autoscaler() {
  local plancher repliques t0 t_attente=0 t_pret=0 limite prets attente
  kc -n autoscaler get deployment cluster-autoscaler >/dev/null 2>&1 ||
    echec "Cluster Autoscaler absent (installé par up-flux.sh sur AWS seulement ; non testable sur k3d)"
  plancher="$(noeuds_prets)"
  repliques="$(repliques_lest)"
  kc apply -f "$(chemin_natif "$DOSSIER_CHARGE/k8s/tir.yaml")" >/dev/null
  t0="$(maintenant)"
  poser_lest "$repliques"
  evenement "lest : $repliques pods de ${LEST_CPU_M}m demandés sur $plancher nœuds prêts, un de plus que la place libre"
  limite=$((t0 + 600))
  while [ "$(maintenant)" -lt "$limite" ]; do
    prets="$(noeuds_prets || printf 0)"
    attente="$(lest_en_attente || printf 0)"
    [ "$t_attente" -gt 0 ] || [ "${attente:-0}" -eq 0 ] || {
      t_attente="$(maintenant)"
      evenement "lest : $attente pod(s) en attente faute de place"
    }
    if [ "${prets:-0}" -gt "$plancher" ]; then
      t_pret="$(maintenant)"
      break
    fi
    sleep 5
  done
  if [ "$t_pret" -gt 0 ] && [ "$t_attente" -gt 0 ]; then
    evenement "US-016 AC4 : nœud supplémentaire prêt $((t_pret - t_attente)) s après le premier pod en attente ($prets nœuds ; attendu ≤ 300 s, ≤ 4 nœuds)"
  elif [ "$t_attente" -eq 0 ]; then
    evenement "US-016 AC4 : aucun pod de lest en attente (place libre sous-estimée ?), aucun nœud demandé"
  else
    evenement "US-016 AC4 : aucun nœud supplémentaire prêt en 600 s"
  fi
  kc -n charge delete deployment lest --wait=false >/dev/null || true
  t0="$(maintenant)"
  evenement "lest retiré, attente du retour à $plancher nœuds (Cluster Autoscaler : nœud inutile 2 min, délai après ajout 2 min)"
  limite=$((t0 + 1200))
  until [ "$(kc get nodes -o name | grep -c . || true)" -le "$plancher" ]; do
    [ "$(maintenant)" -lt "$limite" ] || { evenement "US-016 AC4 : toujours plus de $plancher nœuds 20 min après le retrait du lest"; return 1; }
    sleep 10
  done
  evenement "US-016 AC4 : retour à $plancher nœuds $(($(maintenant) - t0)) s après le retrait du lest"
  [ "$t_pret" -gt 0 ] && [ $((t_pret - t_attente)) -le 300 ]
}

controler_reservations() {
  local job resultat
  job="controle-reservations-$(date -u +%H%M%S)"
  kc apply -f - >/dev/null <<YAML
apiVersion: batch/v1
kind: Job
metadata:
  name: $job
  namespace: transactions
spec:
  backoffLimit: 0
  ttlSecondsAfterFinished: 600
  activeDeadlineSeconds: 180
  template:
    metadata:
      labels: { app.kubernetes.io/name: transactions-migration }
    spec:
      restartPolicy: Never
      automountServiceAccountToken: false
      securityContext: { runAsNonRoot: true, runAsUser: 999, runAsGroup: 999, seccompProfile: { type: RuntimeDefault } }
      containers:
        - name: psql
          image: $POSTGRES_IMAGE
          command: ["sh", "-c", "sleep 10; psql \"\$BASE_DE_DONNEES_URL\" -X -A -t -c \"SELECT (SELECT count(*) FROM commande) || ';' || (SELECT count(*) FROM commande a JOIN commande b ON a.article_id = b.article_id AND a.id < b.id AND a.cree_le < b.echeance AND b.cree_le < a.echeance)\""]
          env:
            - name: BASE_DE_DONNEES_URL
              valueFrom: { secretKeyRef: { name: base-migration, key: BASE_DE_DONNEES_URL } }
          resources:
            requests: { cpu: 50m, memory: 32Mi }
            limits: { memory: 128Mi }
          securityContext: { allowPrivilegeEscalation: false, readOnlyRootFilesystem: true, capabilities: { drop: [ALL] } }
          volumeMounts:
            - { name: autorites, mountPath: /etc/autorites-rds, readOnly: true }
      volumes:
        - name: autorites
          configMap: { name: autorites-rds, optional: true }
YAML
  kc -n transactions wait --for=condition=complete "job/$job" --timeout=3m >/dev/null || {
    kc -n transactions logs "job/$job" | masquer >&2 || true
    echec "contrôle SQL des réservations en échec"
  }
  resultat="$(kc -n transactions logs "job/$job" | tr -d ' ')"
  kc -n transactions delete job "$job" --wait=false >/dev/null
  [[ "$resultat" =~ ^[0-9]+\;[0-9]+$ ]] || echec "contrôle SQL des réservations illisible"
  if [ "${resultat#*;}" = 0 ]; then
    journal "US-033 AC3 : ${resultat%;*} commande(s) en base, aucun article réservé deux fois (fenêtres de réservation qui se chevauchent : 0)"
  else
    echec "US-033 AC3 : ${resultat#*;} paire(s) de commandes d'un même article aux fenêtres de réservation qui se chevauchent (${resultat%;*} commande(s) en base)"
  fi
}

adresse_tir_par_defaut() {
  [ -z "$ADRESSE_TIR" ] || return 0
  if [ "$PROFIL" = k3d ]; then
    ADRESSE_TIR=127.0.0.1
  else
    ADRESSE_TIR="$(ip_poste)"
    ADRESSE_TIR="${ADRESSE_TIR%/32}"
  fi
}

exiger_outils kubectl helm jq curl awk
if [ "$RESERVATIONS" -eq 1 ]; then
  controler_reservations
  exit 0
fi
if [ "$AMORCAGE_SEUL" -eq 1 ]; then
  exiger_outils k6 openssl
  EVENEMENTS="$SESSION_TIR/evenements.md"
  mkdir -p "$SESSION_TIR"
  trap nettoyer EXIT
  adresse_tir_par_defaut
  appliquer_adresse_tir
  preparer_vague
  amorcer
  exit 0
fi
if [ "$AUTOSCALER" -eq 1 ]; then
  ARCHIVE="$ARCHIVE-autoscaler"
  EVENEMENTS="$ARCHIVE/evenements.md"
  mkdir -p "$ARCHIVE" "$SESSION_TIR"
  trap nettoyer EXIT
  printf '# Cluster Autoscaler du %s (US-016 AC4)\n\n' "$HORODATAGE" >"$EVENEMENTS"
  kc get nodes -o wide | masquer_ip >&2
  CODE_AUTOSCALER=0
  scenario_autoscaler || CODE_AUTOSCALER=1
  cat "$EVENEMENTS" >&2
  journal "mesures archivées dans docs/mesures/charge/$(basename "$ARCHIVE")"
  exit "$CODE_AUTOSCALER"
fi
[ "$VAGUE" -eq 0 ] && [ "$AMORCAGE" -eq 0 ] && [ "$SOURCE" = cluster ] || exiger_outils k6 openssl
mkdir -p "$ARCHIVE" "$SESSION_TIR"
trap nettoyer EXIT
printf '# Tir du %s (profil %s, source %s, perte %s, vague %s)\n\n' "$HORODATAGE" "$PROFIL" "$SOURCE" "$PERTE" \
  "$([ "$VAGUE" -eq 1 ] && printf oui || printf non)" >"$EVENEMENTS"
printf 'Débits : nominal %s req/s, pic %s req/s ; paliers 20s, %s, %s, %s, %s, %s ; vague %s/s pendant %s.\n\n' \
  "$DEBIT_NOMINAL" "$DEBIT_PIC" "$NOMINAL" "$MONTEE" "$PIC" "$DESCENTE" "$FIN" "$DEBIT_VAGUE" "$DUREE_VAGUE" >>"$EVENEMENTS"

kc get nodes -o wide | masquer_ip >&2
if [ "$VAGUE" -eq 1 ] || [ "$AMORCAGE" -eq 1 ]; then
  adresse_tir_par_defaut
  appliquer_adresse_tir
  preparer_vague
  [ "$AMORCAGE" -eq 0 ] || amorcer
fi

suivre &
PIDS+=($!)
sleep 6
T_DEBUT="$(maintenant)"
lancer_tir
DEBUT_PIC=$((T_DEBUT + 20 + $(secondes "$NOMINAL") + $(secondes "$MONTEE")))
FIN_PREVUE=$((DEBUT_PIC + $(secondes "$PIC") + $(secondes "$DESCENTE") + $(secondes "$FIN")))
T_VAGUE=0
PERTE_FAITE=0
[ "$PERTE" != aucune ] || PERTE_FAITE=1
while ! tir_termine; do
  if [ "$VAGUE" -eq 1 ] && [ "$T_VAGUE" -eq 0 ] && [ "$(maintenant)" -ge "$DEBUT_PIC" ]; then
    lancer_vague
    T_VAGUE="$(maintenant)"
  fi
  if [ "$PERTE_FAITE" -eq 0 ] && [ "$(maintenant)" -ge $((DEBUT_PIC + 30)) ]; then
    prets="$(kc -n place-de-marche get deployment place-de-marche -o jsonpath='{.status.readyReplicas}' || true)"
    if [ "${prets:-0}" -ge "$SEUIL_PERTE" ] || [ "$(maintenant)" -ge $((DEBUT_PIC + $(secondes "$PIC") - 60)) ]; then
      PERTE_FAITE=1
      if [ "$PERTE" = pod ]; then perdre_pod; else perdre_noeud; fi
    fi
  fi
  [ "$(maintenant)" -lt $((FIN_PREVUE + 600)) ] || echec "tir toujours en cours 10 min après la fin prévue"
  sleep 3
done
T_FIN="$(maintenant)"
recuperer_tir
recuperer_vague
[ -z "$NOEUD_DRAINE" ] || { kc uncordon "$NOEUD_DRAINE" >/dev/null; evenement "nœud $NOEUD_DRAINE remis en service"; NOEUD_DRAINE=""; }
attendre_repos
{
  printf '\n## Bilan\n\n'
  bilan $((DEBUT_PIC % 86400)) $((T_VAGUE == 0 ? 0 : T_VAGUE % 86400)) $((T_FIN % 86400))
  printf '\nRésumé k6 de la consultation : `catalogue-resume.json` ; rapport HTML : `catalogue-rapport.html`.\n'
} >>"$EVENEMENTS"
for f in "$ARCHIVE"/*.html; do
  [ ! -f "$f" ] || ! grep -qE '([0-9]{1,3}\.){3}[0-9]{1,3}' "$f" ||
    journal "ATTENTION (MT7) : adresse IP dans $(basename "$f"), à relire avant commit"
done
if [ "$ADRESSE_POSEE" -eq 1 ]; then
  retirer_adresse_tir
  sonder_limitation || true
fi
cat "$EVENEMENTS" >&2
journal "mesures archivées dans docs/mesures/charge/$(basename "$ARCHIVE")"
[ "$CODE_TIR" = 0 ] && [ "$CODE_SONDE" = 0 ] || exit 1
