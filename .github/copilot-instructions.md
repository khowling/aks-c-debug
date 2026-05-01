# Repository: AKS C++ GDB Debugging Demo

This repository demonstrates how to attach GDB to a running C++ container in Azure Kubernetes Service (AKS) using Pod Security Admission, shared process namespaces, and the SYS_PTRACE capability.

## Structure

- `src/` — C++ sample app and Dockerfile (built with debug symbols `-g -O0`)
- `manifests/` — Kubernetes YAML (namespaces, pods, RBAC)
- `scripts/` — Bash scripts for infra setup, deployment, debugging, and cleanup

## Key Concepts

- The `app-restricted` namespace uses PSA `restricted` — no debugging allowed
- The `debug` namespace uses PSA `privileged` — allows `SYS_PTRACE` for GDB
- The debug pod uses `shareProcessNamespace: true` so the sidecar can see the app's PID
- Manifests use `__ACR_NAME__` as a placeholder — substitute with the actual ACR name at deploy time

## Working with this repo

- Infrastructure is Azure-based: Resource Group → ACR → AKS cluster
- The AKS cluster needs only 1 node (Standard_B2s is sufficient for demo)
- The ACR name must be globally unique — scripts append a random suffix
- Always run `az aks get-credentials` before kubectl commands
- After deploying, verify pods are Running before attempting debug attach
- The `attach-debugger.sh` script handles GDB install, binary copy, and attach in one step

## Testing checklist

When verifying the demo works end-to-end:
1. App pod is Running in `app-restricted` namespace
2. Debug pod (2/2 containers) is Running in `debug` namespace
3. `demo-restricted-fails.sh` shows PSA rejection error
4. `attach-debugger.sh` shows a GDB backtrace with resolved symbols (e.g. `compute` at `hello.cpp`)
5. Cleanup deletes the resource group
