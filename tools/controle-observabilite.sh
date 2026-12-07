#!/usr/bin/env bash
# Contrôle de l'observabilité (US-014, US-015, D09), rejouable sur k3d et sur EKS, après up-observabilite.sh et
# up-flux.sh : points d'entrée ClusterIP, Grafana durci (admin/prom-operator refusé, anonyme et inscription coupés),
# tableaux chargés, cibles relevées et séries présentes, règles chargées, comptes en lecture seule, Grafana sans droit
# Kubernetes ni jeton, IMDS ; sonde de journaux (valeurs piégées masquées, audit rangé par les métadonnées Kubernetes) ;
# en option, alerte .ecartes visible dans Grafana en moins de 2 min, et parcours d'un identifiant de corrélation.
#   ./controle-observabilite.sh --contexte CONTEXTE --valeurs aws|k3d [--ecartes] [--correlation UUID]
# --ecartes : publie un message non conforme marqué (identité admin-canal) dans controle.demandes, attend que
#             CanalMessageEcarte dépasse dans Grafana le nombre de messages relevé avant, sans purger la file.
# --correlation : journaux de l'identifiant, tous services confondus (Logs Insights sur AWS, Fluent Bit sur k3d).

set -euo pipefail
# shellcheck source=lib.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

usage() {
  sed -n '7,10p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
  exit 2
}

CONTEXTE=""
CIBLE=""
ECARTES=0
CORRELATION=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --contexte) CONTEXTE="${2:-}"; shift 2 ;;
    --valeurs) CIBLE="${2:-}"; shift 2 ;;
    --ecartes) ECARTES=1; shift ;;
    --correlation) CORRELATION="${2:-}"; shift 2 ;;
    *) usage ;;
  esac
done
[ -n "$CONTEXTE" ] || usage
case "$CIBLE" in aws | k3d) ;; *) usage ;; esac
contexte_autorise "$CONTEXTE"
[ -z "$CORRELATION" ] || [[ "$CORRELATION" =~ ^[0-9a-f-]{36}$ ]] || echec "--correlation : UUID attendu"

NS_OBS="observabilite"
NS_JOURNAUX="journaux"
PORT_GRAFANA=13000
PORT_PROMETHEUS=19090
PORT_CANAL=15674
PORT_MARCHE=18083
TABLEAUX=(collector-experience collector-echelle collector-canal)
ALERTES=(CanalMessageEcarte CanalMiseALEcartParConsommateur OutboxNonPubliee OutboxReleveAbsent FileControleEnRetard
  BrokerEnAlarme TauxErreurs5xx LatenceP95Elevee CibleDeReleveInjoignable HpaAuMaximum ConteneurRedemarre ConteneurOOMKill)
SERIES=(http_server_request_duration_seconds_count http_server_request_duration_seconds_bucket outbox_non_publies
  outbox_plus_ancien_non_publie_age_seconds rabbitmq_detailed_queue_messages_ready kube_horizontalpodautoscaler_status_current_replicas
  kube_node_info container_cpu_usage_seconds_total)
SERVICES=(place-de-marche controle interactions transactions)
POSTGRES_IMAGE="postgres:18.3@sha256:7e32e9833a6fb1c92c32552794cb6ed569d51b445a54907d35fc112ef39684db"
FICHIER_CANAL="$DEPOT/infra/canal/.genere/mots-de-passe.env"
KO=0
PIDS=()
MDP_GRAFANA=""
MDP_CANAL=""
FILE_ECARTES="controle.demandes.ecartes"

kc() { kubectl --context "$CONTEXTE" --request-timeout=30s "$@"; }

resultat() {
  printf '%-4s %-28s %s\n' "$1" "$2" "$3"
  [ "$1" = ok ] || KO=$((KO + 1))
}

nettoyer() {
  local pid
  for pid in "${PIDS[@]}"; do kill "$pid" 2>/dev/null || true; done
  kc -n controle delete pod sonde-journaux --ignore-not-found --wait=false >/dev/null 2>&1 || true
}
trap nettoyer EXIT

