#!/usr/bin/env bash
#
# cleanup.sh — Delete all Azure resources created by this demo.
#
# Usage:
#   ./scripts/cleanup.sh [RESOURCE_GROUP]
#
set -euo pipefail

RG="${1:-aks-debug-demo-rg}"

echo "==> This will DELETE resource group '$RG' and ALL resources in it."
read -p "    Are you sure? (y/N) " confirm
if [[ "$confirm" != "y" && "$confirm" != "Y" ]]; then
  echo "Cancelled."
  exit 0
fi

echo "==> Deleting resource group: $RG"
az group delete --name "$RG" --yes --no-wait

echo "==> Deletion initiated (runs in background)."
echo "    Check status: az group show -n $RG --query properties.provisioningState"
