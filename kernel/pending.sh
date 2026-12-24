#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Print, as a JSON list, the kernels that need a module: the commits YAAP pushed
# to the branch (the ROM is built from one of them) that have no asset yet.
#   kernel/pending.sh TARGET [HOW_MANY]
# HAVE: names of the assets already published, one per line.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
TARGET=$1 MAX=${2:-4}
# shellcheck source=kernel/waffle.conf
. "$HERE/$TARGET.conf"
gh api "repos/$KERNEL_REPO/activity?ref=refs/heads/$KERNEL_BRANCH&per_page=30" \
  --jq '.[] | select(.activity_type != "branch_deletion") | .after[0:8]' |
  head -n "$MAX" | while read -r h; do
    printf '%s\n' "${HAVE:-}" | grep -qx "$TARGET-$h-r$REVISION.ko" || echo "$h"
  done | python3 -c 'import json, sys; print(json.dumps(sys.stdin.read().split()))'