relayer() {
  local ns="$1" cible="$2" port="$3" sante="$4" limite
  kc -n "$ns" port-forward "$cible" "$port" >/dev/null 2>&1 &
  PIDS+=($!)
  limite=$(($(maintenant) + 30))
  while [ "$(maintenant)" -lt "$limite" ]; do
    [ "$(curl -s -o "$NUL" -w '%{http_code}' --max-time 3 "http://127.0.0.1:${port%%:*}$sante" || true)" = 000 ] || return 0
    sleep 1
  done
  echec "port-forward $ns/$cible injoignable"
}

grafana() { printf 'user = "admin:%s"\n' "$MDP_GRAFANA" | curl -s -K - --max-time 10 "http://127.0.0.1:$PORT_GRAFANA$1"; }

prometheus() { curl -s --max-time 10 --get "http://127.0.0.1:$PORT_PROMETHEUS/api/v1/$1" "${@:2}" | tr -d '\r'; }

controler_points_entree() {
  local exposes
  exposes="$(kc get svc,ingress -n "$NS_OBS" -o json | jq -r '[.items[] | select(.kind == "Ingress" or .spec.type != "ClusterIP") | .metadata.name] | join(" ")')"
  exposes+="$(kc get svc,ingress -n "$NS_JOURNAUX" -o json | jq -r '[.items[] | select(.kind == "Ingress" or .spec.type != "ClusterIP") | .metadata.name] | join(" ")')"
  if [ -z "$exposes" ]; then
    resultat ok US-015-AC5-clusterip "Prometheus, Grafana, kube-state-metrics, Fluent Bit : Services ClusterIP, aucun Ingress"
  else
    resultat ko US-015-AC5-clusterip "exposés hors ClusterIP : $exposes"
  fi
}

controler_grafana() {
  local code reglages uid absents=""
  MDP_GRAFANA="$(kc -n "$NS_OBS" get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d)"
  [ "${#MDP_GRAFANA}" -ge 32 ] || resultat ko US-015-AC5-mot-de-passe "mot de passe Grafana absent ou trop court"
  relayer "$NS_OBS" svc/supervision-grafana "$PORT_GRAFANA:80" /api/health
  code="$(printf 'user = "admin:prom-operator"\n' | curl -s -o "$NUL" -w '%{http_code}' -K - --max-time 10 "http://127.0.0.1:$PORT_GRAFANA/api/user")"
  if [ "$code" = 401 ]; then resultat ok US-015-AC5-prom-operator "admin/prom-operator refusé (401)"; else resultat ko US-015-AC5-prom-operator "admin/prom-operator : $code"; fi
  code="$(curl -s -o "$NUL" -w '%{http_code}' --max-time 10 "http://127.0.0.1:$PORT_GRAFANA/api/search")"
  if [ "$code" = 401 ]; then resultat ok US-015-AC5-anonyme "accès anonyme refusé (401)"; else resultat ko US-015-AC5-anonyme "accès anonyme : $code"; fi
  code="$(curl -s -o "$NUL" -w '%{http_code}' --max-time 10 -H 'Content-Type: application/json' \
    -d '{"email":"intrus@exemple.invalid"}' "http://127.0.0.1:$PORT_GRAFANA/api/user/signup")"
  reglages="$(grafana /api/admin/settings | jq -r '"\(.["auth.anonymous"].enabled) \(.users.allow_sign_up) \(.plugins.plugin_admin_enabled)"')"
  if [ "$code" != 200 ] && [ "$reglages" = "false false false" ]; then
    resultat ok US-015-AC5-inscription "inscription refusée ($code) ; anonyme, inscription et greffons désactivés"
  else
    resultat ko US-015-AC5-inscription "inscription $code, réglages anonyme/inscription/greffons : $reglages"
  fi
  for uid in "${TABLEAUX[@]}"; do
    [ "$(grafana "/api/dashboards/uid/$uid" | jq -r '.dashboard.uid // empty')" = "$uid" ] || absents+="$uid "
  done
  if [ -z "$absents" ]; then resultat ok US-015-AC2-tableaux "${#TABLEAUX[@]} tableaux versionnés chargés"; else resultat ko US-015-AC2-tableaux "absents : $absents"; fi
  code="$(grafana '/api/datasources/proxy/uid/prometheus/api/v1/query?query=up' | jq -r '.status // empty')"
  if [ "$code" = success ]; then resultat ok US-015-AC2-source "Grafana interroge Prometheus"; else resultat ko US-015-AC2-source "source Prometheus injoignable depuis Grafana"; fi
}

generer_trafic() {
  relayer place-de-marche svc/place-de-marche "$PORT_MARCHE:8080" /marche/v1/categories
  for _ in 1 2 3 4 5; do curl -s -o "$NUL" --max-time 5 "http://127.0.0.1:$PORT_MARCHE/marche/v1/categories" || true; done
  curl -s -o "$NUL" --max-time 5 "http://127.0.0.1:$PORT_MARCHE/marche/v1/articles/00000000-0000-4000-8000-000000000000" || true
}

controler_prometheus() {
  local cibles svc ns_ko="" serie vides="" regles manquantes="" a
  relayer "$NS_OBS" svc/supervision-prometheus "$PORT_PROMETHEUS:9090" /-/ready
  cibles="$(prometheus targets --data-urlencode state=active)"
  for svc in "${SERVICES[@]}"; do
    printf '%s' "$cibles" | jq -e --arg ns "$svc" '[.data.activeTargets[] | select(.labels.namespace == $ns and (.scrapePool | test("services-collector")) and .health == "up")] | length > 0' >/dev/null ||
      ns_ko+="$svc "
  done
  printf '%s' "$cibles" | jq -e '[.data.activeTargets[] | select(.labels.namespace == "canal" and .health == "up")] | length >= 2' >/dev/null || ns_ko+="canal "
  if [ -z "$ns_ko" ]; then
    resultat ok US-015-AC1-cibles "port 9091 des 4 services et 15692 du broker (/metrics, /metrics/detailed) relevés"
  else
    resultat ko US-015-AC1-cibles "cibles absentes ou en échec : $ns_ko"
  fi
  sleep 20
  for serie in "${SERIES[@]}"; do
    [ "$(prometheus query --data-urlencode "query=count($serie)" | jq -r '.data.result | length')" -gt 0 ] || vides+="$serie "
  done
  if [ -z "$vides" ]; then resultat ok US-015-AC1-series "${#SERIES[@]} familles présentes (débit, latence, outbox, files, HPA, nœuds, CPU)"; else resultat ko US-015-AC1-series "séries vides : $vides"; fi
  regles="$(prometheus rules | jq -r '.data.groups[].rules[].name')"
  for a in "${ALERTES[@]}"; do grep -qx "$a" <<<"$regles" || manquantes+="$a "; done
  if [ -z "$manquantes" ]; then resultat ok US-015-AC3-regles "${#ALERTES[@]} règles d'alerte versionnées chargées"; else resultat ko US-015-AC3-regles "règles absentes : $manquantes"; fi
}

controler_droits() {
  local compte portee refus="" args liaisons jetons
  for compte in observabilite:supervision-grafana observabilite:supervision-prometheus \
    observabilite:supervision-kube-state-metrics journaux:fluent-bit; do
    for portee in -A "-n $NS_OBS" "-n $NS_JOURNAUX"; do
      # shellcheck disable=SC2086
      [ "$(kc auth can-i list secrets $portee --as="system:serviceaccount:$compte" 2>/dev/null | tr -d '\r')" = no ] ||
        refus+="$compte($portee) "
    done
  done
  if [ -z "$refus" ]; then
    resultat ok MO9-lecture-seule "Grafana, Prometheus, kube-state-metrics, Fluent Bit : aucune lecture des Secrets (cluster, $NS_OBS, $NS_JOURNAUX)"
  else
    resultat ko MO9-lecture-seule "lecture des Secrets permise : $refus"
  fi
  liaisons="$(kc get rolebindings,clusterrolebindings -A -o json | jq -r --arg ns "$NS_OBS" '[.items[] | . as $l |
    select(any(.subjects[]?; .kind == "ServiceAccount" and .name == "supervision-grafana" and (.namespace // $l.metadata.namespace) == $ns)) |
    "\(.kind)/\(.metadata.name)"] | join(" ")')"
  jetons="$(kc -n "$NS_OBS" get pods -l app.kubernetes.io/name=grafana -o json |
    jq -r '[.items[] | select(.spec.automountServiceAccountToken != false or any(.spec.volumes[]?; .projected.sources[]?.serviceAccountToken) or
      ([.spec.containers[].name, .spec.initContainers[]?.name] != ["grafana"])) | .metadata.name] | join(" ")')"
  if [ -z "$liaisons" ] && [ -z "$jetons" ]; then
    resultat ok MO9-grafana-sans-droits "Grafana : aucun Role ni ClusterRole lié, aucun jeton de compte de service monté, aucun sidecar"
  else
    resultat ko MO9-grafana-sans-droits "liaisons : ${liaisons:-aucune} ; pods avec jeton ou sidecar : ${jetons:-aucun}"
  fi
  args="$(kc -n "$NS_OBS" get deployment supervision-operator -o jsonpath='{.spec.template.spec.containers[0].args}')"
  if grep -q -- "--namespaces=$NS_OBS\"" <<<"$args"; then
    resultat ok MO10-operateur "opérateur limité au namespace $NS_OBS ; ClusterRole du chart avec Secrets : écart inscrit dans D09 (MO10)"
  else
    resultat ko MO10-operateur "opérateur non limité au namespace $NS_OBS"
  fi
}

controler_imds() {
  local ns ko=""
  for ns in "$NS_OBS" "$NS_JOURNAUX"; do
    kc get networkpolicy -n "$ns" -o json | jq -e -f "$RACINE_TOOLS/sortie-sans-imds.jq" >/dev/null || ko+="$ns "
  done
  if [ -z "$ko" ]; then resultat ok MO1-imds "IMDS fermée à Prometheus et Grafana ; Fluent Bit seul admis (étiquette accesAws, AWS)"; else resultat ko MO1-imds "IMDS joignable : $ko"; fi
}

lignes_sonde() {
  printf '{"time":"%s","level":"INFO","msg":"sonde audit","service":"transactions","event":"sonde.audit","audit":true,"marqueur":"%s"}\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$MARQUEUR"
  printf '{"time":"%s","level":"WARN","msg":"sonde app Authorization: Bearer %s https://b.s3.amazonaws.com/p?X-Amz-Credential=%s&X-Amz-Signature=%s postgres://role:%s@base:5432/db contact %s@exemple.fr","service":"controle","event":"sonde.masquage","marqueur":"%s"}\n' \
    "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "${PIEGES[0]}" "${PIEGES[1]}" "${PIEGES[2]}" "${PIEGES[3]}" "${PIEGES[4]}" "$MARQUEUR"
  printf 'sonde texte %s password=%s\n' "$MARQUEUR" "${PIEGES[5]}"
  printf '{"time":"%s","level":"ERROR","msg":"sonde champ sensible","service":"controle","client_secret":"%s","marqueur":"%s"}\n' \
    "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "${PIEGES[6]}" "$MARQUEUR"
  printf 'panic sonde %s corps {"password":"%s"} config {Login:sonde Password:%s}\n' "$MARQUEUR" "${PIEGES[7]}" "${PIEGES[8]}"
}

lancer_sonde() {
  local p
  MARQUEUR="sonde-$(openssl rand -hex 6)"
  PIEGES=()
  for p in 1 2 3 4 5 6 7 8 9; do PIEGES+=("piege$(openssl rand -hex 10)"); done
  kc -n controle create configmap sonde-journaux --from-literal=lignes="$(lignes_sonde)" --dry-run=client -o yaml | kc apply -f - >/dev/null
  kc apply -f - >/dev/null <<YAML
apiVersion: v1
kind: Pod
metadata:
  name: sonde-journaux
  namespace: controle
  labels: { app.kubernetes.io/name: sonde-journaux }
spec:
  restartPolicy: Never
  automountServiceAccountToken: false
  securityContext:
    runAsNonRoot: true
    runAsUser: 999
    runAsGroup: 999
    seccompProfile: { type: RuntimeDefault }
  containers:
    - name: sonde
      image: $POSTGRES_IMAGE
      command: ["sh", "-c", "cat /sonde/lignes; sleep 5"]
      resources:
        requests: { cpu: 10m, memory: 16Mi }
        limits: { memory: 32Mi }
      securityContext:
        allowPrivilegeEscalation: false
        readOnlyRootFilesystem: true
        capabilities: { drop: ["ALL"] }
      volumeMounts:
        - { name: lignes, mountPath: /sonde, readOnly: true }
  volumes:
    - name: lignes
      configMap: { name: sonde-journaux }
YAML
  kc -n controle wait --for=jsonpath='{.status.phase}'=Succeeded pod/sonde-journaux --timeout=3m >/dev/null ||
    echec "sonde de journaux non terminée"
  kc -n controle delete pod sonde-journaux --wait=false >/dev/null
  kc -n controle delete configmap sonde-journaux >/dev/null
}

journaux_k3d() { kc -n "$NS_JOURNAUX" logs -l app.kubernetes.io/name=fluent-bit --since=10m --tail=-1 --max-log-requests=10 | tr -d '\r'; }

journaux_aws() {
  aws_json logs filter-log-events --log-group-name "$1" --start-time "$(((T_SONDE - 60) * 1000))" --filter-pattern "\"$2\"" |
    jq -c '.events[] | {flux: .logStreamName, message: (.message | fromjson? // .)}'
}

recolter_sonde() {
  local limite brut
  limite=$(($(maintenant) + 180))
  while [ "$(maintenant)" -lt "$limite" ]; do
    if [ "$CIBLE" = k3d ]; then
      brut="$(journaux_k3d | grep -F "$MARQUEUR" || true)"
      AUDIT="$(printf '%s\n' "$brut" | jq -c 'select(.groupe == "/collector/audit") | {flux: "\(.kubernetes.namespace_name).\(.kubernetes.pod_name)", message: .}' 2>/dev/null || true)"
      APP="$(printf '%s\n' "$brut" | jq -c 'select(.groupe == "/collector/app") | {flux: "\(.kubernetes.namespace_name).\(.kubernetes.pod_name)", message: .}' 2>/dev/null || true)"
      TOUT="$(journaux_k3d)"
    else
      AUDIT="$(journaux_aws /collector/audit "$MARQUEUR")"
      APP="$(journaux_aws /collector/app "$MARQUEUR")"
      TOUT="$AUDIT$APP"
    fi
    [ "$(grep -c . <<<"$APP")" -ge 2 ] && [ -n "$AUDIT" ] && return 0
    sleep 10
  done
}

controler_journaux() {
  local p fuites="" flux
  T_SONDE="$(maintenant)"
  lancer_sonde
  recolter_sonde
  if [ -n "$AUDIT" ] && [ "$(grep -c . <<<"$APP")" -ge 2 ]; then
    resultat ok US-014-AC2-aiguillage "audit=true dans /collector/audit, le reste dans /collector/app ($CIBLE)"
  else
    resultat ko US-014-AC2-aiguillage "sonde $MARQUEUR : audit $(grep -c . <<<"$AUDIT"), app $(grep -c . <<<"$APP") (attendus 1 et 2)"
  fi
  flux="$(printf '%s\n' "$AUDIT" | jq -r 'select(.message.journal.service == "transactions") | .flux' | head -n 1)"
  if [[ "$flux" == controle.sonde-journaux* ]] && [ "$(printf '%s\n' "$AUDIT" | jq -r '.message.origine' | head -n 1)" = controle/sonde-journaux ]; then
    resultat ok US-014-AC6-origine "audit déclaré service=transactions, rangé sous $flux (métadonnées Kubernetes)"
  else
    resultat ko US-014-AC6-origine "origine de l'audit : flux « $flux »"
  fi
  if [ -z "$TOUT" ]; then
    resultat ko US-014-AC5-pieges "aucun journal relu pour chercher les valeurs piégées"
  else
    for p in "${PIEGES[@]}"; do grep -qF "$p" <<<"$TOUT" && fuites+="$p "; done
    if [ "$CIBLE" = aws ]; then
      for p in "${PIEGES[@]}"; do
        for groupe in $GROUPES_JOURNAUX_PERSISTANTS; do
          [ -z "$(journaux_aws "$groupe" "$p")" ] || fuites+="$p@$groupe "
        done
      done
    fi
    if [ -z "$fuites" ] && grep -qF "[masqué]" <<<"$APP"; then
      resultat ok US-014-AC5-pieges "${#PIEGES[@]} valeurs piégées (Bearer, X-Amz-Credential, X-Amz-Signature, mot de passe d'URL, email, password=, champ client_secret, \"password\":\"…\" et Password:… dans un texte) absentes, masquées par Fluent Bit"
    else
      resultat ko US-014-AC5-pieges "valeurs retrouvées : ${fuites:-aucune, mais aucun masquage observé}"
    fi
  fi
}

controler_retention() {
  local constat
  [ "$CIBLE" = aws ] || return 0
  constat="$(aws_json logs describe-log-groups --log-group-name-prefix /collector/ |
    jq -r '[.logGroups[] | select(.logGroupName == "/collector/app" or .logGroupName == "/collector/audit") | "\(.logGroupName)=\(.retentionInDays)"] | sort | join(" ")')"
  if [ "$constat" = "/collector/app=$RETENTION_JOURNAL_APP /collector/audit=$RETENTION_JOURNAL_AUDIT" ]; then
    resultat ok US-014-AC2-retention "$constat jours (MO7)"
  else
    resultat ko US-014-AC2-retention "rétentions : $constat"
  fi
}

