#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Tests for module/lib.sh with fake phone commands. Also runs on a phone:
#   adb push module tests /data/local/tmp/hrm/ && adb shell sh /data/local/tmp/hrm/tests/run.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/web" "$T/block" "$T/state/kernels" "$T/mod"
export STATE="$T/state" SYSMOD="$T/sysmod" BLOCK="$T/block" MOUNTINFO="$T/mountinfo" SUSFSCTL="$T/bin/susfsctl" MODDIR="$T/mod" URL=http://x T
SH=$(command -v sh)
fake() { { echo "#!$SH"; cat; } > "$T/bin/$1"; chmod 755 "$T/bin/$1"; }
fake getprop << 'X'
cat "$T/prop.$1" 2> /dev/null
X
fake uname << 'X'
cat "$T/krel"
X
fake susfsctl << 'X'
exit "$(cat "$T/susfs_rc")"
X
fake sync < /dev/null
fake ksud << 'X'
echo "$*" >> "$T/ksud.log"
case $1 in kernel) [ ! -f "$T/umount_error" ] || { cat "$T/umount_error"; exit 1; } ;; insmod) [ -f "$T/refuse" ] && exit 1; mkdir "$SYSMOD" ;; esac
X
fake curl << 'X'
w=; while [ $# -gt 0 ]; do case $1 in -w) w=1; shift ;; -o) out=$2; shift ;; http*) f=$T/web/${1##*/} ;; esac; shift; done
if [ -f "$T/offline" ]; then [ -z "$w" ] || printf 000; exit 6; fi
if [ -f "$f" ]; then cp "$f" "$out"; c=200; else echo missing > "$out"; c=404; fi; [ -z "$w" ] || printf $c
X
PATH=$T/bin:$PATH
. "$ROOT/module/lib.sh"

fails=0 count=0
check() { # check NAME EXPECTED ACTUAL
  count=$((count + 1))
  [ "$2" = "$3" ] || { fails=$((fails + 1)); echo "FAIL $1: expected '$2', got '$3'"; }
}
rc() { "$@" > /dev/null 2>&1; echo $?; }
publish() { # publish RELEASE
  n=waffle-${1##*-@}-r2.ko
  printf 'ELF\0vermagic=%s SMP preempt\0' "$1" > "$T/web/$n"
  (cd "$T/web" && sha256sum "$n" > "$n.sha256")
}
reset() { rm -rf "$STATE" "$SYSMOD" "$T"/web/* "$T/ksud.log" "$T/refuse" "$T/offline"; mkdir -p "$STATE/kernels"; }
A=6.1.192-@347fe1bc B=6.1.195-@1b9cccc6
echo "$A" > "$T/krel"; echo 0 > "$T/susfs_rc"

check "file name" "$STATE/kernels/waffle-347fe1bc-r2.ko" "$(file_for $A)"
check "release without a hash" 1 "$(rc file_for 7.3.11-infinity)"
check "release with a bad hash" 1 "$(rc file_for '6.1.1-@../../x')"

if [ -f "$ROOT/kernel/waffle.conf" ]; then # not on the phone
  check "same revision here and there" "$REVISION" "$(sed -n 's/^REVISION=//p' "$ROOT/kernel/waffle.conf")"
fi

reset; check "not published" 2 "$(rc fetch $A)"
check "nothing left behind" "" "$(ls "$STATE/kernels")"
touch "$T/offline"; check "offline" 1 "$(rc fetch $A)"; rm "$T/offline"
publish $A; check "download" 0 "$(rc fetch $A)"; check "stored" waffle-347fe1bc-r2.ko "$(ls "$STATE/kernels")"
reset; publish $A; echo tampered >> "$T/web/waffle-347fe1bc-r2.ko"; check "bad checksum" 1 "$(rc fetch $A)"
check "bad file dropped" "" "$(ls "$STATE/kernels")"
reset; publish $B; mv "$T/web/waffle-1b9cccc6-r2.ko" "$T/web/waffle-347fe1bc-r2.ko"
(cd "$T/web" && sha256sum waffle-347fe1bc-r2.ko > waffle-347fe1bc-r2.ko.sha256); check "module of another kernel" 1 "$(rc fetch $A)"

reset; check "load without file" 1 "$(rc load $A)"; check "ksud not called" "" "$(cat "$T/ksud.log" 2> /dev/null)"
publish $A; publish $B; fetch $A; fetch $B
check "load for a kernel that is not running" 1 "$(rc load $B)"; check "still not called" "" "$(cat "$T/ksud.log" 2> /dev/null)"
check "load" 0 "$(rc load $A)"; check "one insmod" 1 "$(grep -c insmod "$T/ksud.log")"
check "already loaded" 0 "$(rc load $A)"; check "no second insmod" 1 "$(grep -c insmod "$T/ksud.log")"
rmdir "$SYSMOD"; check "after one crash" 0 "$(rc load $A)"
rmdir "$SYSMOD"; check "after two crashes" 3 "$(rc load $A)"; check "blocked: no insmod" 2 "$(grep -c insmod "$T/ksud.log")"
echo "$B" > "$T/krel"; check "a new kernel is not blocked" 0 "$(rc load $B)"; echo "$A" > "$T/krel"
rmdir "$SYSMOD"; rm "$STATE/tries"; touch "$T/refuse"
check "refused by the kernel" 1 "$(rc load $A)"; check "a refusal is not a crash" 1 "$(rc blocked $A)"

prune $B; check "prune keeps both" 2 "$(find "$STATE/kernels" -name '*.ko' | wc -l | tr -d ' ')"
cp "$STATE/kernels/waffle-347fe1bc-r2.ko" "$STATE/kernels/waffle-347fe1bc.ko" # an older revision
prune; check "prune keeps the running one" waffle-347fe1bc-r2.ko "$(ls "$STATE/kernels")"

printf 'junk\0Linux version %s (build@host)\0Linux version %%s\0' "$B" > "$T/block/boot_a"
echo _b > "$T/prop.ro.boot.slot_suffix"
check "no update waiting" 1 "$(rc next_release)"
echo abc > "$T/prop.ota.other.vbmeta_digest"; check "kernel of the waiting update" "$B" "$(next_release)"

reset; cat > "$MOUNTINFO" << 'X'
1 0 254:55 / /data rw - f2fs /dev/block/dm-55 rw
2 1 254:55 /adb/rvhc/yt.apk /data/app/~~a==/com.google.android.youtube-b==/base.apk rw - f2fs /dev/block/dm-55 rw
3 1 254:55 /adb/opcamera/x.so /odm/lib64/x.so rw - f2fs /dev/block/dm-55 rw
4 1 254:55 /app/x /data/app/y rw - f2fs /dev/block/dm-55 rw
X
umount_layer; umount_layer
check "only patched apps are unmounted, once" "kernel umount add -f 2 /data/app/~~a==/com.google.android.youtube-b==/base.apk" "$(cat "$T/ksud.log")"

# service.sh from start to end. The fake sleep moves the world on and stops the service.
fake sleep << 'X'
echo "$1" >> "$T/sleeps"
n=$(wc -l < "$T/sleeps")
[ "$n" -ne 2 ] || rm -f "$T/offline"
[ "$n" -ne 3 ] || echo "5 1 254:55 /adb/rvhc/late.apk /data/app/~~c==/late.app-d==/base.apk rw - f2fs /dev/block/dm-55 rw" >> "$MOUNTINFO"
[ "$n" -lt "$(cat "$T/stop")" ] || kill "$PPID"
X
service() { rm -f "$T/sleeps"; echo "$1" > "$T/stop"; cp "$ROOT/module/lib.sh" "$ROOT/module/service.sh" "$ROOT/module/module.prop" "$T/mod/"; "$SH" "$T/mod/service.sh" 2> /dev/null; }
fake susfsctl << 'X'
[ -d "$SYSMOD" ] || exit 2
X
echo 1 > "$T/prop.sys.boot_completed"; rm -f "$T/prop.ota.other.vbmeta_digest"
reset; chmod -R a+rwX "$STATE"; publish $A; touch "$T/offline"; service 5
check "service: a crash in the first minute would count" "$A 1" "$(cat "$STATE/tries")"
reset; publish $A; service 4
check "service: late mounts do not wait for that minute" 1 "$(grep -c late.app "$STATE/umount.list")"
reset; chmod -R a+rwX "$STATE"; publish $A; touch "$T/offline"; service 8
check "service: loads once the network is there" 1 "$(grep -c "Root mounts hidden" "$T/mod/module.prop")"
check "service: only root can touch the stored files" "" "$(find "$STATE" -perm /077)"
check "service: short waits at first" 15 "$(head -n 1 "$T/sleeps")"
check "service: a late mount is unmounted too" 1 "$(grep -c late.app "$STATE/umount.list")"
check "service: the module counts as good" "" "$(cat "$STATE/tries" 2> /dev/null)"
reset; service 24
check "service: long waits after 5 minutes" "15 600" "$(sort -un "$T/sleeps" | tr '\n' ' ' | sed 's/ $//')"
check "service: says what it waits for" 1 "$(grep -c 'waiting for the SUSFS module' "$T/mod/module.prop")"
echo 6.1.192-custom > "$T/krel"; reset; service 3
check "service: not a YAAP kernel" 1 "$(grep -c 'not a YAAP kernel' "$T/mod/module.prop")"
check "service: patched apps are still unmounted" 1 "$(grep -c late.app "$STATE/umount.list")"
echo "$A" > "$T/krel"

reset; echo "Error: ksuctl failed: File exists (os error 17)" > "$T/umount_error"; umount_layer
check "already in KernelSU's list counts" 2 "$(wc -l < "$STATE/umount.list" | tr -d ' ')"
reset; echo "Error: not supported" > "$T/umount_error"; umount_layer
check "a real error does not" 0 "$(wc -l < "$STATE/umount.list" | tr -d ' ')"; rm "$T/umount_error"

printf 'id=x\ndescription=old\nversion=1\n' > "$MODDIR/module.prop"; describe "✅ new (a/b)"
check "description" "id=x description=✅ new (a/b) version=1" "$(tr '\n' ' ' < "$MODDIR/module.prop" | sed 's/ $//')"

echo "$((count - fails))/$count passed"
[ $fails = 0 ]
