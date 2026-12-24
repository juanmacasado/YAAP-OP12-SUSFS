# Changelog

## [v0.3.3] - 2026-12-24

- Fixed: v0.3.0 to v0.3.2 turned on KernelSU's own unmounting at every boot, against the
  saved setting. KernelSU then also detached the system folders other modules had listed
  (Hybrid Mount 6.3.0 lists `/odm/lib64` and more), and a ported camera app opened with a
  black preview. SUSFS hides the mounts without it, so that layer is gone and KernelSU's
  setting is left alone.

## [v0.3.2] - 2026-12-24

- Only root can write to the module's data folder. `/data/adb` already kept others out.
- Patched apps mounted after the boot are detached in other apps within 15 seconds, also
  right after SUSFS starts.

## [v0.3.1] - Not released

- KernelSU Next shows SUSFS on its home screen: the kernel module answers the question
  the manager asks, and lists only what it has (mount hiding).
- Installing or updating downloads the kernel module right away, ready for the reboot.

## [v0.3.0] - 2026-12-24

First version, for the OnePlus 12 (waffle) with YAAP.

- SUSFS mount hiding with a kernel module built for each YAAP kernel. The phone
  downloads the one it needs by itself, also before the reboot of a system update.
- KernelSU detaches patched APKs (Morphe) in the apps that have "Umount modules" on.
- The Action button shows what a process without root can see.
- After two crashes in a row the kernel module stays off.
