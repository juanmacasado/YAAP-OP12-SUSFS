# Hide Root Mounts

KernelSU module that keeps apps from seeing root mounts: patched APKs mounted by
Morphe or ReVanced modules, module overlays and anything else that comes from
`/data/adb`. It is made to keep working after a system update.

## How it hides

| Layer | What it does | Needs |
|---|---|---|
| Unmount | KernelSU detaches patched APKs inside the apps that must not see them | KernelSU Next, any kernel |
| SUSFS | Leaves root mounts out of `/proc/self/mountinfo`, `mounts` and `mountstats` for every process without root | SUSFS 2.x in the kernel, or a supported phone |

Root still sees everything, and patched apps stay patched.

| Phone | SUSFS |
|---|---|
| Kernel with SUSFS 2.x built in (tested on a OnePlus 7) | Turned on at every boot |
| OnePlus 12 with YAAP | Loaded as a kernel module, built by this repository for each kernel |
| Anything else | Unmount layer only |

## Install

1. In KernelSU, turn **Umount modules off** for each patched app, or it opens
   without its patches. Leave it on (the default) for apps that must not see root.
2. Install the ZIP and reboot.
3. Tap **Action** to see the status, including what a process without root can read.

## System updates (OnePlus 12)

A kernel module only fits the exact kernel it was built for. A workflow checks
YAAP's kernel every six hours and publishes a module for each new one in the
[`kernels`](https://github.com/juanmacasado/Hide-Root-Mounts/releases/tag/kernels) release.

1. Install the update and patch KernelSU into the other slot as usual, for
   instance with [KSUPatcher](https://github.com/RealJohnGalt/ksupatcher).
2. Optional: tap **Action** before the reboot. It reads which kernel the update
   brings and downloads its module. The phone also does this by itself within ten minutes.
3. Reboot. If the module was not ready, it downloads and loads later, without another reboot.

Until then the unmount layer keeps working. If a big kernel change breaks the
build, SUSFS stays off until it is fixed here.

## Safety

- A module is loaded only if its checksum matches and it was built for the running
  kernel release. The kernel then checks a fingerprint of its own structures.
- It loads after the boot has finished. After two crashes in a row it stays off
  until you tap Action.
- It is still code running in the kernel: a bug can crash the phone.

## Limits

- It hides mounts, not every trace of root. It cannot promise that an app will not
  detect root or ban an account.
- SUSFS built into a kernel hides only what was mounted during boot: an app patched
  or updated later stays visible until a reboot.

[How it works](docs/how-it-works.md) covers the details and how to build it.

## License

GPL-3.0-or-later, except `kernel/trim.py` and the kernel modules, which derive from
[KernelSU Next](https://github.com/KernelSU-Next/KernelSU-Next)'s `kernel/susfs` and are
GPL-2.0-only. SUSFS is by [simonpunk](https://gitlab.com/simonpunk/susfs4ksu).
