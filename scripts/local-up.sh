#!/usr/bin/env bash
# Spin up the whole stack on a local kind cluster:
# app + Prometheus/Grafana/Alertmanager + Loki + Alloy.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CLUSTER="${CLUSTER:-devops-assessment}"
# shellcheck source=../platform/versions.env
source "$ROOT/platform/versions.env"

log() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }

log "Creating kind cluster '$CLUSTER'"
if ! kind get clusters | grep -qx "$CLUSTER"; then
  kind create cluster --name "$CLUSTER" --config "$ROOT/scripts/kind-config.yaml" --wait 120s
fi
kubectl config use-context "kind-$CLUSTER"

log "Helm repositories"
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null
helm repo add grafana https://grafana.github.io/helm-charts >/dev/null
helm repo update >/dev/null

log "Namespaces (Pod Security Admission labels)"
kubectl apply -f "$ROOT/platform/namespaces.yaml"

log "Grafana admin + Alertmanager secrets (local dummies; on EKS these come from Secrets Manager)"
kubectl -n monitoring create secret generic grafana-admin \
  --from-literal=admin-user=admin --from-literal=admin-password="${GRAFANA_PASSWORD:-admin-local}" \
  --dry-run=client -o yaml | kubectl apply -f -
kubectl -n monitoring create secret generic alertmanager-notifications \
  --from-literal=slack_webhook_url=http://localhost:9/dummy-webhook \
  --dry-run=client -o yaml | kubectl apply -f -

log "kube-prometheus-stack $KPS_CHART_VERSION"
helm upgrade --install kps prometheus-community/kube-prometheus-stack \
  --version "$KPS_CHART_VERSION" -n monitoring \
  -f "$ROOT/monitoring/kube-prometheus-stack.values.yaml" \
  -f "$ROOT/monitoring/local/kube-prometheus-stack.local.yaml" \
  --wait --timeout 10m

log "Loki $LOKI_CHART_VERSION (single binary)"
helm upgrade --install loki grafana/loki --version "$LOKI_CHART_VERSION" -n monitoring \
  -f "$ROOT/monitoring/local/loki.local.yaml" --wait --timeout 10m

log "Alloy $ALLOY_CHART_VERSION (log collector DaemonSet)"
sed "s/CLUSTER_NAME/kind-local/" "$ROOT/monitoring/alloy.values.yaml" |
  helm upgrade --install alloy grafana/alloy --version "$ALLOY_CHART_VERSION" -n monitoring \
    -f - --wait --timeout 5m

log "Platform alerts + dashboards"
kubectl apply -f "$ROOT/monitoring/platform-alerts.yaml"
kubectl -n monitoring create configmap dashboard-sample-app \
  --from-file="$ROOT/monitoring/dashboards/sample-app-overview.json" \
  --dry-run=client -o yaml | kubectl label --local -f - grafana_dashboard=1 -o yaml | kubectl apply -f -

log "Building and loading the app image"
docker build -t sample-app:local --build-arg APP_VERSION=local "$ROOT/app"
kind load docker-image sample-app:local --name "$CLUSTER"

log "Deploying sample-app"
helm upgrade --install sample-app "$ROOT/helm/sample-app" -n sample-app \
  -f "$ROOT/helm/sample-app/values-local.yaml" --wait --timeout 5m
helm test sample-app -n sample-app --logs

cat <<MSG

Done. Try:
  kubectl -n sample-app port-forward svc/sample-app 8080:80     # then curl localhost:8080/api/v1/info
  kubectl -n monitoring port-forward svc/kps-grafana 3000:80     # Grafana  admin / ${GRAFANA_PASSWORD:-admin-local}
  kubectl -n monitoring port-forward svc/kps-kube-prometheus-stack-prometheus 9090:9090
MSG
