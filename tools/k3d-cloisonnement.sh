#!/usr/bin/env bash
# Banc local d'US-006, sans AWS ni images de l'application : cluster k3d dédié (kube-router applique les politiques
# réseau), socle, namespaces et admission de infra/k8s, charts du canal et de l'application avec des empreintes
# factices (pods non démarrés ; politiques, Services, quotas et HPA réels), CRD ScaledObject minimale, puis
# controle-cloisonnement.sh. Cluster créé par le banc supprimé en sortie, sauf --garder ; cluster existant refusé, intact.
#   ./k3d-cloisonnement.sh [--nom NOM] [--garder]

set -euo pipefail
# shellcheck source=lib.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"

usage() {
  sed -n '6p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
  exit 2
}

NOM_CLUSTER="collector-us006"
GARDER=0
while [ "$#" -gt 0 ]; do
  case "$1" in
    --nom) NOM_CLUSTER="${2:-}"; shift 2 ;;
    --garder) GARDER=1; shift ;;
    *) usage ;;
  esac
done
[ -n "$NOM_CLUSTER" ] || usage
CONTEXTE="k3d-$NOM_CLUSTER"
EMPREINTES="$DOSSIER_SESSION/empreintes-factices.yaml"

kc() { kubectl --context "$CONTEXTE" --request-timeout=30s "$@"; }
hm() { helm --kube-context "$CONTEXTE" "$@"; }

supprimer_cluster() {
  [ "$GARDER" -eq 0 ] || return 0
  k3d cluster delete "$NOM_CLUSTER" >/dev/null 2>&1 || true
}

creer_cluster() {
  local serveur
  if k3d cluster list "$NOM_CLUSTER" >/dev/null 2>&1; then
    echec "cluster $NOM_CLUSTER déjà présent, laissé intact : le supprimer (k3d cluster delete $NOM_CLUSTER) ou choisir --nom"
  fi
  k3d cluster create "$NOM_CLUSTER" --agents 1 --no-lb --k3s-arg "--disable=traefik@server:0" \
    --k3s-arg "--disable=servicelb@server:0" --kubeconfig-switch-context=false --wait --timeout 300s >/dev/null
  trap supprimer_cluster EXIT
  serveur="$(kubectl config view -o jsonpath="{.clusters[?(@.name==\"$CONTEXTE\")].cluster.server}")"
  kubectl config set-cluster "$CONTEXTE" --server="$(printf '%s' "$serveur" | sed -E 's|//[^:]+:|//127.0.0.1:|')" >/dev/null
  kc wait --for=condition=Ready nodes --all --timeout=180s >/dev/null
  journal "cluster $CONTEXTE prêt"
}

ecrire_empreintes() {
  local image zeros
  zeros="$(printf '%064d' 0)"
  mkdir -p "$DOSSIER_SESSION"
  {
    printf 'images:\n'
    for image in front place-de-marche controle interactions transactions keycloak; do
      printf '  %s: ghcr.io/qvl-collector/%s@sha256:%s\n' "$image" "$image" "$zeros"
    done
  } >"$EMPREINTES"
}

crd_scaledobject() {
  kc apply -f - >/dev/null <<'YAML'
apiVersion: apiextensions.k8s.io/v1
kind: CustomResourceDefinition
metadata:
  name: scaledobjects.keda.sh
spec:
  group: keda.sh
  names: { kind: ScaledObject, plural: scaledobjects, singular: scaledobject }
  scope: Namespaced
  versions:
    - name: v1alpha1
      served: true
      storage: true
      schema:
        openAPIV3Schema: { type: object, x-kubernetes-preserve-unknown-fields: true }
YAML
}

attendre_pods_crees() {
  local i
  for ((i = 0; i < 60; i++)); do
    kc get deployment,statefulset --all-namespaces -o json |
      jq -e '[.items[] | select((.status.replicas // 0) != (.spec.replicas // 1))] | length == 0' >/dev/null && return 0
    sleep 2
  done
  return 1
}

installer() {
  local crees=1
  kc apply -f "$DOSSIER_K8S/socle.yaml" -f "$DOSSIER_K8S/application.yaml" -f "$DOSSIER_K8S/nodeports-autorises.yaml" \
    -f "$DOSSIER_K8S/admission.yaml" -f "$DOSSIER_K8S/base-locale.yaml" >/dev/null
  crd_scaledobject
  hm template application "$(chemin_natif "$DEPOT/infra/application")" -n collector \
    -f "$(chemin_natif "$DEPOT/infra/application/valeurs-aws.yaml")" -f "$(chemin_natif "$EMPREINTES")" |
    kc apply --dry-run=server -f - >/dev/null || echec "rendu AWS du chart refusé par l'admission"
  journal "rendu AWS du chart, crochets compris, admis par l'admission (dry-run)"
  hm upgrade --install canal "$(chemin_natif "$DEPOT/infra/canal")" -n canal >/dev/null
  hm upgrade --install application "$(chemin_natif "$DEPOT/infra/application")" -n collector --no-hooks \
    -f "$(chemin_natif "$DEPOT/infra/application/valeurs-k3d.yaml")" -f "$(chemin_natif "$EMPREINTES")" >/dev/null
  attendre_pods_crees || crees=0
  if kc get events --all-namespaces --field-selector reason=FailedCreate -o name | grep -q .; then
    kc get events --all-namespaces --field-selector reason=FailedCreate >&2
    echec "pods du chart refusés à la création"
  fi
  [ "$crees" -eq 1 ] || echec "pods du chart non créés en 120 s"
  journal "charts installés : aucun pod refusé par Pod Security, l'admission ou les quotas"
}

exiger_outils k3d kubectl helm jq
creer_cluster
ecrire_empreintes
installer
bash "$RACINE_TOOLS/controle-cloisonnement.sh" --contexte "$CONTEXTE"
