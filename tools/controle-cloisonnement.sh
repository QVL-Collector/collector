#!/usr/bin/env bash
# Contrôle du cloisonnement du cluster (US-006 ; D03 MS3 à MS5 ; X12, X16, X18, X19), même script sur k3d et sur EKS :
#   AC1  refus par défaut en entrée et en sortie dans chaque namespace applicatif, politiques du chart, sortie sans IMDS ;
#   AC2  pods privilégié, hostNetwork et hostPath refusés (PSS restricted), pod conforme admis ;
#   AC3  Service LoadBalancer, NodePort hors liste ou au port changé refusés, NodePorts du chart admis ;
#   AC4  Deployment, mise à l'échelle, HPA et ScaledObject au-delà du plafond du namespace refusés, plafond admis ;
#   AC5  IMDS (EKS seulement) : jeton IMDSv2 refusé aux pods non autorisés, IMDSv1 refusé, rôle obtenu par le seul pod autorisé ;
#   AC6  flux réseau entre sondes portant les étiquettes des services : chaque refus suivi du flux autorisé correspondant ;
#   AC7  aucun compte de service applicatif ne lit les Secrets d'un autre namespace, aucun jeton monté.
#   ./controle-cloisonnement.sh --contexte CONTEXTE [--base HOTE]
# --base : adresse de la base (EKS : sortie adresse_rds de infra/ephemere) ; sans elle, sonde « postgres » dans base-locale.
# Admission par --dry-run=server : rien n'est créé. Sondes réseau étiquetées collector/sonde-cloisonnement, jamais prêtes
# (absentes des Services), supprimées en sortie. Code retour non nul si un contrôle est rouge.

set -euo pipefail
# shellcheck source=lib.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

usage() {
  sed -n '10,11p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
  exit 2
}

CONTEXTE=""
BASE=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --contexte) CONTEXTE="${2:-}"; shift 2 ;;
    --base) BASE="${2:-}"; shift 2 ;;
    *) usage ;;
  esac
done
[ -n "$CONTEXTE" ] || usage
contexte_autorise "$CONTEXTE"
exiger_outils kubectl jq

IMAGE_SONDE="curlimages/curl:8.17.0@sha256:935d9100e9ba842cdb060de42472c7ca90cfe9a7c96e4dacb55e79e560b3ff40"
ETIQUETTE_SONDE="collector/sonde-cloisonnement"
NS_APPLI=(front identite canal place-de-marche controle interactions transactions)
IMDS="http://169.254.169.254"
INTERNET="1.1.1.1"
NB_OK=0
NB_KO=0
NB_NA=0

kc() { kubectl --context "$CONTEXTE" --request-timeout=30s "$@"; }

resultat() {
  local ac="$1" statut="$2" detail="$3"
  case "$statut" in
    ok) NB_OK=$((NB_OK + 1)) ;;
    ko) NB_KO=$((NB_KO + 1)) ;;
    *) NB_NA=$((NB_NA + 1)) ;;
  esac
  printf '  [%-2s] %-4s %s\n' "$statut" "$ac" "$detail" | masquer
}

motif() {
  sed -nE 's/.*(violates PodSecurity "[^"]+"|ValidatingAdmissionPolicy .[a-z-]+.|exceeded quota: [a-z-]+).*/\1/p' | head -n 1 |
    tr -d "'"
}

admission() {
  local ac="$1" attendu="$2" detail="$3" sortie raison
  shift 3
  if sortie="$("$@" 2>&1)"; then
    if [ "$attendu" = admis ]; then resultat "$ac" ok "admis : $detail"; else resultat "$ac" ko "admis à tort : $detail"; fi
  elif raison="$(printf '%s' "$sortie" | motif)" && [ -n "$raison" ]; then
    case "$attendu:$raison" in
      admis:*) resultat "$ac" ko "refusé à tort : $detail ($raison)" ;;
      *:*"$attendu"*) resultat "$ac" ok "refusé : $detail ($raison)" ;;
      *) resultat "$ac" ko "refusé par un autre motif que $attendu : $detail ($raison)" ;;
    esac
  else
    resultat "$ac" ko "erreur inattendue : $detail : $(printf '%s' "$sortie" | tr '\n' ' ' | cut -c1-200)"
  fi
}