canal() { printf 'user = "admin-canal:%s"\n' "$MDP_CANAL" | curl -s -K - --max-time 10 "$@"; }

messages_ecartes() {
  canal "http://127.0.0.1:$PORT_CANAL/api/queues/collector/$FILE_ECARTES" | jq -r '.messages // empty'
}

retirer_message_sonde() {
  local tete
  [ "$(messages_ecartes)" = 1 ] || return 1
  tete="$(canal -H 'Content-Type: application/json' -d '{"count":1,"ackmode":"ack_requeue_true","encoding":"auto"}' \
    "http://127.0.0.1:$PORT_CANAL/api/queues/collector/$FILE_ECARTES/get" | jq -r '.[0].payload // empty')"
  grep -qF "$1" <<<"$tete" || return 1
  canal -o "$NUL" -H 'Content-Type: application/json' -d '{"count":1,"ackmode":"ack_requeue_false","encoding":"auto"}' \
    "http://127.0.0.1:$PORT_CANAL/api/queues/collector/$FILE_ECARTES/get"
}

declencher_ecartes() {
  local avant marqueur debut limite valeur=0 duree
  [ "$ECARTES" -eq 1 ] || return 0
  [ -f "$FICHIER_CANAL" ] || echec "identifiants du canal absents ($FICHIER_CANAL)"
  MDP_CANAL="$(sed -n 's/^MDP_ADMIN_CANAL=//p' "$FICHIER_CANAL" | tr -d '\r')"
  relayer canal svc/rabbitmq "$PORT_CANAL:15672" /
  avant="$(messages_ecartes)"
  if ! [[ "$avant" =~ ^[0-9]+$ ]]; then
    resultat ko US-015-AC3-ecartes "file $FILE_ECARTES illisible"
    MDP_CANAL=""
    return 0
  fi
  marqueur="sonde-$(openssl rand -hex 6)"
  debut="$(maintenant)"
  canal -o "$NUL" -H 'Content-Type: application/json' \
    -d "$(jq -cn --arg m "$marqueur" '{properties: {content_type: "application/json"}, routing_key: "v1", payload: ({sonde: $m} | tojson), payload_encoding: "string"}')" \
    "http://127.0.0.1:$PORT_CANAL/api/exchanges/collector/controle.demandes/publish"
  limite=$((debut + 180))
  while [ "$(maintenant)" -lt "$limite" ]; do
    valeur="$(grafana '/api/datasources/proxy/uid/prometheus/api/v1/alerts' | jq -r --arg f "$FILE_ECARTES" \
      '[.data.alerts[] | select(.labels.alertname == "CanalMessageEcarte" and .labels.queue == $f and .state == "firing") | .value | tonumber | floor] | max // 0')"
    [ "${valeur:-0}" -gt "$avant" ] && break
    sleep 5
  done
  duree=$(($(maintenant) - debut))
  if [ "${valeur:-0}" -gt "$avant" ] && [ "$duree" -le 120 ]; then
    resultat ok US-015-AC3-ecartes "message écarté : CanalMessageEcarte active dans Grafana, $avant → $valeur message(s) en $duree s (< 120 s)"
  else
    resultat ko US-015-AC3-ecartes "CanalMessageEcarte pas au-dessus de $avant message(s) dans Grafana après $duree s"
  fi
  if [ "$avant" -eq 0 ] && retirer_message_sonde "$marqueur"; then
    journal "message de sonde $marqueur retiré de $FILE_ECARTES, file laissée vide"
  else
    journal "$FILE_ECARTES non purgée : $avant message(s) présent(s) avant la sonde, message $marqueur laissé en file"
  fi
  MDP_CANAL=""
}

