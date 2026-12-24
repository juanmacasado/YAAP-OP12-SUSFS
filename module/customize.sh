#!/system/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# shellcheck disable=SC2034,SC2154  # shared with the root manager
SKIPUNZIP=0
[ "$(getprop ro.yaap.device)" = waffle ] || abort "! Only for the OnePlus 12 (waffle) with YAAP"
[ "$KSU" = true ] || abort "! KernelSU Next is needed"
set_perm "$MODPATH/bin/susfsctl" 0 0 0755
# Have the kernel module ready for the reboot. Without a network the service does it later.
# In a subshell: the installer has functions of its own.
# shellcheck source=module/lib.sh
if (MODDIR=$MODPATH && . "$MODPATH/lib.sh" && mkdir -p "$STATE/kernels" && fetch "$(uname -r)"); then
  ui_print "- The SUSFS module for this kernel is ready"
else
  ui_print "- The SUSFS module for this kernel will be downloaded after the reboot"
fi
ui_print "- Patched apps (Morphe) need 'Umount modules' OFF in their KernelSU profile."
ui_print "- Apps that must not see root need it ON, which is the default."
ui_print "- After the reboot, tap Action to see the status."
