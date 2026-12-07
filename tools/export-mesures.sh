#!/usr/bin/env bash
# Export des métriques d'un tir (US-015 AC4, D09, D13) : requêtes de plage Prometheus sur la fenêtre, pas de 15 s,
# un CSV par indicateur dans docs/mesures/charge/<date>/ (horodatage_utc;serie;valeur), à lancer avant le down.
#   ./export-mesures.sh --contexte CONTEXTE --debut AAAA-MM-JJTHH:MM:SSZ [--fin AAAA-MM-JJTHH:MM:SSZ] [--dossier DOSSIER]

set -euo pipefail
# shellcheck source=lib.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

usage() {
  sed -n '4p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
  exit 2
}

CONTEXTE=""
DEBUT=""
FIN="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
DOSSIER=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --contexte) CONTEXTE="${2:-}"; shift 2 ;;
    --debut) DEBUT="${2:-}"; shift 2 ;;
    --fin) FIN="${2:-}"; shift 2 ;;
    --dossier) DOSSIER="${2:-}"; shift 2 ;;
    *) usage ;;
  esac
done
[ -n "$CONTEXTE" ] && [ -n "$DEBUT" ] || usage
contexte_autorise "$CONTEXTE"
HORODATAGE='^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$'
[[ "$DEBUT" =~ $HORODATAGE ]] && [[ "$FIN" =~ $HORODATAGE ]] || echec "--debut et --fin au format AAAA-MM-JJTHH:MM:SSZ (UTC)"
[ "$(date -u -d "$DEBUT" +%s)" -lt "$(date -u -d "$FIN" +%s)" ] || echec "--debut doit précéder --fin"
DOSSIER="${DOSSIER:-$DEPOT/docs/mesures/charge/${DEBUT:0:10}}"

PORT_PROMETHEUS=19091
ERR='http_response_status_code=~"5.."'
INDICATEURS=(
  "debit_requetes_s|sum by (service, http_route) (rate(http_server_request_duration_seconds_count[1m]))"
  "latence_p95_s|histogram_quantile(0.95, sum by (le, service, http_route) (rate(http_server_request_duration_seconds_bucket[1m])))"
  "latence_p95_marche_s|histogram_quantile(0.95, sum by (le) (rate(http_server_request_duration_seconds_bucket{service=\"place-de-marche\"}[1m])))"
  "taux_erreurs_5xx|sum by (service) (rate(http_server_request_duration_seconds_count{$ERR}[1m])) / sum by (service) (rate(http_server_request_duration_seconds_count[1m]))"
  "repliques_hpa|kube_horizontalpodautoscaler_status_current_replicas"
  "repliques_disponibles|kube_deployment_status_replicas_available{namespace=~\"place-de-marche|controle|interactions|transactions|front\"}"
  "noeuds_prets|sum(kube_node_status_condition{condition=\"Ready\",status=\"true\"})"
  "pods_en_attente|sum(kube_pod_status_phase{phase=\"Pending\"})"
  "files_messages_prets|sum by (queue) (rabbitmq_detailed_queue_messages_ready)"
  "files_ecartes|sum by (queue) (rabbitmq_detailed_queue_messages{queue=~\".+\\\\.ecartes\"})"
  "outbox_age_s|max(outbox_plus_ancien_non_publie_age_seconds)"
  "cpu_par_pod|sum by (namespace, pod) (rate(container_cpu_usage_seconds_total{container!=\"\",namespace=~\"place-de-marche|controle|interactions|transactions|front|identite|canal\"}[1m]))"
)

exiger_outils kubectl jq curl
kubectl --context "$CONTEXTE" -n observabilite port-forward svc/supervision-prometheus "$PORT_PROMETHEUS:9090" >/dev/null 2>&1 &
PID=$!
trap 'kill "$PID" 2>/dev/null || true' EXIT
for _ in $(seq 1 30); do
  [ "$(curl -s -o "$NUL" -w '%{http_code}' --max-time 3 "http://127.0.0.1:$PORT_PROMETHEUS/-/ready" || true)" = 200 ] && break
  sleep 1
done

mkdir -p "$DOSSIER"
for indicateur in "${INDICATEURS[@]}"; do
  nom="${indicateur%%|*}"
  curl -s --max-time 60 --get "http://127.0.0.1:$PORT_PROMETHEUS/api/v1/query_range" \
    --data-urlencode "query=${indicateur#*|}" --data-urlencode "start=$DEBUT" --data-urlencode "end=$FIN" \
    --data-urlencode "step=15s" | tr -d '\r' |
    jq -r '"horodatage_utc;serie;valeur",
      (.data.result[]? | (.metric | to_entries | map("\(.key)=\(.value)") | join(",")) as $serie |
        .values[] | "\(.[0] | todate);\($serie);\(.[1])")' >"$DOSSIER/$nom.csv"
  journal "$nom : $(($(wc -l <"$DOSSIER/$nom.csv") - 1)) point(s)"
done
journal "fenêtre $DEBUT → $FIN exportée dans $DOSSIER (${#INDICATEURS[@]} CSV) ; joindre le rapport de l'outil de charge et les captures des tableaux"
