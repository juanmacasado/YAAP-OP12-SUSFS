# Hide Root Mounts for the OnePlus 12 with YAAP

KernelSU Next module that keeps apps from seeing root mounts: patched APKs mounted by
Morphe or ReVanced modules, module overlays and anything else that comes from
`/data/adb`. It is made to keep working after a system update.

**Only for the OnePlus 12 (`waffle`) running [YAAP](https://github.com/yaap).** It does
not install on anything else: the kernel modules here fit YAAP's kernels and no others.

## How it hides

[SUSFS](https://gitlab.com/simonpunk/susfs4ksu) leaves root mounts out of the lists apps
can read (`/proc/self/mountinfo`, `mounts` and `mountstats`). YAAP's kernel does not have
SUSFS, and the one KernelSU Next brings does not load on it, so this repository builds it
as a kernel module for each YAAP kernel. The phone downloads the file it needs from the
[`kernels`](https://github.com/juanmacasado/Hide-Root-Mounts/releases/tag/kernels) release.

As a second layer that does not depend on the kernel version, KernelSU detaches the
patched APKs inside the apps that must not see them.

Root still sees everything, and patched apps stay patched.

## Install

1. In KernelSU Next, turn **Umount modules off** for each patched app, or it opens
   without its patches. Leave it on (the default) for apps that must not see root.
2. Install the ZIP and reboot.
3. Tap **Action** to see the status, including what a process without root can read.

## System updates

A kernel module only fits the exact kernel it was built for. A workflow checks YAAP's
kernel every six hours and publishes a module for each new one.

1. Install the update and patch KernelSU Next into the other slot as usual, for instance
   with [KSUPatcher](https://github.com/RealJohnGalt/ksupatcher).
2. Optional: tap **Action** before the reboot. It reads which kernel the update brings
   and downloads its module. The phone also does this by itself within ten minutes.
3. Reboot. If the module was not ready, it downloads once there is a network and loads
   without another reboot.

Until then the second layer keeps working. If a big kernel change breaks the build,
SUSFS stays off until it is fixed here.

## Safety

- A module is loaded only if its checksum matches and it was built for the running
  kernel release. The kernel then checks a fingerprint of its own structures.
- It loads after the boot has finished. After two crashes in a row it stays off
  until you tap Action.
- It is still code running in the kernel: a bug can crash the phone.

It hides mounts, not every trace of root. It cannot promise that an app will not detect
root or ban an account.

[How it works](docs/how-it-works.md) covers the details and how to build it.

## License

GPL-3.0-or-later, except `kernel/trim.py` and the kernel modules, which derive from
[KernelSU Next](https://github.com/KernelSU-Next/KernelSU-Next)'s `kernel/susfs` and are
GPL-2.0-only. SUSFS is by [simonpunk](https://gitlab.com/simonpunk/susfs4ksu).
