---
description: Deploy all AKS infrastructure and test the GDB debugging demo end-to-end
---

# Deploy and Test

Deploy the full AKS C++ GDB debugging demo and verify it works.

## Steps

1. **Create infrastructure** — Run `./scripts/setup-infra.sh` to create the resource group, ACR, AKS cluster, and build the container image. Capture the ACR name from the output.

2. **Deploy workloads** — Run `./scripts/deploy.sh <ACR_NAME>` to create namespaces and deploy pods.

3. **Verify restricted namespace blocks debugging** — Run `./scripts/demo-restricted-fails.sh` and confirm the ephemeral container is rejected with a PSA violation error.

4. **Attach debugger** — Run `./scripts/attach-debugger.sh` and confirm GDB attaches successfully and shows a backtrace with the `compute` function resolved at `hello.cpp`.

5. **Report results** — Summarise what worked and any issues encountered.

## Success Criteria

- [ ] AKS cluster is running with 1 node
- [ ] `cpp-hello` pod is Running in `app-restricted` namespace
- [ ] `cpp-hello-debug` pod shows 2/2 containers Running in `debug` namespace
- [ ] Ephemeral container in restricted namespace is REJECTED by PSA
- [ ] GDB backtrace shows `compute (x=...) at hello.cpp:8`

## Cleanup

After testing, run `./scripts/cleanup.sh` to delete all Azure resources.
