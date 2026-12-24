#!/system/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
MODDIR=${MODDIR:-${0%/*}}
# shellcheck source=module/lib.sh
. "$MODDIR/lib.sh"
mkdir -p "$STATE/kernels"
krel=$(uname -r)
echo "Hide Root Mounts - $krel"
echo
if [ "$(cat "$STATE/mode" 2> /dev/null)" != builtin ] && file_for "$krel" > /dev/null; then
  if blocked "$krel"; then
    rm -f "$STATE/tries"
    echo "  [..]   SUSFS was off after two crashes: trying once more"
  fi
  fetch "$krel"
  case $? in
    0)
      if load "$krel" && hide; then
        echo lkm > "$STATE/mode"
        echo "  [OK]   SUSFS module for this kernel is active"
        describe "✅ Root mounts hidden from apps (SUSFS module for $krel)"
        (sleep "$SETTLE"; rm -f "$STATE/tries") > /dev/null 2>&1 &
      else
        echo "  [--]   the kernel refused the SUSFS module (see $STATE/log)"
      fi ;;
    2) echo "  [--]   the SUSFS module for this kernel is not published yet" ;;
    *) echo "  [--]   could not download the SUSFS module" ;;
  esac
fi
umount_layer
echo "  [OK]   $(wc -l < "$STATE/umount.list" | tr -d ' ') patched apps are unmounted in the others"

# What a process without root reads right now.
seen=$(runcon u:r:shell:s0 /system/bin/sh -c 'cat /proc/self/mountinfo' 2> /dev/null)
if [ -n "$seen" ]; then
  n=$(echo "$seen" | grep -cE "$ROOT_MOUNT")
  if [ "$n" = 0 ]; then
    echo "  [OK]   without root: 0 of $(grep -cE "$ROOT_MOUNT" "$MOUNTINFO") root mounts visible"
  else
    echo "  [--]   without root: $n root mounts visible"
  fi
else
  echo "  [??]   could not check what apps see"
fi

app_mounts | while read -r path; do # /data/app/~~x==/PACKAGE-y==/base.apk
  dir=${path%/*} dir=${dir##*/} pkg=${dir%%-*}
  ksud profile get "$pkg" 2> /dev/null | tr -d ' \n' | grep -q '"umount_modules":true' &&
    echo "  [!!]   $pkg: turn 'Umount modules' OFF in its profile, or it opens without its patches"
done

echo
if next=$(next_release); then
  echo "An update is waiting for the reboot: $next"
  fetch "$next"
  case $? in
    0) echo "  [OK]   its SUSFS module is ready. Patch KernelSU into the update and reboot" ;;
    2) echo "  [--]   its SUSFS module is not published yet: it will download after the reboot" ;;
    *) echo "  [--]   could not download its SUSFS module: it will be tried again" ;;
  esac
else
  echo "No system update waiting for a reboot."
fi