parcours() {
  local requete id
  [ -n "$CORRELATION" ] || return 0
  printf '\nParcours de %s :\n' "$CORRELATION"
  if [ "$CIBLE" = k3d ]; then
    journaux_k3d | grep -F "$CORRELATION" |
      jq -r '[.journal.time // "", .origine, .groupe, .journal.event // "", .journal.msg // .log // ""] | @tsv' | sort
    return 0
  fi
  requete="fields @timestamp, origine, journal.event, journal.msg | filter journal.correlation_id = '$CORRELATION' | sort @timestamp asc | limit 200"
  id="$(aws_json logs start-query --log-group-names /collector/app /collector/audit \
    --start-time "$(($(maintenant) - 7 * 86400))" --end-time "$(maintenant)" --query-string "$requete" | jq -r '.queryId')"
  for _ in $(seq 1 30); do
    [ "$(aws_json logs get-query-results --query-id "$id" | jq -r '.status')" = Complete ] && break
    sleep 2
  done
  aws_json logs get-query-results --query-id "$id" | jq -r '.results[] | map(.value) | @tsv'
}

exiger_outils kubectl jq curl openssl base64
[ "$CIBLE" = k3d ] || exiger_outils aws
journal "contrôle de l'observabilité sur $CONTEXTE ($CIBLE)"
controler_points_entree
controler_grafana
generer_trafic
controler_prometheus
controler_droits
controler_imds
controler_retention
controler_journaux
declencher_ecartes
parcours
MDP_GRAFANA=""
[ "$KO" -eq 0 ] || echec "$KO contrôle(s) rouge(s)"
journal "observabilité : tous les contrôles sont verts"
