# Debugging C++ Containers in AKS with GDB

A demonstration of how to attach a debugger (GDB) to a running C++ application in Azure Kubernetes Service (AKS), working around the non-root and Pod Security Admission restrictions.

## The Problem

When running C++ applications in AKS with security best practices:
- Containers run as **non-root**
- Namespaces enforce **restricted** Pod Security Admission (PSA)
- The `SYS_PTRACE` Linux capability (required by GDB) is **not allowed**

This means you cannot simply `gdb -p <pid>` inside a production container.

## The Solution

Use a **dedicated debug namespace** with relaxed PSA (`privileged`) and a **sidecar container** with `SYS_PTRACE` capability. Both containers run as **non-root (UID 1000)**. The app and debugger share a process namespace so GDB can see and attach to the app's process.

```
┌─ debug namespace (PSA: privileged) ──────────────────────────┐
│  Pod: cpp-hello-debug                                         │
│  shareProcessNamespace: true                                  │
│                                                               │
│  ┌─ container: app ──────────┐  ┌─ container: debugger ────┐ │
│  │  ./hello (PID 7)          │  │  GDB, UID 1000           │ │
│  │  UID/GID: 1000/1000       │  │  SYS_PTRACE (bounding)   │ │
│  │  prctl(SET_PTRACER_ANY)   │  │  seccomp: Unconfined     │ │
│  │  AppArmor: Unconfined     │  │  AppArmor: Unconfined    │ │
│  └───────────────────────────┘  └──────────────────────────┘ │
└───────────────────────────────────────────────────────────────┘
```

### Why four security settings are required

| Layer | What blocks ptrace | Fix |
|---|---|---|
| **Kernel UID/GID check** | UIDs *and* GIDs must match before Yama's exception is consulted | `runAsGroup: 1000` on app (match debugger's GID) |
| **Yama ptrace_scope=1** | Blocks non-root sibling ptrace; `CAP_SYS_PTRACE` alone is not effective for non-root | App calls `prctl(PR_SET_PTRACER, PR_SET_PTRACER_ANY)` at startup |
| **AppArmor** | `cri-containerd.apparmor.d` blocks cross-container ptrace for non-root — checked on **both** ptracer and ptracee | `appArmorProfile: Unconfined` on **both** containers |
| **Seccomp** | Default Kubernetes seccomp profile blocks `ptrace` syscall | `seccompProfile: Unconfined` on debugger |

> **Note on `CAP_SYS_PTRACE`**: Adding this capability puts it in the bounding set but not the effective set for non-root processes. It does NOT bypass Yama for non-root users. The `prctl` exception path is the correct non-root mechanism.

## Alternatives Comparison

| # | Approach | Needs SYS_PTRACE? | Needs privileged NS? | Automated? | Production safe? |
|---|---|---|---|---|---|
| 1 | Add `SYS_PTRACE` to app container | ✅ | ✅ | ✅ | 🟠 Medium risk |
| 2 | In-process stack unwinding (libbacktrace, Breakpad) | ❌ | ❌ | ✅ | 🟢 Safest |
| 3 | Sidecar debugger + shared PID namespace **(this demo)** | ✅ | ✅ | Manual | 🟠 Medium risk |
| 4 | `kubectl debug` ephemeral container | ✅ | ✅ | Manual | 🟠 Medium risk |
| 5 | Core dumps → persistent storage → analyze offline | ❌ | ❌* | ✅ | 🟡 Low risk |

\* DaemonSet to set core_pattern requires privileged access at the node level.

**Recommendation:** Use **Option 2** (in-process unwinding) for automated crash capture in production. Use **Option 3/4** (this demo) for interactive troubleshooting.

## Prerequisites

- Azure CLI (`az`) logged in with permissions to create resources
- `kubectl` installed
- An Azure subscription

## Quick Start

### 1. Create Infrastructure

```bash
./scripts/setup-infra.sh [RESOURCE_GROUP] [LOCATION]
# Defaults: aks-debug-demo-rg, westeurope
```

This creates:
- A resource group
- An Azure Container Registry (ACR)
- A single-node AKS cluster
- Builds and pushes the C++ demo app image

### 2. Deploy the App

```bash
./scripts/deploy.sh <ACR_NAME>
```

This creates:
- `app-restricted` namespace (PSA: restricted) — simulates production
- `debug` namespace (PSA: privileged) — allows debugging
- The C++ app in both namespaces (debug NS includes GDB sidecar)

### 3. Demonstrate the Restriction

```bash
./scripts/demo-restricted-fails.sh
```

Shows that debugging is rejected in the restricted namespace.