essai_serveur() { kc apply --dry-run=server -f - 2>&1; }

pod_json() {
  jq -n --arg ns "$1" --arg nom "$2" --argjson etiquettes "$3" --arg commande "$4" --arg image "$IMAGE_SONDE" \
    --arg sonde "$ETIQUETTE_SONDE" '{
    apiVersion: "v1", kind: "Pod",
    metadata: { name: $nom, namespace: $ns, labels: ($etiquettes + { ($sonde): "true" }) },
    spec: {
      automountServiceAccountToken: false, restartPolicy: "Never", terminationGracePeriodSeconds: 0,
      securityContext: { runAsNonRoot: true, runAsUser: 65532, runAsGroup: 65532, seccompProfile: { type: "RuntimeDefault" } },
      containers: [{
        name: "sonde", image: $image, command: ["sh", "-c", $commande],
        readinessProbe: { exec: { command: ["false"] }, periodSeconds: 3600 },
        resources: { requests: { cpu: "10m", memory: "16Mi" }, limits: { memory: "32Mi" } },
        securityContext: { allowPrivilegeEscalation: false, readOnlyRootFilesystem: true, capabilities: { drop: ["ALL"] } }
      }]
    }
  }'
}

controler_politiques() {
  local ns politiques nom manquantes=""
  for ns in "${NS_APPLI[@]}"; do
    politiques="$(kc -n "$ns" get networkpolicy -o json)"
    if printf '%s' "$politiques" | jq -e '[.items[] | select((.spec.podSelector | length) == 0
        and ((.spec.policyTypes // []) | index("Ingress") and index("Egress"))
        and ((.spec.ingress // []) | length) == 0 and ((.spec.egress // []) | length) == 0)] | length > 0' >/dev/null; then
      resultat AC1 ok "$ns : refus par défaut en entrée et en sortie, $(printf '%s' "$politiques" | jq '.items | length') politiques"
    else
      resultat AC1 ko "$ns : aucune politique de refus par défaut en entrée et en sortie"
    fi
    if printf '%s' "$politiques" | jq -e -f "$RACINE_TOOLS/sortie-sans-imds.jq" >/dev/null; then
      resultat AC5 ok "$ns : aucune règle de sortie ne laisse joindre l'IMDS hors exception de la Place de marché"
    else
      resultat AC5 ko "$ns : une règle de sortie laisse joindre l'IMDS"
    fi
  done
  for nom in place-de-marche/entree-reserver identite/entree-keycloak identite/sortie-base transactions/sortie-reserver \
    place-de-marche/sortie-base interactions/sortie-base transactions/sortie-base place-de-marche/sortie-keycloak \
    interactions/sortie-keycloak transactions/sortie-keycloak place-de-marche/sortie-canal controle/sortie-canal \
    interactions/sortie-canal canal/rabbitmq-amqp-services; do
    kc -n "${nom%%/*}" get networkpolicy "${nom#*/}" >/dev/null 2>&1 || manquantes+="$nom "
  done
  if [ -z "$manquantes" ]; then
    resultat AC1 ok "flux ouverts par les charts présents (base, Keycloak, canal, réserver)"
  else
    resultat AC1 ko "politiques des charts absentes : $manquantes"
  fi
}

controler_pss() {
  local ns base niveau
  for ns in "${NS_APPLI[@]}"; do
    niveau="$(kc get ns "$ns" -o jsonpath='{.metadata.labels.pod-security\.kubernetes\.io/enforce}')"
    if [ "$niveau" = restricted ]; then
      resultat AC2 ok "$ns : Pod Security « restricted » en mode enforce"
    else
      resultat AC2 ko "$ns : Pod Security « ${niveau:-absent} »"
    fi
    base="$(pod_json "$ns" essai-admission '{}' 'true')"
    admission AC2 admis "$ns : pod conforme" essai_serveur <<<"$base"
    admission AC2 PodSecurity "$ns : pod privilégié" essai_serveur \
      <<<"$(printf '%s' "$base" | jq '.spec.containers[0].securityContext |= (del(.allowPrivilegeEscalation) | .privileged = true)')"
    admission AC2 PodSecurity "$ns : pod hostNetwork" essai_serveur <<<"$(printf '%s' "$base" | jq '.spec.hostNetwork = true')"
    admission AC2 PodSecurity "$ns : pod hostPath" essai_serveur <<<"$(printf '%s' "$base" |
      jq '.spec.volumes = [{ name: "hote", hostPath: { path: "/" } }]
        | .spec.containers[0].volumeMounts = [{ name: "hote", mountPath: "/hote", readOnly: true }]')"
  done
}

service_json() {
  jq -n --arg ns "$1" --arg nom "$2" --arg type "$3" --arg port "$4" '{
    apiVersion: "v1", kind: "Service", metadata: { name: $nom, namespace: $ns },
    spec: { type: $type, selector: { "app.kubernetes.io/name": "essai" },
      ports: [{ port: 8080, targetPort: 8080 } + (if $port == "" then {} else { nodePort: ($port | tonumber) } end)] } }'
}

controler_exposition() {
  local ns cle port liste
  for ns in "${NS_APPLI[@]}" default; do
    admission AC3 collector-exposition "$ns : Service LoadBalancer" essai_serveur <<<"$(service_json "$ns" essai-exposition LoadBalancer "")"
  done
  admission AC3 collector-exposition "place-de-marche : NodePort sans port fixé" essai_serveur \
    <<<"$(service_json place-de-marche essai-exposition NodePort "")"
  admission AC3 collector-exposition "place-de-marche : NodePort 31999 hors liste" essai_serveur \
    <<<"$(service_json place-de-marche essai-exposition NodePort 31999)"
  liste="$(kc -n kube-system get configmap collector-nodeports-autorises -o json 2>/dev/null |
    jq -r '.data // {} | to_entries[] | "\(.key) \(.value)"')"
  if [ -z "$liste" ]; then
    resultat AC3 ko "liste kube-system/collector-nodeports-autorises absente"
    return
  fi
  while read -r cle port; do
    ns="${cle%%.*}"
    if ! kc -n "$ns" get service "${cle#*.}" >/dev/null 2>&1; then
      resultat AC3 na "$cle : Service absent (chart non installé)"
      continue
    fi
    admission AC3 admis "$cle : NodePort $port de la liste (mise à jour)" kc -n "$ns" patch service "${cle#*.}" \
      --dry-run=server --type merge -p '{"metadata":{"annotations":{"collector/essai-admission":"1"}}}'
    admission AC3 collector-exposition "$cle : NodePort déplacé sur 31999" kc -n "$ns" patch service "${cle#*.}" \
      --dry-run=server --type json -p '[{"op":"replace","path":"/spec/ports/0/nodePort","value":31999}]'
  done <<<"$liste"
}

controler_plafonds() {
  local ns plafond deploiement keda=0
  kc get crd scaledobjects.keda.sh >/dev/null 2>&1 && keda=1
  while read -r ns plafond; do
    [ -n "$ns" ] || continue
    admission AC4 collector-plafonds "$ns : Deployment à $((plafond + 1)) répliques (plafond $plafond)" essai_serveur \
      <<<"$(kc -n "$ns" create deployment essai-plafond --image="$IMAGE_SONDE" --replicas=$((plafond + 1)) \
        --dry-run=client -o json)"
    admission AC4 admis "$ns : Deployment à $plafond répliques" essai_serveur \
      <<<"$(kc -n "$ns" create deployment essai-plafond --image="$IMAGE_SONDE" --replicas="$plafond" \
        --dry-run=client -o json)"
    admission AC4 collector-plafonds "$ns : HPA à $((plafond + 1)) répliques au plus" essai_serveur <<<"$(jq -n --arg ns "$ns" \
      --argjson max $((plafond + 1)) '{ apiVersion: "autoscaling/v2", kind: "HorizontalPodAutoscaler",
        metadata: { name: "essai-plafond", namespace: $ns },
        spec: { scaleTargetRef: { apiVersion: "apps/v1", kind: "Deployment", name: "essai-plafond" },
          minReplicas: 1, maxReplicas: $max } }')"
    if [ "$keda" -eq 1 ]; then
      admission AC4 collector-plafonds "$ns : ScaledObject à $((plafond + 1)) répliques au plus" essai_serveur <<<"$(jq -n \
        --arg ns "$ns" --argjson max $((plafond + 1)) '{ apiVersion: "keda.sh/v1alpha1", kind: "ScaledObject",
          metadata: { name: "essai-plafond", namespace: $ns },
          spec: { scaleTargetRef: { name: "essai-plafond" }, maxReplicaCount: $max,
            triggers: [{ type: "cpu", metricType: "Utilization", metadata: { value: "70" } }] } }')"
    fi
    for deploiement in $(kc -n "$ns" get deployment,statefulset -o name); do
      admission AC4 collector-plafonds "$ns : ${deploiement#*/} mis à l'échelle à $((plafond + 1))" \
        kc -n "$ns" scale "$deploiement" --replicas=$((plafond + 1)) --dry-run=server
    done
    if kc -n "$ns" get resourcequota plafonds -o jsonpath='{.spec.hard.services\.loadbalancers}' 2>/dev/null |
      grep -qx 0; then
      resultat AC4 ok "$ns : quota « plafonds » posé (pods, CPU, mémoire, aucun LoadBalancer)"
    else
      resultat AC4 ko "$ns : quota « plafonds » absent"
    fi
  done <<<"$(kc get ns -o json | jq -r '.items[] | select(.metadata.labels["collector/plafond-repliques"])
    | "\(.metadata.name) \(.metadata.labels["collector/plafond-repliques"])"')"
  [ "$keda" -eq 1 ] || resultat AC4 na "ScaledObject : CRD KEDA absente (US-026), refus prouvé par la même politique une fois KEDA installé"
}

