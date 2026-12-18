# CET-AL00 temporary KernelSU late-load port

This repository documents a device-tested temporary KernelSU/BakaSU late-load chain for Huawei Mate 50 (`CET-AL00` / `HWCET`), HarmonyOS `4.0.0.128(C00E116R5P6)`, kernel `5.10.136-ga9c554378a4c-dirty`.

It publishes only original source, configuration, patching tools, safety gates, and sanitized research notes. It does **not** redistribute firmware, `vmlinux`, APKs, kernel modules, `ksud`, device logs, signing keys, or user data.

The verified chain is:

1. A source-built 0x1d0-byte bridge is inserted into the official DFRoot v4.7 `libdfroot.so`. Its one-shot init-domain worker enables three kmem trace events.
2. The Timer route from `sesame-root` (CVE-2026-98260) uses the supplied exact-build profile to obtain a full-capability fake credential and the conditional kernel write used to clear `sig_enforce`.
3. A three-instruction adapter fixes the DCO/BakaSU donor module's hard-coded `__arm64_sys_ni_syscall` and `commit_creds` link addresses for CET.
4. The handoff loads the adapted module, invokes BakaSU late-load for `com.resukisu.resukisu`, and returns SELinux to Enforcing.
5. BakaSU Manager grants `su` only to selected apps. Root and the module disappear after reboot.

The tested result was `kernelsu ... Live (OE)`, BakaSU driver version 30702/UAPI 6, BakaSU Manager v4.2.0-rc3 build 35309, and `su -c id` from Termux returning `uid=0(root)` with `u:r:ksu:s0`, while SELinux was `Enforcing`.

## Strict scope

Do not use this profile on a merely similar firmware. The scripts require:

- product: `HWCET`;
- build: `4.0.0.128`;
- kernel release: `5.10.136-ga9c554378a4c-dirty`.

Run the patched DFRoot bridge once and Timer once per clean boot. Never retry either in the same boot. Keep the foreground Timer holder alive. Back up all data first and use only on devices you own or are explicitly authorized to test.

## Quick path

The Chinese [README.md](README.md) contains the complete, tested command sequence. In outline:

```powershell
py -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt

.\tools\build_dfroot_bridge.ps1 -NdkRoot C:\Android\Sdk\ndk\<version>

python .\tools\patch_dco_kernelsu_cet.py `
  .\private\DCO-AL00-43499-FullRoot-Chain\assets\kernelsu_shim_v3.ko `
  .\private\dco-kernelsu-shim-v3-cet.ko

.\host\prepare-device.ps1 -Serial '<adb serial>' `
  -Timer .\private\sesame-root\build\native\timer `
  -Ksud .\private\DCO-AL00-43499-FullRoot-Chain\assets\libksud.so `
  -Module .\private\dco-kernelsu-shim-v3-cet.ko

.\host\run-timer-once.ps1 -Serial '<adb serial>'
```

After manager authorization, test from Termux with `su -c id`. Verify from another host terminal with `host/verify.ps1`.

RebirthRoot/CVE-2026-143204 was investigated but is not part of the successful path. See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md), [docs/ROOT_CAUSE.md](docs/ROOT_CAUSE.md), and [THIRD_PARTY.md](THIRD_PARTY.md) for the full technical and licensing record.
