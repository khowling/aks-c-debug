#!/usr/bin/env bash
#
# attach-debugger.sh — Attach GDB to the running C++ app in the debug namespace.
#
# This script:
#   1. Finds the app PID via the shared process namespace
#   2. Copies the app binary into the sidecar for symbol resolution
#   3. Attaches GDB and prints a backtrace
#
# Requirements on the debugger container:
#   - SYS_PTRACE capability
#   - seccompProfile: Unconfined  (default seccomp blocks ptrace syscall
#                                  even when SYS_PTRACE capability is set)
#
# Usage:
#   ./scripts/attach-debugger.sh [POD_NAME] [NAMESPACE]
#
set -euo pipefail

POD="${1:-cpp-hello-debug}"
NS="${2:-debug}"

echo "==> GDB version in debugger sidecar"
kubectl exec "$POD" -n "$NS" -c debugger -- gdb --version | head -1

echo "==> Finding app PID"
APP_PID=$(kubectl exec "$POD" -n "$NS" -c debugger -- \
  bash -c 'ps aux | grep "./hello" | grep -v grep | awk "{print \$2}" | head -1')
echo "    PID: $APP_PID"

echo "==> Copying app binary for symbol resolution"
kubectl exec "$POD" -n "$NS" -c app -- cat /app/hello | \
  kubectl exec -i "$POD" -n "$NS" -c debugger -- bash -c 'cat > /tmp/hello && chmod +x /tmp/hello'

echo ""
echo "==> Attaching GDB (backtrace)"
echo "========================================="
kubectl exec "$POD" -n "$NS" -c debugger -- bash -c "
gdb -batch -q \
  -ex 'set auto-load safe-path /' \
  -ex 'set sysroot /' \
  -ex 'file /tmp/hello' \
  -ex 'attach $APP_PID' \
  -ex 'echo === THREADS ===\n' \
  -ex 'info threads' \
  -ex 'echo \n=== BACKTRACE ===\n' \
  -ex 'bt' \
  -ex 'detach' \
  -ex 'quit' 2>&1
"
echo "========================================="
echo ""
echo "For interactive debugging:"
echo "  kubectl exec -it $POD -n $NS -c debugger -- bash"
echo ""
echo "  kubectl exec $POD -n $NS -c app -- cat /app/hello | kubectl exec -i $POD -n $NS -c debugger -- bash -c 'cat > /tmp/hello && chmod +x /tmp/hello'"
echo "  APP_PID=\$(ps aux | grep './hello' | grep -v grep | awk '{print \$2}')"
echo "  gdb -ex 'set sysroot /' -ex 'file /tmp/hello' -ex \"attach \$APP_PID\""