SONDES=()

poser_sonde() {
  local ns="$1" nom="$2" etiquettes="$3" ports="$4" commande="" port
  for port in $ports; do commande+="nc -lk -p $port -e true & "; done
  pod_json "$ns" "$nom" "$etiquettes" "${commande}sleep 3600" | kc apply -f - >/dev/null
  SONDES+=("$ns/$nom")
}

retirer_sondes() {
  kc delete pods --all-namespaces -l "$ETIQUETTE_SONDE=true" --wait=false >/dev/null 2>&1 || true
}

attendre_retrait_sondes() {
  local i restantes
  retirer_sondes
  for ((i = 0; i < 30; i++)); do
    restantes="$(kc get pods --all-namespaces -l "$ETIQUETTE_SONDE=true" -o name)"
    [ -n "$restantes" ] || return 0
    sleep 2
  done
  echec "sondes d'un contrôle précédent encore présentes après 60 s"
}

ip_sonde() { kc -n "${1%%/*}" get pod "${1#*/}" -o jsonpath='{.status.podIP}'; }

dans() {
  local sonde="$1"
  shift
  kc -n "${sonde%%/*}" exec "${sonde#*/}" -- "$@"
}

essai_flux() {
  local attendu="$1" source="$2" cible="$3" port="$4" detail="$5" essais=1 i ouvert=0
  [ "$attendu" = ouvert ] && essais=10
  for ((i = 0; i < essais; i++)); do
    if dans "$source" nc -z -w 3 "$cible" "$port" >/dev/null 2>&1; then
      ouvert=1
      break
    fi
    [ "$attendu" != ouvert ] || sleep 3
  done
  case "$attendu$ouvert" in
    ouvert1) resultat AC6 ok "autorisé : $detail (${source#*/} -> $port)" ;;
    ferme0) resultat AC6 ok "refusé : $detail (${source#*/} -> $port)" ;;
    ouvert0) resultat AC6 ko "bloqué à tort : $detail (${source#*/} -> $port)" ;;
    *) resultat AC6 ko "ouvert à tort : $detail (${source#*/} -> $port)" ;;
  esac
}

