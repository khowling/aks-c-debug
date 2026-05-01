#!/usr/bin/env bash
#
# deploy.sh — Deploy namespaces, app, and debug pod to the cluster.
#
# Usage:
#   ./scripts/deploy.sh <ACR_NAME>
#
set -euo pipefail

ACR_NAME="${1:?Usage: ./scripts/deploy.sh <ACR_NAME>}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MANIFESTS_DIR="$SCRIPT_DIR/../manifests"

echo "==> Substituting ACR name in manifests"
sed "s/__ACR_NAME__/$ACR_NAME/g" "$MANIFESTS_DIR/01-namespaces.yaml" | kubectl apply -f -
sed "s/__ACR_NAME__/$ACR_NAME/g" "$MANIFESTS_DIR/02-app-restricted.yaml" | kubectl apply -f -
sed "s/__ACR_NAME__/$ACR_NAME/g" "$MANIFESTS_DIR/03-app-debug.yaml" | kubectl apply -f -

echo ""
echo "==> Waiting for pods to be ready..."
kubectl wait --for=condition=Ready pod/cpp-hello -n app-restricted --timeout=60s
kubectl wait --for=condition=Ready pod/cpp-hello-debug -n debug --timeout=60s

echo ""
echo "==> Deployment complete"
kubectl get pods -n app-restricted
kubectl get pods -n debug
echo ""
echo "Next: ./scripts/attach-debugger.sh"
