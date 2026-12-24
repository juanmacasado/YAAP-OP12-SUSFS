#!/system/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# shellcheck disable=SC2034,SC2154  # shared with the root manager
SKIPUNZIP=0
[ "$(getprop ro.yaap.device)" = waffle ] || abort "! Only for the OnePlus 12 (waffle) with YAAP"
[ "$KSU" = true ] || abort "! KernelSU Next is needed"
set_perm "$MODPATH/bin/susfsctl" 0 0 0755
ui_print "- Patched apps (Morphe) need 'Umount modules' OFF in their KernelSU profile."
ui_print "- Apps that must not see root need it ON, which is the default."
ui_print "- After the reboot, tap Action to see the status."