dns() {
  local attendu="$1" source="$2" detail="$3" obtenu=ferme
  dans "$source" timeout 8 nslookup kubernetes.default.svc.cluster.local >/dev/null 2>&1 && obtenu=ouvert
  if [ "$obtenu" = "$attendu" ]; then
    resultat AC1 ok "DNS $([ "$attendu" = ouvert ] && printf 'résolu' || printf 'refusé') : $detail"
  else
    resultat AC1 ko "DNS $obtenu, attendu $attendu : $detail"
  fi
}

controler_flux() {
  local pdm=place-de-marche/sonde-place-de-marche ctl=controle/sonde-controle itr=interactions/sonde-interactions
  local trx=transactions/sonde-transactions frt=front/sonde-front kcl=identite/sonde-keycloak mq=canal/sonde-rabbitmq
  local intrus=place-de-marche/sonde-intrus quelconque=default/sonde-intrus sonde ip_pdm ip_itr ip_kc ip_mq base
  poser_sonde place-de-marche sonde-place-de-marche '{"app.kubernetes.io/name":"place-de-marche"}' "8080 8081 9090"
  poser_sonde controle sonde-controle '{"app.kubernetes.io/name":"controle"}' "9090"
  poser_sonde interactions sonde-interactions '{"app.kubernetes.io/name":"interactions"}' "8080"
  poser_sonde transactions sonde-transactions '{"app.kubernetes.io/name":"transactions"}' "8080"
  poser_sonde front sonde-front '{"app.kubernetes.io/name":"front"}' "8080"
  poser_sonde identite sonde-keycloak '{"app.kubernetes.io/name":"keycloak"}' "8080 9000"
  poser_sonde canal sonde-rabbitmq '{"app":"rabbitmq"}' "5672 15672"
  poser_sonde place-de-marche sonde-intrus '{"app.kubernetes.io/name":"intrus"}' ""
  poser_sonde default sonde-intrus '{"app.kubernetes.io/name":"intrus"}' ""
  if [ -z "$BASE" ]; then
    kc get ns base-locale >/dev/null 2>&1 || echec "--base HOTE obligatoire sans namespace base-locale"
    poser_sonde base-locale sonde-postgres '{"app.kubernetes.io/name":"postgres"}' "5432"
  fi
  for sonde in "${SONDES[@]}"; do
    kc -n "${sonde%%/*}" wait --for=jsonpath='{.status.phase}'=Running "pod/${sonde#*/}" --timeout=180s >/dev/null ||
      echec "sonde $sonde non démarrée"
  done
  ip_pdm="$(ip_sonde "$pdm")"
  ip_itr="$(ip_sonde "$itr")"
  ip_kc="$(ip_sonde "$kcl")"
  ip_mq="$(ip_sonde "$mq")"
  base="${BASE:-$(ip_sonde base-locale/sonde-postgres)}"
  journal "sondes démarrées : ${#SONDES[@]} ; flux autorisés d'abord (jusqu'à 30 s pour l'application des politiques)"

  essai_flux ouvert "$pdm" "$base" 5432 "Place de marché vers la base"
  essai_flux ouvert "$itr" "$base" 5432 "Interactions vers la base"
  essai_flux ouvert "$trx" "$base" 5432 "Transactions vers la base"
  essai_flux ferme "$ctl" "$base" 5432 "Contrôle vers la base (X19)"
  essai_flux ferme "$frt" "$base" 5432 "front vers la base"
  essai_flux ferme "$intrus" "$base" 5432 "pod non déclaré de place-de-marche vers la base"
  essai_flux ferme "$quelconque" "$base" 5432 "pod quelconque (default) vers la base"

  essai_flux ouvert "$pdm" "$ip_mq" 5672 "Place de marché vers le broker"
  essai_flux ouvert "$ctl" "$ip_mq" 5672 "Contrôle vers le broker"
  essai_flux ouvert "$itr" "$ip_mq" 5672 "Interactions vers le broker"
  essai_flux ferme "$trx" "$ip_mq" 5672 "Transactions vers le broker"
  essai_flux ferme "$frt" "$ip_mq" 5672 "front vers le broker"
  essai_flux ferme "$intrus" "$ip_mq" 5672 "pod non déclaré de place-de-marche vers le broker"
  essai_flux ferme "$quelconque" "$ip_mq" 5672 "pod quelconque (default) vers le broker"
  essai_flux ferme "$pdm" "$ip_mq" 15672 "Place de marché vers la console du broker"

  essai_flux ouvert "$pdm" "$ip_kc" 8080 "Place de marché vers Keycloak"
  essai_flux ouvert "$itr" "$ip_kc" 8080 "Interactions vers Keycloak"
  essai_flux ouvert "$trx" "$ip_kc" 8080 "Transactions vers Keycloak"
  essai_flux ferme "$ctl" "$ip_kc" 8080 "Contrôle vers Keycloak et sa console"
  essai_flux ferme "$frt" "$ip_kc" 8080 "front vers Keycloak et sa console"
  essai_flux ferme "$quelconque" "$ip_kc" 8080 "pod quelconque (default) vers Keycloak et sa console (X19)"
  essai_flux ferme "$pdm" "$ip_kc" 9000 "Place de marché vers la gestion de Keycloak"

  essai_flux ouvert "$trx" "$ip_pdm" 8081 "Transactions vers « réserver » (X12)"
  essai_flux ferme "$itr" "$ip_pdm" 8081 "Interactions vers « réserver » (X12)"
  essai_flux ferme "$ctl" "$ip_pdm" 8081 "Contrôle vers « réserver » (X12)"
  essai_flux ferme "$frt" "$ip_pdm" 8081 "front vers « réserver »"
  essai_flux ferme "$intrus" "$ip_pdm" 8081 "pod non déclaré de place-de-marche vers « réserver »"
  essai_flux ferme "$quelconque" "$ip_pdm" 8081 "pod quelconque (default) vers « réserver »"

  essai_flux ferme "$ctl" "$ip_pdm" 9090 "Contrôle vers la gestion de la Place de marché"
  essai_flux ferme "$trx" "$ip_itr" 8080 "Transactions vers l'API d'Interactions"
  essai_flux ferme "$ctl" "$INTERNET" 443 "Contrôle vers Internet"
  essai_flux ferme "$pdm" "$INTERNET" 443 "Place de marché sans étiquette d'accès AWS vers Internet"
  dns ouvert "$ctl" "Contrôle"
  dns ferme "$frt" "front, sans sortie DNS"
}

