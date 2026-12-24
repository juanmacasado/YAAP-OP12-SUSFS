# How it works

## Unmount layer

At boot `service.sh` turns on KernelSU's `kernel_umount` feature and registers every
mount whose source is under `/data/adb` and whose target is under `/data/app`.
KernelSU detaches them when it starts an app that has "Umount modules" on. The list
is checked again every ten minutes, because an app update changes the path. Module
overlays on system folders are left alone: detaching them could break the app.

## SUSFS layer

`susfsctl hide 1` makes SUSFS's `HIDE_SUS_MNTS_FOR_NON_SU_PROCS` call. If the kernel
answers, nothing else is needed. On the OnePlus 12 with YAAP the module loads SUSFS first.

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
- Turning hiding off and on again works. `unregister_kprobe()` leaves the probe
  flagged as disabled and upstream registers it again that way.

## Matching module and kernel

`ksud insmod` rewrites the version mark of a module that does not match, so the kernel
would accept one built for something else. These checks replace it:

1. The file name has the kernel commit from `uname -r`, and the file must contain that
   exact release.
2. The build computes the `module_layout` CRC from the same source. The kernel compares
   it with its own and refuses the module if a structure it covers differs.

The first build was also compared with the phone's own type information
(`/sys/kernel/btf/vmlinux`): 348 structures, all identical.

## Build

```sh
python3 scripts/build.py              # the ZIP, in dist/ (clang and lld)
sh tests/run.sh                       # tests with fake phone commands
sh kernel/build.sh waffle 347fe1bc    # one kernel module, in dist/kernels/
```

To support another phone, add `kernel/NAME.conf`, the device in `target()` in
`module/lib.sh`, and the name in `.github/workflows/kernels.yml`.
