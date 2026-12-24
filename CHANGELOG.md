# Changelog

## [v0.2.0] - Unreleased

- KernelSU detaches patched APKs (Morphe) in the apps that have "Umount modules" on.
- SUSFS mount hiding on the OnePlus 12 with YAAP, with a kernel module built for each
  kernel and downloaded by itself, also before the reboot of a system update.
- Uses the SUSFS built into the kernel where there is one.
- The Action button shows what a process without root can see.
- After two crashes in a row the kernel module stays off.
