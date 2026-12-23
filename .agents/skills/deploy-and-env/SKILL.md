---
name: deploy-and-env
description: Use when installing a face or changing ports or env.
---

# Deploy and environment

## Install on the watch

The zip holds native code. A fault can freeze or bootloop the watch and no recovery is known. Ask the user before every install.

1. Keep the stock zip `../dump/dial/15413_1_dial.zip` as the rollback file.
2. `./scripts/deploy.sh <built zip>` (needs `adb`; set `ANDROID_SERIAL` when several devices are attached).
3. In Mibro Fit open the face `Abstract`, delete it, then tap Installation.
4. Rollback: `./scripts/deploy.sh ../dump/dial/15413_1_dial.zip`, reinstall.

## Ports, env, ingress

- Every exposed port comes from env. No hard-coded host ports.
- Any CI/CD added later has the same flow on dev, stage and main; only env values differ.
- Do not change ingress unless asked.

To fix (not fixed): `src/main.zig` hard-codes `127.0.0.1:8360`; there is no `.env.example`.
