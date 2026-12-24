#!/system/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
MODDIR=${0%/*}
# shellcheck source=module/lib.sh
. "$MODDIR/lib.sh"
mkdir -p "$STATE/kernels"
rm -rf "$STATE/umount.list" "$STATE/mode" "$STATE"/kernels/tmp.*
ksud feature set kernel_umount 1 > /dev/null 2>&1

until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 2; done
umount_layer
krel=$(uname -r)

if [ ! -d "$SYSMOD" ] && hide; then
  echo builtin > "$STATE/mode"
  log "hidden by the SUSFS built into $krel"
  describe "✅ Root mounts hidden from apps (SUSFS in the kernel)"
  exit 0
fi
if ! file_for "$krel" > /dev/null; then
  echo umount > "$STATE/mode"
  log "no SUSFS for $krel: only patched apps are unmounted"
  describe "⚠️ Partial: patched apps are unmounted, other root mounts stay visible (no SUSFS for this kernel)"
  while :; do sleep 600; umount_layer; done
fi

active=0 tick=0
while :; do
  # Every 10 minutes for the first hour, then once an hour.
  if [ $active = 0 ] && { [ $tick -lt 6 ] || [ $((tick % 6)) = 0 ]; }; then
    fetch "$krel"
    case $? in
      0)
        load "$krel"
        case $? in
          0)
            if hide; then
              active=1
              echo lkm > "$STATE/mode"
              log "hidden by the module for $krel"
              describe "✅ Root mounts hidden from apps (SUSFS module for $krel)"
              sleep "$SETTLE" # still alive after this: the module is good
              rm -f "$STATE/tries"
            fi ;;
          3) describe "⛔ SUSFS off: the phone went down twice after loading it. Tap Action to try again" ;;
          *) describe "⚠️ Partial: the kernel refused the SUSFS module. Tap Action for details" ;;
        esac ;;
      2) describe "⏳ Partial: waiting for the SUSFS module for $krel. It downloads by itself" ;;
      *) describe "⏳ Partial: could not download the SUSFS module for $krel. It tries again by itself" ;;
    esac
  fi
  # An OTA is waiting for the reboot: get its module now.
  if next=$(next_release); then
    fetch "$next"
    prune "$next"
  else
    prune
  fi
  umount_layer
  tick=$((tick + 1))
  sleep 600
done
