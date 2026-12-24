#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Compile susfsctl and pack module/ into a reproducible ZIP in dist/."""
import hashlib, pathlib, subprocess, zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
MODULE, DIST = ROOT / "module", ROOT / "dist"
(MODULE / "bin").mkdir(exist_ok=True)
subprocess.run(
    ["clang", "--target=aarch64-linux-gnu", "-Os", "-Wall", "-Wextra", "-Werror", "-ffreestanding",
     "-fno-stack-protector", "-fno-builtin", "-nostdlib", "-static", "-fuse-ld=lld", "-Wl,--build-id=none",
     "-Wl,-z,max-page-size=16384", "-s", "-o", MODULE / "bin/susfsctl", ROOT / "src/susfsctl.c"], check=True)
version = dict(l.split("=", 1) for l in (MODULE / "module.prop").read_text().splitlines())["version"]
DIST.mkdir(exist_ok=True)
out = DIST / f"Hide-Root-Mounts-{version}.zip"
files = [(p.relative_to(MODULE).as_posix(), p) for p in MODULE.rglob("*") if p.is_file()] + [("LICENSE", ROOT / "LICENSE")]
with zipfile.ZipFile(out, "w") as z:
    for name, path in sorted(files):
        info = zipfile.ZipInfo(name, (2026, 1, 1, 0, 0, 0))
        info.create_system, info.compress_type = 3, zipfile.ZIP_DEFLATED
        info.external_attr = (0o755 if name.endswith(".sh") or name.startswith("bin/") else 0o644) << 16
        z.writestr(info, path.read_bytes())
digest = hashlib.sha256(out.read_bytes()).hexdigest()
(DIST / f"{out.name}.sha256").write_text(f"{digest}  {out.name}\n")
print(digest, out.name)
