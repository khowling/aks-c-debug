#!/usr/bin/env bash
#
# crash-demo.sh — Trigger a deliberate crash in the C++ app and capture
#                 the in-process stack trace from logs.
#
# Demonstrates Option 2: in-process stack unwinding via backtrace().
# No SYS_PTRACE capability required — works in the restricted namespace.
#
# Usage:
#   ./scripts/crash-demo.sh [POD_NAME] [NAMESPACE]
#
set -euo pipefail

POD="${1:-cpp-hello}"
NS="${2:-app-restricted}"

echo "==> Finding app PID in $POD ($NS)"
APP_PID=$(kubectl exec "$POD" -n "$NS" -- \
  ps aux | grep "./hello" | grep -v grep | awk '{print $2}' | head -1)
echo "    PID: $APP_PID"

echo ""
echo "==> Sending SIGUSR1 to trigger deliberate crash..."
kubectl exec "$POD" -n "$NS" -- kill -SIGUSR1 "$APP_PID"

echo "==> Waiting for stack trace..."
sleep 2

echo ""
echo "=== STACK TRACE FROM LOGS (no SYS_PTRACE needed) ============="
kubectl logs "$POD" -n "$NS" | grep -A 40 "SIGUSR1 received\|CRASH STACK TRACE"
echo "==============================================================="
