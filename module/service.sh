#!/system/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
MODDIR=${0%/*}
# shellcheck source=module/lib.sh
. "$MODDIR/lib.sh"
mkdir -p "$STATE/kernels"
chmod -R go= "$STATE" # v0.3.1 and older left it open
rm -rf "$STATE/umount.list" "$STATE"/kernels/tmp.*
ksud feature set kernel_umount 1 > /dev/null 2>&1

until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 2; done
krel=$(uname -r)

# The network and some patched apps arrive a while after the boot: look every 15
# seconds during the first 5 minutes, then every 10 minutes.
FAST=20
pause() { if [ $tick -lt $FAST ]; then sleep 15; else sleep 600; fi; }
tick=0
if ! file_for "$krel" > /dev/null; then
  log "$krel is not a YAAP kernel: only patched apps are unmounted"
  describe "⚠️ Partial: this is not a YAAP kernel, so there is no SUSFS module for it"
  while :; do umount_layer; pause; tick=$((tick + 1)); done
fi

active=0 again=0 good= # again: the tick for the next try; good: the one that proves the module
later() { again=$((tick + 6)); [ $again -ge $((FAST + 6)) ] || again=$((FAST + 6)); } # in about an hour
while :; do
  umount_layer
  # Still alive a minute after the load: it was not a crash.
  if [ -n "$good" ] && [ $tick -ge "$good" ]; then rm -f "$STATE/tries"; good=; fi
  if [ $active = 0 ] && [ $tick -ge $again ]; then
    fetch "$krel"
    case $? in
      0)
        load "$krel"
        case $? in
          0)
            if hide; then
              active=1
              log "hidden by the module for $krel"
              describe "✅ Root mounts hidden from apps (SUSFS module for $krel)"
              good=$((tick + 4))
            fi ;;
          3) later; describe "⛔ SUSFS off: the phone went down twice after loading it. Tap Action to try again" ;;
          *) later; describe "⚠️ Partial: the kernel refused the SUSFS module. Tap Action for details" ;;
        esac ;;
      2) later; describe "⏳ Partial: waiting for the SUSFS module for $krel. It downloads by itself" ;;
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
  pause
  tick=$((tick + 1))
done
