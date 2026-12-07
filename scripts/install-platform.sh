#!/usr/bin/env bash
# Install cluster add-ons on an EKS environment created by terraform/stacks/platform.
#   usage: scripts/install-platform.sh dev|prod
# Run by a platform admin (cluster-admin access entry) - not by app CI.
set -euo pipefail

ENV="${1:?usage: $0 dev|prod}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
STACK="$ROOT/terraform/stacks/platform"
# shellcheck source=../platform/versions.env
source "$ROOT/platform/versions.env"

tf_out() { terraform -chdir="$STACK" output -raw "$1"; }

log() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }

log "Reading Terraform outputs for $ENV"
terraform -chdir="$STACK" init -input=false -reconfigure \
  -backend-config="$ROOT/terraform/environments/$ENV/backend.hcl" >/dev/null
CLUSTER="$(tf_out cluster_name)"
REGION="$(tf_out region)"
VPC_ID="$(tf_out vpc_id)"
LOKI_BUCKET="$(tf_out loki_bucket_name)"
AM_SECRET="$(tf_out alertmanager_secret_name)"

render() {
  sed -e "s|CLUSTER_NAME|$CLUSTER|g" -e "s|AWS_REGION|$REGION|g" -e "s|VPC_ID|$VPC_ID|g" \
      -e "s|LOKI_BUCKET|$LOKI_BUCKET|g" -e "s|ALERTMANAGER_SECRET_NAME|$AM_SECRET|g" "$1"
}

aws eks update-kubeconfig --region "$REGION" --name "$CLUSTER"

helm repo add eks https://aws.github.io/eks-charts >/dev/null
helm repo add external-secrets https://charts.external-secrets.io >/dev/null
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null
helm repo add grafana https://grafana.github.io/helm-charts >/dev/null
helm repo update >/dev/null

log "Namespaces, storage class, RBAC"
kubectl apply -f "$ROOT/platform/namespaces.yaml"
kubectl apply -f "$ROOT/platform/storageclass-gp3.yaml"
kubectl apply -f "$ROOT/platform/rbac-app-deployers.yaml"

log "AWS Load Balancer Controller"
render "$ROOT/platform/values/aws-load-balancer-controller.yaml" |
  helm upgrade --install aws-load-balancer-controller eks/aws-load-balancer-controller \
    --version "$LBC_CHART_VERSION" -n kube-system -f - --wait

log "External Secrets Operator"
helm upgrade --install external-secrets external-secrets/external-secrets \
  --version "$ESO_CHART_VERSION" -n external-secrets \
  -f "$ROOT/platform/values/external-secrets.yaml" --wait
render "$ROOT/platform/cluster-secret-store.yaml" | kubectl apply -f -
render "$ROOT/monitoring/alertmanager-externalsecret.yaml" | kubectl apply -f -

log "kube-prometheus-stack"
render "$ROOT/monitoring/kube-prometheus-stack.values.yaml" |
  helm upgrade --install kps prometheus-community/kube-prometheus-stack \
    --version "$KPS_CHART_VERSION" -n monitoring -f - --wait --timeout 15m

log "Loki (S3 backend) + Alloy"
render "$ROOT/monitoring/loki.values.yaml" |
  helm upgrade --install loki grafana/loki --version "$LOKI_CHART_VERSION" \
    -n monitoring -f - --wait --timeout 15m
render "$ROOT/monitoring/alloy.values.yaml" |
  helm upgrade --install alloy grafana/alloy --version "$ALLOY_CHART_VERSION" \
    -n monitoring -f - --wait

log "Alerts and dashboards"
kubectl apply -f "$ROOT/monitoring/platform-alerts.yaml"
kubectl -n monitoring create configmap dashboard-sample-app \
  --from-file="$ROOT/monitoring/dashboards/sample-app-overview.json" \
  --dry-run=client -o yaml | kubectl label --local -f - grafana_dashboard=1 -o yaml | kubectl apply -f -

log "Platform ready on $CLUSTER"
