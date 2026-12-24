# SPDX-License-Identifier: GPL-2.0-only
"""Cut KernelSU Next's SUSFS LKM down to mount hiding, and fix it for bind mounts.  usage: trim.py BUILD_DIR

Every replacement must match exactly once, so an upstream change stops the build
instead of producing a half-patched module."""
import pathlib, re, sys
d = pathlib.Path(sys.argv[1])
def sub(f, *pairs):
    p = d / f; s = p.read_text()
    for a, b in pairs:
        assert s.count(a) == 1, (f, s.count(a), a[:60])
        s = s.replace(a, b)
    p.write_text(s)

# 1. The guard's table takes the address of functions this kernel has inlined.
sub("imports_guard.c", ("    IMP(_raw_spin_lock),\n    IMP(_raw_spin_lock_irqsave),\n    IMP(_raw_spin_unlock),\n    IMP(_raw_spin_unlock_irqrestore),\n",
    "#ifndef CONFIG_INLINE_SPIN_LOCK\n    IMP(_raw_spin_lock),\n    IMP(_raw_spin_lock_irqsave),\n    IMP(_raw_spin_unlock),\n    IMP(_raw_spin_unlock_irqrestore),\n#endif\n"))

# 2. Only the layers mount hiding needs.
p = d / "susfs_main.c"; s = p.read_text()
keep = ("ksu_umount_gate", "sus_mount", "supercall")
s, n = re.subn(r'^    \{ "(\w+)",.*\},\n', lambda m: m[0] if m[1] in keep else "", s, flags=re.M)
assert n == 14, n
assert s.count("    susfs_self_hide_nodes();\n") == 1
s = s.replace("    susfs_self_hide_nodes();\n", "").replace("static void susfs_self_hide_nodes(void)", "static void __maybe_unused susfs_self_hide_nodes(void)")
s = s.replace("bool susfs_expose_proc = true;", "bool susfs_expose_proc = false;")
p.write_text(s)

# 3. Answer only the commands that still have something behind them.
p = d / "susfs_supercall.c"; s = p.read_text()
a = s.index("static bool susfs_cmd_handled"); b = s.index("default:", a); body = s[a:b]
for c in re.findall(r"\tcase (CMD_\w+):\n", body):
    if c not in ("CMD_SUSFS_SHOW_VERSION", "CMD_SUSFS_SHOW_VARIANT", "CMD_SUSFS_SHOW_ENABLED_FEATURES", "CMD_SUSFS_HIDE_SUS_MNTS_FOR_NON_SU_PROCS"):
        body = body.replace(f"\tcase {c}:\n", "")
s = s[:a] + body + s[b:]
# The root manager shows SUSFS only if this list is not empty. List what is left.
s, n = re.subn(r'^\t\{ "CONFIG_KSU_SUSFS_(\w+)\\n",.*\},\n', lambda m: m[0] if m[1] == "SUS_MOUNT" else "", s, flags=re.M)
assert n == 9, n
p.write_text(s)

# 4. Mount recognition.
sub("sus_mount.c",
    ("#define SUS_MOUNT_ID_BATCH 8\n", "#define SUS_MOUNT_ID_BATCH 64\n"),
    ("#define SUS_MOUNT_IDMAP_MAX 64\n", "#define SUS_MOUNT_IDMAP_MAX 512\n"),
    # Every app start adds the IDs of its own copy of the mounts: drop the oldest when full.
    ("        if (n_idmap >= SUS_MOUNT_IDMAP_MAX)\n            goto out;\n        slot = n_idmap++;\n",
     "        static int next_victim;\n\n        if (n_idmap >= SUS_MOUNT_IDMAP_MAX) {\n            slot = next_victim;\n"
     "            next_victim = (next_victim + 1) % SUS_MOUNT_IDMAP_MAX;\n        } else {\n            slot = n_idmap++;\n        }\n"),
    ("#define SUS_MOUNT_IDENT_MAX 32\n", "#define SUS_MOUNT_IDENT_MAX 128\n"),
    # A bind mount's source is the whole disk (/dev/block/dm-55 is all of /data):
    # match by source only when the source itself is one of ours.
    ("e->devname_is_path = devname && devname[0] == '/';", "e->devname_is_path = devname && devname[0] == '/' && sus_mount_path_is_ours(devname);"),
    ("static bool sus_mount_should_record(struct mount *r, char *buf, int buflen, char **why)\n{\n    struct path p;\n    char *dp;\n",
     "static bool sus_mount_root_is_ours(struct mount *r, char *buf, int buflen)\n{\n"
     "    /* A file or folder of /data/adb mounted somewhere else: only the root dentry says so. */\n"
     "    char *rp;\n\n    if (!r->mnt.mnt_root || !r->mnt.mnt_sb || strcmp(r->mnt.mnt_sb->s_type->name, \"f2fs\"))\n        return false;\n"
     "    rp = dentry_path_raw(r->mnt.mnt_root, buf, buflen);\n    return !IS_ERR_OR_NULL(rp) && !strncmp(rp, \"/adb/\", 5);\n}\n\n"
     "static bool sus_mount_should_record(struct mount *r, char *buf, int buflen, char **why)\n{\n    struct path p;\n    char *dp;\n\n"
     "    if (sus_mount_root_is_ours(r, buf, buflen)) {\n        *why = \"root under /data/adb\";\n        return true;\n    }\n"),
    ("        if (sus_mount_path_is_ours(r->mnt_devname)) {\n            n_devname++;\n            shown = r->mnt_devname;\n        } else {",
     "        if (sus_mount_path_is_ours(r->mnt_devname)) {\n            n_devname++;\n            shown = r->mnt_devname;\n"
     "        } else if (sus_mount_root_is_ours(r, buf, PATH_MAX)) {\n            shown = \"root under /data/adb\";\n        } else {"))

# 5. unregister_kprobe() leaves KPROBE_FLAG_DISABLED set and register_kprobe() keeps it, so a
# second enable would arm probes that never fire.
sub("susfs_kprobe.h", ("\tkp->addr = NULL;\n", "\tkp->addr = NULL;\n\tkp->flags = 0;\n"), ("\tkrp->kp.addr = NULL;\n", "\tkrp->kp.addr = NULL;\n\tkrp->kp.flags = 0;\n"))
