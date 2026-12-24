#!/system/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Shared by service.sh and action.sh. The paths can be overridden by the tests.
MODDIR=${MODDIR:-${0%/*}}
umask 077 # what is stored here ends up in the kernel: root only
STATE=${STATE:-/data/adb/yaap_op12_susfs} # outside the module: survives its updates
SYSMOD=${SYSMOD:-/sys/module/susfs_guard_lkm}
BLOCK=${BLOCK:-/dev/block/by-name}
MOUNTINFO=${MOUNTINFO:-/proc/1/mountinfo}
SUSFSCTL=${SUSFSCTL:-$MODDIR/bin/susfsctl}
URL=${URL:-https://github.com/juanmacasado/YAAP-OP12-SUSFS/releases/download/kernels}
SETTLE=${SETTLE:-60}
REVISION=2 # of the kernel modules; must match kernel/waffle.conf
# shellcheck disable=SC2034  # used by action.sh
ROOT_MOUNT='/adb/|/data/adb| KSU | opcamera '
PREFIXES=/data/adb/,KSU,opcamera

log() {
  echo "$(date '+%F %T') $*" >> "$STATE/log"
  [ "$(wc -l < "$STATE/log")" -le 300 ] || { tail -n 200 "$STATE/log" > "$STATE/log.tmp" && mv "$STATE/log.tmp" "$STATE/log"; }
}
describe() { # shown in the root manager's list
  sed "s|^description=.*|description=$1|" "$MODDIR/module.prop" > "$MODDIR/module.prop.tmp" &&
    cat "$MODDIR/module.prop.tmp" > "$MODDIR/module.prop"
  rm -f "$MODDIR/module.prop.tmp"
}

# --- Layer 1: KernelSU detaches the mounts placed over other apps' APKs in every
# app that has "Umount modules" on. It does not depend on the kernel version.
app_mounts() { awk '$4 ~ /^\/adb\// && $5 ~ /^\/data\/app\// { print $5 }' "$MOUNTINFO" | sort -u; }
umount_layer() {
  touch "$STATE/umount.list" # emptied at every boot, like KernelSU's own list
  app_mounts | while read -r path; do
    grep -qxF "$path" "$STATE/umount.list" && continue
    out=$(ksud kernel umount add -f 2 "$path" 2>&1) || case $out in *"File exists"*) ;; *) continue ;; esac
    echo "$path" >> "$STATE/umount.list"
    log "unmounted in other apps: $path"
  done
}

# --- Layer 2: SUSFS. A kernel module only fits the kernel it was built for, and
# ksud rewrites the version mark that would make a wrong one fail, so every step
# here compares the exact release.
file_for() { # file_for RELEASE: "6.1.192-@347fe1bc" -> /…/waffle-347fe1bc-r2.ko
  hash=${1##*-@}
  case $hash in "$1" | *[!0-9a-f]*) return 1 ;; esac
  [ ${#hash} -eq 8 ] && echo "$STATE/kernels/waffle-$hash-r$REVISION.ko"
}
fits() { grep -aqF "vermagic=$2 " "$1"; }
fetch() { # fetch RELEASE: 0 ready, 2 not published yet, 1 any other failure
  ko=$(file_for "$1") || return 1
  [ -f "$ko" ] && return 0
  name=${ko##*/} tmp=$STATE/kernels/tmp.$$
  rm -rf "$tmp" && mkdir -p "$tmp" || return 1
  code=$(curl -sSL --proto '=https' --connect-timeout 15 --max-time 90 -w '%{http_code}' \
    -o "$tmp/$name" "$URL/$name" 2> /dev/null)
  if [ "$code" = 404 ]; then rm -rf "$tmp"; return 2; fi
  if [ "$code" = 200 ] &&
    curl -fsSL --proto '=https' --connect-timeout 15 --max-time 30 -o "$tmp/$name.sha256" "$URL/$name.sha256" 2> /dev/null &&
    (cd "$tmp" && sha256sum -c "$name.sha256" > /dev/null 2>&1) && fits "$tmp/$name" "$1"; then
    mv "$tmp/$name" "$ko" && rm -rf "$tmp" && log "downloaded $name for $1" && return 0
  fi
  rm -rf "$tmp"
  [ "$code" = 000 ] || log "download of $name failed (HTTP $code) or it did not match" # 000: no network yet
  return 1
}
next_release() { # release of the kernel in the other slot, while an OTA waits for the reboot
  [ -n "$(getprop ota.other.vbmeta_digest)" ] || return 1
  case $(getprop ro.boot.slot_suffix) in _a) other=_b ;; _b) other=_a ;; *) return 1 ;; esac
  rel=$(dd if="$BLOCK/boot$other" bs=1048576 2> /dev/null | grep -aom1 'Linux version [^ ]*' | head -n 1)
  [ -n "$rel" ] && echo "${rel#Linux version }"
}
# Two loads in a row that never reached the end mean the module takes this
# kernel down: stop trying until the user taps Action or the kernel changes.
blocked() { [ "$(cat "$STATE/tries" 2> /dev/null)" = "$1 2" ]; }
count_try() {
  case $(cat "$STATE/tries" 2> /dev/null) in "$1 "*) n=2 ;; *) n=1 ;; esac
  echo "$1 $n" > "$STATE/tries"
  sync
}
load() { # load RELEASE
  [ -d "$SYSMOD" ] && return 0
  ko=$(file_for "$1") && [ -f "$ko" ] && [ "$1" = "$(uname -r)" ] && fits "$ko" "$1" || return 1
  blocked "$1" && return 3
  count_try "$1"
  if ksud insmod "$ko" "hide_mounts=$PREFIXES" > /dev/null 2>&1 && [ -d "$SYSMOD" ]; then
    log "loaded ${ko##*/}"
    return 0
  fi
  rm -f "$STATE/tries" # refused, which is harmless: it did not crash
  log "the kernel refused ${ko##*/}"
  return 1
}
hide() { "$SUSFSCTL" hide 1; }
prune() { # keep only this revision's modules for the running and the waiting kernel
  for f in "$STATE"/kernels/*.ko; do
    [ -f "$f" ] || continue
    case $f in *-r$REVISION.ko) ;; *) rm -f "$f"; continue ;; esac
    fits "$f" "$(uname -r)" || { [ -n "${1:-}" ] && fits "$f" "$1"; } || rm -f "$f"
  done
}