sur_eks() { kc get nodes -o jsonpath='{.items[0].spec.providerID}' | grep -q '^aws://'; }

code_imds() {
  dans "$1" sh -c "curl -s -o /dev/null -w '%{http_code}' -m 3 $2 || true" 2>/dev/null | tr -d '\r'
}

controler_imds() {
  local sonde code
  if ! sur_eks; then
    resultat AC5 na "IMDS : cluster hors EKS, à prouver en session AWS (même commande)"
    return
  fi
  for sonde in controle/sonde-controle place-de-marche/sonde-place-de-marche default/sonde-intrus; do
    code="$(code_imds "$sonde" "-X PUT -H 'X-aws-ec2-metadata-token-ttl-seconds: 60' $IMDS/latest/api/token")"
    if [ "$code" = 000 ]; then
      resultat AC5 ok "jeton IMDSv2 refusé à ${sonde%%/*}/${sonde#*/} (X16)"
    else
      resultat AC5 ko "jeton IMDSv2 obtenu par ${sonde%%/*}/${sonde#*/} : $code"
    fi
  done
  if ! kc -n place-de-marche get networkpolicy sortie-aws >/dev/null 2>&1; then
    resultat AC5 ko "politique sortie-aws absente : la Place de marché n'obtient pas le rôle (placeDeMarche.accesAws)"
    return
  fi
  poser_sonde place-de-marche sonde-acces-aws '{"app.kubernetes.io/name":"place-de-marche","collector/acces-aws":"true"}' ""
  kc -n place-de-marche wait --for=jsonpath='{.status.phase}'=Running pod/sonde-acces-aws --timeout=180s >/dev/null ||
    echec "sonde place-de-marche/sonde-acces-aws non démarrée"
  sonde=place-de-marche/sonde-acces-aws
  code="$(code_imds "$sonde" "$IMDS/latest/meta-data/iam/security-credentials/")"
  if [ "$code" = 401 ]; then
    resultat AC5 ok "IMDSv1 refusé (401) depuis le pod autorisé : jeton exigé par le modèle de lancement"
  else
    resultat AC5 ko "IMDSv1 depuis le pod autorisé : $code au lieu de 401"
  fi
  code="$(dans "$sonde" sh -c "for i in 1 2 3 4 5; do
      t=\$(curl -sf -m 3 -X PUT -H 'X-aws-ec2-metadata-token-ttl-seconds: 60' $IMDS/latest/api/token) && break; sleep 3; done
    [ -n \"\$t\" ] || { printf jeton; exit 0; }
    r=\$(curl -sf -m 3 -H \"X-aws-ec2-metadata-token: \$t\" $IMDS/latest/meta-data/iam/security-credentials/) ||
      { printf role; exit 0; }
    curl -s -o /dev/null -w '%{http_code}' -m 3 -H \"X-aws-ec2-metadata-token: \$t\" \
      $IMDS/latest/meta-data/iam/security-credentials/\$r" 2>/dev/null | tr -d '\r')"
  if [ "$code" = 200 ]; then
    resultat AC5 ok "Place de marché (collector/acces-aws) : jeton IMDSv2 puis identifiants du rôle obtenus (200, non affichés)"
  else
    resultat AC5 ko "Place de marché (collector/acces-aws) : identifiants non obtenus ($code)"
  fi
  essai_flux ouvert "$sonde" "s3.$AWS_REGION.amazonaws.com" 443 "Place de marché (collector/acces-aws) vers S3"
  resultat AC5 na "Fluent Bit et Cluster Autoscaler : non déployés (US-014, US-017), accès à prouver à leur installation"
}

peut_lire_secrets() {
  local sa="$1" ns="$2"
  kc auth can-i --list -n "$ns" --as "system:serviceaccount:$sa" --as-group system:serviceaccounts \
    --as-group "system:serviceaccounts:${sa%%:*}" --as-group system:authenticated 2>/dev/null |
    awk 'NR > 1 && ($1 == "secrets" || $1 == "*" || $1 == "*.*") {
      verbes = $0; sub(/.*\[/, "", verbes); if (verbes ~ /get|list|watch|\*/) trouve = 1 } END { exit !trouve }'
}

controler_secrets() {
  local ns sa cible fuites pods
  if kc auth can-i get secrets -n kube-system --as system:serviceaccount:kube-system:generic-garbage-collector \
    --as-group system:serviceaccounts --as-group system:serviceaccounts:kube-system >/dev/null 2>&1; then
    resultat AC7 ok "témoin : l'usurpation de compte de service fonctionne (ramasse-miettes autorisé sur kube-system)"
  else
    resultat AC7 ko "témoin : usurpation inopérante, contrôle des Secrets non probant"
  fi
  for ns in "${NS_APPLI[@]}"; do
    for sa in $(kc -n "$ns" get serviceaccount -o jsonpath='{.items[*].metadata.name}'); do
      fuites=""
      for cible in "${NS_APPLI[@]}" collector kube-system; do
        peut_lire_secrets "$ns:$sa" "$cible" && fuites+="$cible "
      done
      if [ -z "$fuites" ]; then
        resultat AC7 ok "$ns/$sa : aucun Secret lisible dans les ${#NS_APPLI[@]} namespaces applicatifs, collector et kube-system"
      else
        resultat AC7 ko "$ns/$sa : Secrets lisibles dans $fuites"
      fi
    done
  done
  pods="$(kc get pods --all-namespaces -o json | jq -r --arg ns "${NS_APPLI[*]}" '($ns | split(" ")) as $appli
    | .items[] | select(.metadata.namespace as $n | $appli | index($n))
    | select(any(.spec.volumes[]?; .projected.sources[]?.serviceAccountToken))
    | "\(.metadata.namespace)/\(.metadata.name)"')"
  if [ -z "$pods" ]; then
    resultat AC7 ok "aucun pod des namespaces applicatifs ne monte de jeton de compte de service"
  else
    resultat AC7 ko "pods avec jeton monté : $(printf '%s' "$pods" | tr '\n' ' ')"
  fi
  admission AC7 collector-jeton-compte-service "place-de-marche : pod qui monte le jeton de son compte de service" essai_serveur \
    <<<"$(pod_json place-de-marche essai-admission '{}' 'true' | jq '.spec.automountServiceAccountToken = true')"
}

trap retirer_sondes EXIT
attendre_retrait_sondes
journal "contrôle du cloisonnement sur $CONTEXTE"
printf 'Contrôle du cloisonnement (US-006) : %s, %s\n' "$CONTEXTE" "$(date -u +%Y-%m-%dT%H:%MZ)"
controler_politiques
controler_pss
controler_exposition
controler_plafonds
controler_flux
controler_imds
controler_secrets
printf 'Bilan : %s ok, %s ko, %s non applicables\n' "$NB_OK" "$NB_KO" "$NB_NA"
[ "$NB_KO" -eq 0 ]
