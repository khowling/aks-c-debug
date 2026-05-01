#!/usr/bin/env bash
#
# attach-debugger.sh — Attach GDB to the running C++ app in the debug namespace.
#
# This script:
#   1. Installs GDB in the debugger sidecar (if not already present)
#   2. Copies the app binary for symbol resolution
#   3. Attaches GDB and prints a backtrace
#
# Usage:
#   ./scripts/attach-debugger.sh [POD_NAME] [NAMESPACE]
#
set -euo pipefail

POD="${1:-cpp-hello-debug}"
NS="${2:-debug}"

echo "==> Installing GDB in debugger sidecar ($POD/$NS)"
kubectl exec "$POD" -n "$NS" -c debugger -- bash -c \
  'which gdb >/dev/null 2>&1 || (apt-get update -qq && apt-get install -y -qq gdb procps >/dev/null 2>&1)'

echo "==> Copying app binary for symbol resolution"
kubectl exec "$POD" -n "$NS" -c app -- cat /app/hello | \
  kubectl exec -i "$POD" -n "$NS" -c debugger -- bash -c 'cat > /tmp/hello && chmod +x /tmp/hello'

echo "==> Finding app PID"
APP_PID=$(kubectl exec "$POD" -n "$NS" -c debugger -- \
  bash -c 'ps aux | grep "./hello" | grep -v grep | awk "{print \$2}" | head -1')
echo "    PID: $APP_PID"

echo ""
echo "==> Attaching GDB (backtrace + locals)"
echo "========================================="
kubectl exec "$POD" -n "$NS" -c debugger -- bash -c "
gdb -batch -q \
  -ex 'file /tmp/hello' \
  -ex 'attach $APP_PID' \
  -ex 'echo === THREADS ===\n' \
  -ex 'info threads' \
  -ex 'echo \n=== BACKTRACE ===\n' \
  -ex 'bt' \
  -ex 'detach' \
  -ex 'quit' 2>&1 | grep -v 'Error while\|Could not open\|warning:\|Unable to find'
"
echo "========================================="
echo ""
echo "For interactive debugging:"
echo "  kubectl exec -it $POD -n $NS -c debugger -- bash"
echo "  gdb -ex 'file /tmp/hello' -ex 'attach $APP_PID'"
