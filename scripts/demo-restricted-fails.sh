#!/usr/bin/env bash
#
# demo-restricted-fails.sh — Demonstrate that debugging is blocked in a restricted namespace.
#
# Usage:
#   ./scripts/demo-restricted-fails.sh
#
set -euo pipefail

echo "==> Attempting to attach an ephemeral debug container in the RESTRICTED namespace..."
echo "    (This should be rejected by Pod Security Admission)"
echo ""

kubectl debug -it cpp-hello -n app-restricted \
  --image=ubuntu:22.04 \
  --target=app \
  -- echo "If you see this, PSA is not enforcing" 2>&1 || true

echo ""
echo "==> As expected, the restricted namespace blocks debugging."
echo "    Use the 'debug' namespace instead (see ./scripts/attach-debugger.sh)"