### 4. Attach the Debugger (interactive GDB)

```bash
./scripts/attach-debugger.sh
```

Finds the app PID, attaches GDB via the shared process namespace, and prints a backtrace with resolved symbols.

For **interactive** debugging:

```bash
kubectl exec -it cpp-hello-debug -n debug -c debugger -- bash

APP_PID=$(ps aux | grep "./hello" | grep -v grep | awk '{print $2}')
gdb -ex "set sysroot /proc/$APP_PID/root" \
    -ex "file /proc/$APP_PID/root/app/hello" \
    -ex "attach $APP_PID"
```

### 5. Crash Demo (in-process stack trace — no SYS_PTRACE needed)

```bash
./scripts/crash-demo.sh
```

Sends `SIGUSR1` to the app in the **restricted** namespace. The app's built-in signal handler triggers a deliberate crash and prints a full stack trace to stderr — captured via `kubectl logs`. No debugger, no extra capabilities required.

This demonstrates **Option 2** from the alternatives table: the safest approach for production crash diagnostics.

### 5. Reset the Demo (re-run without recreating infrastructure)

To tear down just the namespaces and pods and start the demo from scratch without rebuilding the cluster or ACR:

```bash
kubectl delete namespace app-restricted debug

# Then re-deploy
./scripts/deploy.sh <ACR_NAME>
```

### 6. Cleanup

```bash
./scripts/cleanup.sh [RESOURCE_GROUP]
```

## Project Structure

```
.
├── README.md
├── src/
│   ├── hello.cpp          # Sample C++ app (loops with a compute function)
│   └── Dockerfile         # Multi-stage build with debug symbols (-g -O0)
├── manifests/
│   ├── 01-namespaces.yaml # Restricted + debug namespaces with PSA labels
│   ├── 02-app-restricted.yaml  # App in restricted NS (no debugging possible)
│   ├── 03-app-debug.yaml       # App + GDB sidecar in debug NS
│   └── 04-rbac-debug.yaml      # RBAC role/binding for debug namespace
└── scripts/
    ├── setup-infra.sh     # Create RG, ACR, AKS cluster
    ├── deploy.sh          # Deploy namespaces and pods
    ├── attach-debugger.sh # Install GDB and attach to running app
    ├── demo-restricted-fails.sh  # Show PSA blocking debug attempts
    └── cleanup.sh         # Delete all Azure resources
```

## Key Concepts

### Pod Security Admission (PSA)

Kubernetes admission controller that enforces security standards per namespace:

| Level | SYS_PTRACE allowed? | Use case |
|---|---|---|
| `restricted` | ❌ | Production workloads |
| `baseline` | ❌ | General workloads |
| `privileged` | ✅ | Debugging, system components |

### SYS_PTRACE

A Linux capability required for one process to observe/control another (used by GDB, strace, etc.). Containers drop this by default for security.

### shareProcessNamespace

When set to `true` on a Pod, all containers share a single PID namespace. This allows the debugger sidecar to see (and attach to) the app container's processes.

## Security Considerations

- The `debug` namespace should be **RBAC-locked** to trusted engineers only (see `manifests/04-rbac-debug.yaml`)
- Never run production workloads with `SYS_PTRACE` permanently enabled
- Consider **Just-In-Time (JIT) access** patterns — create debug pods only when needed, delete after use
- Audit all activity in the debug namespace via Azure Monitor / Kubernetes audit logs
- The debug namespace `warn: baseline` label will surface warnings when capabilities exceed baseline

## References

