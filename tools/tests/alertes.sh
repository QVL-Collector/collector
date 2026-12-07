#!/usr/bin/env bash
# Règles d'alerte du chart infra/observabilite testées par promtool (US-015 AC3, sans cluster) : rendu Helm,
# extraction des groupes de la PrometheusRule, puis infra/observabilite/tests/alertes-test.yaml.
# promtool du PATH, sinon celui de l'image Prometheus épinglée dans infra/observabilite/tiers/supervision.yaml.
#   bash tools/tests/alertes.sh

set -euo pipefail
export MSYS_NO_PATHCONV=1

RACINE="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && { pwd -W 2>/dev/null || pwd; })"
PROMETHEUS_IMAGE="quay.io/prometheus/prometheus:v3.17.0-rc.0-distroless@sha256:1994924cbc1520c16283d2485383abacfe04b1a08b76b465919bfd74bd79e7ce"
TRAVAIL="$(mktemp -d)"
trap 'rm -rf "$TRAVAIL"' EXIT

helm template observabilite "$RACINE/infra/observabilite" -n observabilite --show-only templates/alertes.yaml |
  tr -d '\r' | awk '/^spec:$/ { garder = 1; next } garder { sub(/^  /, ""); print }' >"$TRAVAIL/regles.yaml"
cp "$RACINE/infra/observabilite/tests/alertes-test.yaml" "$TRAVAIL/"
chmod -R a+rX "$TRAVAIL"

promtool_() {
  if command -v promtool >/dev/null 2>&1; then
    (cd "$TRAVAIL" && promtool "$@")
  else
    local dossier="$TRAVAIL"
    command -v cygpath >/dev/null 2>&1 && dossier="$(cygpath -m "$TRAVAIL")"
    docker run --rm --entrypoint /bin/promtool -v "$dossier:/regles:ro" -w /regles "$PROMETHEUS_IMAGE" "$@"
  fi
}

promtool_ check rules regles.yaml
promtool_ test rules alertes-test.yaml
