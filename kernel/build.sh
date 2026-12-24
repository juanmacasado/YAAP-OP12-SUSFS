#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Build the SUSFS module for one exact kernel commit.
#   kernel/build.sh TARGET COMMIT     e.g. kernel/build.sh waffle 347fe1bc
# Result: dist/kernels/TARGET-HASH-rREVISION.ko and its .sha256
# Needs git, gh, make, clang/lld (LLVM=1, or LLVM=-22 for clang-22), bc, bison,
# flex, python3, pahole and the libelf and openssl headers.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
TARGET=$1 COMMIT=$2
# shellcheck source=kernel/waffle.conf
. "$HERE/$TARGET.conf"
KSUN_REPO=https://github.com/KernelSU-Next/KernelSU-Next
KSUN_COMMIT=4c706b5938665866ebe16944a481a7b91e3396af # v3.4.2
WORK=${WORK:-$HERE/../work}
LLVM=${LLVM:-1}
DIST=$HERE/../dist/kernels
mkdir -p "$WORK" "$DIST"
WORK=$(cd "$WORK" && pwd) DIST=$(cd "$DIST" && pwd)

SHA=$(gh api "repos/$KERNEL_REPO/commits/$COMMIT" --jq .sha)
DATE=$(gh api "repos/$KERNEL_REPO/commits/$SHA" --jq .commit.committer.date)

# checkout DIR URL SHA [extra fetch options]
checkout() {
  dir=$1 url=$2 sha=$3; shift 3
  [ -d "$dir/.git" ] || { git init -q "$dir"; git -C "$dir" remote add origin "$url"; }
  [ "$(git -C "$dir" rev-parse -q --verify HEAD || true)" = "$sha" ] && return
  git -C "$dir" fetch -q --depth 1 "$@" origin "$sha"
  git -C "$dir" -c advice.detachedHead=false checkout -q --force FETCH_HEAD
}
checkout "$WORK/kernel" "https://github.com/$KERNEL_REPO" "$SHA"
checkout "$WORK/ksunext" "$KSUN_REPO" "$KSUN_COMMIT"
MSHA=$(gh api "repos/$MODULES_REPO/commits?sha=$MODULES_BRANCH&until=$DATE&per_page=1" --jq '.[0].sha')
if [ ! -d "$WORK/sm8650-modules/.git" ]; then
  git init -q "$WORK/sm8650-modules"
  git -C "$WORK/sm8650-modules" remote add origin "https://github.com/$MODULES_REPO"
  git -C "$WORK/sm8650-modules" config remote.origin.promisor true
  git -C "$WORK/sm8650-modules" config remote.origin.partialclonefilter blob:none
  # shellcheck disable=SC2086  # a list
  git -C "$WORK/sm8650-modules" sparse-checkout set $MODULES_PATHS
fi
checkout "$WORK/sm8650-modules" "https://github.com/$MODULES_REPO" "$MSHA" --filter=blob:none

OUT=$WORK/out SRC=$WORK/susfs
rm -rf "${WORK:?}/out" "${WORK:?}/susfs"
mkdir -p "$OUT"
kmake() { make -C "$WORK/kernel" O="$OUT" ARCH=arm64 LLVM="$LLVM" LLVM_IAS=1 -j"$(nproc)" "$@"; }
run() { # run NAME ARGS: quiet unless it fails
  log=$WORK/$1.log; shift
  kmake "$@" > "$log" 2>&1 || { grep -nE 'error:|\*\*\*' "$log" | head -20; tail -5 "$log"; exit 1; }
}
# shellcheck disable=SC2086  # a list
run config $DEFCONFIGS
run prepare modules_prepare
KREL=$(cat "$OUT/include/config/kernel.release")
case $KREL in *-@"$(echo "$SHA" | cut -c1-8)") ;; *) echo "unexpected kernel release: $KREL"; exit 1 ;; esac

# The kernel refuses a module whose module_layout CRC differs from its own. The
# CRC covers struct module and everything it reaches, so computing it here from
# the same source makes the phone check our configuration against its kernel.
run version kernel/module/version.o
CRC=$(sed -n 's/^#SYMVER module_layout //p' "$OUT/kernel/module/.version.o.cmd")
[ -n "$CRC" ] || { echo "no module_layout CRC"; exit 1; }
printf '%s\tmodule_layout\tvmlinux\tEXPORT_SYMBOL\t\n' "$CRC" > "$OUT/Module.symvers"

cp -r "$WORK/ksunext/kernel/susfs" "$SRC"
python3 -I "$HERE/trim.py" "$SRC"
run module M="$SRC" KBUILD_MODPOST_WARN=1 modules

case $LLVM in -*) sfx=$LLVM ;; *) sfx= ;; esac
KO=$DIST/$TARGET-$(echo "$SHA" | cut -c1-8)-r$REVISION.ko
"llvm-strip$sfx" -d -o "$KO" "$SRC/susfs_guard_lkm.ko"
grep -aq "vermagic=$KREL " "$KO"
(cd "$DIST" && sha256sum "$(basename "$KO")" > "$(basename "$KO").sha256")
echo "$KREL module_layout=$CRC $(basename "$KO") $(stat -c %s "$KO") bytes"
