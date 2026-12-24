# How it works

## SUSFS layer

After the boot, `service.sh` loads the module for the running kernel and `susfsctl hide 1`
makes SUSFS's `HIDE_SUS_MNTS_FOR_NON_SU_PROCS` call.

KernelSU Next ships SUSFS as a loadable module, but its generic `android14-6.1` build
does not load on YAAP: this kernel inlines its spinlocks, and the module's import
check looks for the functions. `/proc/config.gz` does not show it, because YAAP puts
Google's stock configuration there.

`kernel/build.sh` builds it from YAAP's source and real configuration, after
`kernel/trim.py` makes these changes:

- Only mount hiding and its control call are kept, 3 of 14 features.
- Mounts are recognised by their root folder. For a file bind-mounted from
  `/data/adb`, upstream looks at the source device, which is all of `/data`; adding its
  target as a prefix would then have hidden `/data` itself.
- The tables hold more than 8 mounts per scan and 32 in total.
- The feature list, which KernelSU Next reads to show SUSFS on its home screen, has only
  what is left.
- Turning hiding off and on again works. `unregister_kprobe()` leaves the probe
  flagged as disabled and upstream registers it again that way.

## Why KernelSU does not unmount anything here

KernelSU can detach mounts in the apps that have "Umount modules" on. Up to v0.3.2 this
module turned that on for the patched APKs. The list is shared by all modules, though, and
detaching a folder such as `/odm/lib64` takes along everything mounted inside it. On a phone
with Hybrid Mount 6.3.0 and NeoZygisk every app, the camera included, ran without those
mounts until the next reboot, even after turning the feature off. Hiding is enough and
breaks nothing.

## Matching module and kernel

`ksud insmod` rewrites the version mark of a module that does not match, so the kernel
would accept one built for something else. These checks replace it:

1. The file name has the kernel commit from `uname -r`, and the file must contain that
   exact release.
2. The build computes the `module_layout` CRC from the same source. The kernel compares
   it with its own and refuses the module if a structure it covers differs.

The first build was also compared with the phone's own type information
(`/sys/kernel/btf/vmlinux`): 348 structures, all identical.

Published files are never replaced. When the module itself changes, `REVISION` goes up in
`kernel/waffle.conf` and `module/lib.sh`, and every kernel gets a new file.

## Build

```sh
python3 scripts/build.py              # the ZIP, in dist/ (clang and lld)
sh tests/run.sh                       # tests with fake phone commands
sh kernel/build.sh waffle 347fe1bc    # one kernel module, in dist/kernels/
```
