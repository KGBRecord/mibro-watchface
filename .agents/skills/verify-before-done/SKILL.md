---
name: verify-before-done
description: Use before claiming done. Runs tests and UI checks.
---

# Verify before done

Zig is 0.17.1 (`~/.zvm/bin/zig` when `zig` is not on PATH).

1. `zig build test`: builds a face from the default design in `web/index.html` and checks CRC and input rejection.
2. `zig build`.
3. `zig build run`, then drive `http://127.0.0.1:8360` in a headed browser at 1440 and 390 wide: drag, arrow keys, add and delete, layer order, presets, Build and download. Save screenshots; check console errors.
4. `unzip -t` on the downloaded zip.
5. A face on a real watch is verified only by a photo of the watch after install (see `deploy-and-env`).

Report the command, its fresh output, and what was NOT verified. Build success alone proves nothing about the watch.
