#!/usr/bin/env bash
#
# attach-debugger.sh — Attach GDB to the running C++ app in the debug namespace.
#
# This script:
#   1. Installs GDB in the debugger sidecar (if not already present)
#   2. Finds the app's PID via the shared process namespace
#   3. Attaches GDB using /proc/<pid>/root to access the app container's
#      filesystem directly — no binary copy needed
#
# Note: 'set sysroot /proc/<pid>/root' tells GDB to resolve the binary AND
# all shared libraries (libc, libstdc++ etc.) from the app container's own
# filesystem via /proc. This works regardless of whether the two containers
# use the same base image, and always matches the exact running binary.
#
# Usage:
#   ./scripts/attach-debugger.sh [POD_NAME] [NAMESPACE]
#
set -euo pipefail

POD="${1:-cpp-hello-debug}"
NS="${2:-debug}"

echo "==> Installing GDB in debugger sidecar ($POD/$NS)"
kubectl exec "$POD" -n "$NS" -c debugger -- bash -c \
  'which gdb >/dev/null 2>&1 && echo "GDB already installed: $(gdb --version | head -1)" || (apt-get update -qq && apt-get install -y -qq gdb procps >/dev/null 2>&1)'

echo "==> Finding app PID"
APP_PID=$(kubectl exec "$POD" -n "$NS" -c debugger -- \
  bash -c 'ps aux | grep "./hello" | grep -v grep | awk "{print \$2}" | head -1')
echo "    PID: $APP_PID"

echo ""
echo "==> Attaching GDB (backtrace + locals)"
echo "========================================="
kubectl exec "$POD" -n "$NS" -c debugger -- bash -c "
gdb -batch -q \
  -ex 'set sysroot /proc/$APP_PID/root' \
  -ex 'file /proc/$APP_PID/root/app/hello' \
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
echo "  APP_PID=\$(ps aux | grep './hello' | grep -v grep | awk '{print \$2}')"
echo "  gdb -ex \"set sysroot /proc/\$APP_PID/root\" \\"
echo "      -ex \"file /proc/\$APP_PID/root/app/hello\" \\"
echo "      -ex \"attach \$APP_PID\""
echo ""
echo "Note: /proc/<pid>/root exposes the app container's filesystem to the"
echo "sidecar via the shared process namespace — no binary copy needed."
