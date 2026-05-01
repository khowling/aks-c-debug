#!/usr/bin/env bash
#
# setup-infra.sh — Create AKS cluster and ACR for the debug demo.
#
# Usage:
#   ./scripts/setup-infra.sh [RESOURCE_GROUP] [LOCATION]
#
set -euo pipefail

RG="${1:-aks-debug-demo-rg}"
LOCATION="${2:-westeurope}"
CLUSTER_NAME="aks-debug-cluster"
ACR_NAME="aksdebugdemo$(shuf -i 1000-9999 -n 1)"

echo "==> Creating resource group: $RG in $LOCATION"
az group create --name "$RG" --location "$LOCATION" -o table

echo ""
echo "==> Creating ACR: $ACR_NAME"
az acr create --resource-group "$RG" --name "$ACR_NAME" --sku Basic -o table

echo ""
echo "==> Creating AKS cluster: $CLUSTER_NAME (1 node, Standard_B2s)"
az aks create \
  --resource-group "$RG" \
  --name "$CLUSTER_NAME" \
  --node-count 1 \
  --node-vm-size Standard_B2s \
  --attach-acr "$ACR_NAME" \
  --generate-ssh-keys \
  -o table

echo ""
echo "==> Getting credentials"
az aks get-credentials --resource-group "$RG" --name "$CLUSTER_NAME" --overwrite-existing

echo ""
echo "==> Building and pushing C++ app image"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
az acr build --registry "$ACR_NAME" --image cpp-hello:latest "$SCRIPT_DIR/../src/"

echo ""
echo "============================================"
echo " Infrastructure ready!"
echo " ACR:     $ACR_NAME"
echo " Cluster: $CLUSTER_NAME"
echo " RG:      $RG"
echo ""
echo " Next: Update manifests with your ACR name:"
echo "   sed -i 's/__ACR_NAME__/$ACR_NAME/g' manifests/*.yaml"
echo "============================================"
