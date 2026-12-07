#!/usr/bin/env bash
# Pile d'observabilité (D09 option C, US-014, US-015), appelée par up.sh avant up-flux.sh (CRD des relevés et des
# règles avant les services) : namespaces et politiques réseau, mot de passe Grafana tiré à chaque appel (MO4),
# tableaux de bord du dépôt (ConfigMap montée en fichiers dans Grafana), kube-prometheus-stack allégé, Fluent Bit
# (CloudWatch Logs sur AWS, sortie standard sur k3d), puis relevés et règles d'alerte (chart infra/observabilite).
#   ./up-observabilite.sh --contexte CONTEXTE --valeurs aws|k3d

set -euo pipefail
# shellcheck source=lib.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

usage() {
  sed -n '6p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
  exit 2
}

CONTEXTE=""
CIBLE=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --contexte) CONTEXTE="${2:-}"; shift 2 ;;
    --valeurs) CIBLE="${2:-}"; shift 2 ;;
    *) usage ;;
  esac
done
[ -n "$CONTEXTE" ] || usage
case "$CIBLE" in aws | k3d) ;; *) usage ;; esac
contexte_autorise "$CONTEXTE"

DOSSIER_OBS="$DEPOT/infra/observabilite"
DEPOT_PROMETHEUS="https://prometheus-community.github.io/helm-charts"
VERSION_SUPERVISION="94.5.0"
DEPOT_FLUENT="https://fluent.github.io/helm-charts"
VERSION_JOURNAUX="0.59.0"
NS_OBS="observabilite"
NS_JOURNAUX="journaux"

kc() { kubectl --context "$CONTEXTE" --request-timeout=30s "$@"; }
hm() { helm --kube-context "$CONTEXTE" "$@"; }
valeurs() { chemin_natif "$DOSSIER_OBS/tiers/$1"; }
b64() { printf '%s' "$1" | base64 | tr -d '\n\r'; }

exiger_groupes_journaux() {
  local groupe existants
  [ "$CIBLE" = aws ] || return 0
  existants="$(aws_json logs describe-log-groups --log-group-name-prefix /collector/ |
    jq -r '.logGroups[] | "\(.logGroupName)=\(.retentionInDays // "aucune")"')"
  for groupe in $GROUPES_JOURNAUX_PERSISTANTS; do
    grep -q "^$groupe=[0-9]" <<<"$existants" ||
      echec "groupe $groupe absent ou sans rétention : bash tools/bootstrap.sh avant tout Fluent Bit (sinon créé sans rétention, MO7)"
  done
  journal "groupes de journaux présents avec rétention : $(tr '\n' ' ' <<<"$existants")"
}

poser_namespaces() {
  kc apply -f "$DEPOT/infra/k8s/observabilite.yaml" >/dev/null
  journal "namespaces $NS_OBS (restricted) et $NS_JOURNAUX (exception hostPath), refus par défaut et flux autorisés posés"
}

poser_mot_de_passe_grafana() {
  kc apply -f - >/dev/null <<YAML
apiVersion: v1
kind: Secret
type: Opaque
metadata:
  name: grafana-admin
  namespace: $NS_OBS
  labels:
    collector/session: "true"
data:
  admin-user: $(b64 admin)
  admin-password: $(b64 "$(openssl rand -hex 24)")
YAML
  journal "mot de passe administrateur de Grafana tiré pour cette session (Secret grafana-admin, hors valeurs Helm)"
}

poser_tableaux() {
  kc -n "$NS_OBS" create configmap tableaux-collector --from-file="$(chemin_natif "$DOSSIER_OBS/tableaux")" \
    --dry-run=client -o yaml | kc label --local -f - app.kubernetes.io/part-of=collector -o yaml | kc apply -f - >/dev/null
  journal "$(find "$DOSSIER_OBS/tableaux" -name '*.json' | wc -l | tr -d ' ') tableaux de bord posés (ConfigMap tableaux-collector, montée en fichiers dans Grafana)"
}

installer_supervision() {
  hm upgrade --install supervision kube-prometheus-stack --repo "$DEPOT_PROMETHEUS" --version "$VERSION_SUPERVISION" \
    -n "$NS_OBS" -f "$(valeurs supervision.yaml)" --wait --timeout 10m >/dev/null ||
    echec "kube-prometheus-stack en échec (kubectl --context $CONTEXTE -n $NS_OBS get pods)"
  kc -n "$NS_OBS" rollout restart deployment/supervision-grafana >/dev/null
  kc -n "$NS_OBS" rollout status deployment/supervision-grafana --timeout=5m >/dev/null
  kc -n "$NS_OBS" wait --for=condition=Available prometheus/supervision --timeout=5m >/dev/null ||
    echec "Prometheus non disponible"
  journal "Prometheus, Grafana, kube-state-metrics et opérateur prêts (kube-prometheus-stack $VERSION_SUPERVISION)"
}

installer_journaux() {
  hm upgrade --install journaux fluent-bit --repo "$DEPOT_FLUENT" --version "$VERSION_JOURNAUX" \
    -n "$NS_JOURNAUX" -f "$(valeurs journaux.yaml)" -f "$(valeurs "journaux-$CIBLE.yaml")" \
    --wait --timeout 5m >/dev/null || echec "Fluent Bit en échec (kubectl --context $CONTEXTE -n $NS_JOURNAUX get pods)"
  journal "Fluent Bit prêt sur chaque nœud, sortie $([ "$CIBLE" = aws ] && printf 'CloudWatch Logs /collector/app et /collector/audit' || printf 'standard')"
}

installer_releves() {
  hm upgrade --install observabilite "$(chemin_natif "$DOSSIER_OBS")" -n "$NS_OBS" --wait --timeout 3m >/dev/null ||
    echec "relevés et règles en échec"
  journal "relevés (services, canal) et règles d'alerte posés"
}

exiger_outils kubectl helm jq openssl base64
T0="$(maintenant)"
exiger_groupes_journaux
poser_namespaces
poser_mot_de_passe_grafana
poser_tableaux
installer_supervision
installer_journaux
installer_releves
journal "observabilité prête en $((($(maintenant) - T0 + 59) / 60)) min ; Grafana : kubectl --context $CONTEXTE -n $NS_OBS port-forward svc/supervision-grafana 3000:80, utilisateur admin, mot de passe dans le Secret grafana-admin"
