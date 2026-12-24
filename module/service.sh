#!/system/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
MODDIR=${0%/*}
# shellcheck source=module/lib.sh
. "$MODDIR/lib.sh"
mkdir -p "$STATE/kernels"
chmod -R go= "$STATE" # v0.3.1 and older left it open
rm -rf "$STATE/umount.list" "$STATE"/kernels/tmp.* # the list is from v0.3.2 and older

until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 2; done
krel=$(uname -r)

# The network arrives a while after the boot: look every 15
# seconds during the first 5 minutes, then every 10 minutes.
FAST=20
pause() { if [ $tick -lt $FAST ]; then sleep 15; else sleep 600; fi; }
tick=0
if ! file_for "$krel" > /dev/null; then
  log "$krel is not a YAAP kernel"
  describe "⚠️ Not hidden: this is not a YAAP kernel, so there is no SUSFS module for it"
  exit 0
fi

active=0 again=0 good= # again: the tick for the next try; good: the one that proves the module
later() { again=$((tick + 6)); [ $again -ge $((FAST + 6)) ] || again=$((FAST + 6)); } # in about an hour
while :; do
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
          *) later; describe "⚠️ Not hidden: the kernel refused the SUSFS module. Tap Action for details" ;;
        esac ;;
      2) later; describe "⏳ Not hidden: waiting for the SUSFS module for $krel. It downloads by itself" ;;
      *) describe "⏳ Not hidden: could not download the SUSFS module for $krel. It tries again by itself" ;;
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