- [AKS: Connect to cluster nodes](https://learn.microsoft.com/en-us/azure/aks/node-access)
- [Kubernetes: Debug Running Pods](https://kubernetes.io/docs/tasks/debug/debug-application/debug-running-pod/)
- [Kubernetes: Pod Security Standards](https://kubernetes.io/docs/concepts/security/pod-security-standards/)
- [Kubernetes: Share Process Namespace](https://kubernetes.io/docs/tasks/configure-pod-container/share-process-namespace/)
- [Microsoft Q&A: Core dumps in AKS](https://learn.microsoft.com/en-us/answers/questions/29354/how-can-i-access-the-core-dump-file-if-a-container)

---

## Appendix: On-demand debugging without a pre-deployed sidecar

The sidecar approach in this demo requires the debugger container to be present when the pod is created. If you need to attach a debugger to an **already running pod** that has no sidecar, you can inject an ephemeral container manually via the Kubernetes API.

> **Note:** `kubectl debug` does this automatically but does not support adding `SYS_PTRACE` via a CLI flag in most kubectl versions. The workaround below patches the ephemeral container spec directly.

### Why not just use `kubectl debug`?

`kubectl debug` injects an ephemeral container with no extra capabilities. GDB will attach but fail with `ptrace: Operation not permitted` because `SYS_PTRACE` is absent. There is no `--security-context` flag to fix this cleanly.

### Workaround: inject ephemeral container with SYS_PTRACE via API

```bash
POD=<your-pod>
NS=<your-namespace>   # must be PSA privileged

# 1. Generate the ephemeral container spec
kubectl debug "$POD" -n "$NS" \
  --image=mcr.microsoft.com/devcontainers/cpp:ubuntu-22.04 \
  --target=app \
  --dry-run=client -o json > /tmp/debug-patch.json

# 2. Add SYS_PTRACE and runAsUser to the ephemeral container's securityContext
#    Edit /tmp/debug-patch.json — find the ephemeralContainers entry and add:
#    "securityContext": {
#      "runAsNonRoot": true,
#      "runAsUser": 1000,
#      "capabilities": { "add": ["SYS_PTRACE"] }
#    }

# 3. Inject via the ephemeralcontainers subresource
kubectl replace --raw \
  "/api/v1/namespaces/$NS/pods/$POD/ephemeralcontainers" \
  -f /tmp/debug-patch.json

# 4. Attach to the ephemeral container
kubectl attach -it "$POD" -n "$NS" -c debugger
```

### Trade-offs

| | Pre-deployed sidecar (this demo) | On-demand ephemeral |
|---|---|---|
| Needs planning ahead | ✅ Yes | ❌ No |
| Simple to use | ✅ Yes | ❌ Requires JSON patching |
| Works on existing running pod | ❌ No | ✅ Yes |
| Pod restart required | ❌ No | ❌ No |

For production incidents where you cannot redeploy, the ephemeral container approach is the only option. For planned debugging sessions the sidecar approach is simpler and more reliable.

---

## Appendix: How non-root GDB attach works (the four security layers)

Getting GDB to attach across containers as a **non-root user** on AKS requires addressing four independent security mechanisms. All four must be satisfied — missing any one returns `EPERM`.

### The three changes made

**1. `src/hello.cpp` — App calls `prctl` at startup**

```cpp
#include <sys/prctl.h>
// ...
prctl(PR_SET_PTRACER, PR_SET_PTRACER_ANY, 0, 0, 0);
```

Registers with the Yama LSM: "any process with `SYS_PTRACE` may attach to me." Without this, Yama blocks all non-root sibling ptrace.

**2. `manifests/03-app-debug.yaml` — App container gets matching GID + AppArmor unconfined**

```yaml
- name: app
  securityContext:
    runAsUser: 1000
    runAsGroup: 1000          # must match debugger GID
    appArmorProfile:
      type: Unconfined        # AppArmor checks ptracee side too
```

**3. `manifests/03-app-debug.yaml` — Debugger container becomes non-root + AppArmor unconfined**

```yaml
- name: debugger
  securityContext:
    runAsNonRoot: true
    runAsUser: 1000
    capabilities:
      add: ["SYS_PTRACE"]
    seccompProfile:
      type: Unconfined
    appArmorProfile:
      type: Unconfined
```

### Why each layer matters

| # | Security layer | What happens without the fix | Fix |
|---|---|---|---|
| 1 | **Kernel UID/GID check** | Linux `__ptrace_may_access()` checks UID **and** GID match before consulting Yama — GID mismatch returns EPERM silently, making `prctl` appear broken | `runAsGroup: 1000` on app (match debugger's GID) |
| 2 | **Yama `ptrace_scope=1`** | Blocks non-root sibling ptrace. `CAP_SYS_PTRACE` sits in the bounding set but **not** the effective set for non-root — it does not bypass Yama | App calls `prctl(PR_SET_PTRACER, PR_SET_PTRACER_ANY)` |
| 3 | **AppArmor `cri-containerd.apparmor.d`** | AKS's default AppArmor profile blocks cross-container ptrace for non-root. Checked on **both** the ptracer (debugger) and ptracee (app) sides | `appArmorProfile: Unconfined` on **both** containers |
| 4 | **Seccomp default profile** | Kubernetes default seccomp blocks the `ptrace` syscall entirely, regardless of capabilities | `seccompProfile: Unconfined` on debugger |

> **Key insight:** `CAP_SYS_PTRACE` is commonly misunderstood. For non-root processes it only enters the *bounding* set, not the *effective* set. It grants the ability to call `ptrace()` the syscall (layer 4), but does **not** bypass Yama (layer 2) the way root does. The `prctl` exception path is the correct non-root mechanism for Yama.
