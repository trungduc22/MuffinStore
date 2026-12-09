#!/usr/bin/env python3
"""Mach-O verifier and rootful .deb / .tipa packager for MuffinStore++."""

from __future__ import annotations

import argparse
import io
import struct
import tarfile
import time
import zipfile
from pathlib import Path


def inspect_macho(path: Path) -> dict:
    data = path.read_bytes()
    magic = struct.unpack_from("<I", data, 0)[0]
    if magic != 0xFEEDFACF:
        raise AssertionError(f"Expected 64-bit little-endian Mach-O in {path}, got {hex(magic)}")
    cputype, _, _, ncmds = struct.unpack_from("<IIII", data, 4)
    if cputype != 0x0100000C:
        raise AssertionError(f"Expected arm64 cputype 0x0100000C in {path}, got {hex(cputype)}")

    off = 32
    minos = None
    sdk = None
    link_fmt = None
    has_chained = False
    has_exports_trie = False
    signed = False

    def fmt_ver(v: int) -> str:
        return f"{v >> 16}.{(v >> 8) & 0xFF}.{v & 0xFF}"

    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack_from("<II", data, off)
        if cmd == 0x25:  # LC_VERSION_MIN_IPHONEOS
            v, s = struct.unpack_from("<II", data, off + 8)
            minos, sdk = fmt_ver(v), fmt_ver(s)
            link_fmt = "LC_VERSION_MIN_IPHONEOS"
        elif cmd == 0x32:  # LC_BUILD_VERSION
            _, m, s, _ = struct.unpack_from("<IIII", data, off + 8)
            minos, sdk = fmt_ver(m), fmt_ver(s)
            link_fmt = "LC_BUILD_VERSION"
        elif cmd == 0x1D:  # LC_CODE_SIGNATURE
            signed = True
        elif cmd == 0x80000034:  # LC_DYLD_CHAINED_FIXUPS
            has_chained = True
        elif cmd == 0x80000033:  # LC_DYLD_EXPORTS_TRIE
            has_exports_trie = True
        off += cmdsize

    return {
        "minos": minos,
        "sdk": sdk,
        "link_fmt": link_fmt,
        "has_chained": has_chained,
        "has_exports_trie": has_exports_trie,
        "signed": signed,
    }


def _ar_member(name: str, payload: bytes) -> bytes:
    header = f"{name:<16}{int(time.time()):<12}0     0     100644  {len(payload):<10}`\n".encode("ascii")
    out = header + payload
    if len(out) % 2 == 1:
        out += b"\n"
    return out


def _build_tar_gz(files: list[tuple[str, bytes, int]], dirs: list[str]) -> bytes:
    buf = io.BytesIO()
    now = int(time.time())
    with tarfile.open(fileobj=buf, mode="w:gz") as tf:
        for d in dirs:
            ti = tarfile.TarInfo(d)
            ti.type = tarfile.DIRTYPE
            ti.mode = 0o755
            ti.mtime = now
            tf.addfile(ti)
        for arcname, payload, mode in files:
            ti = tarfile.TarInfo(arcname)
            ti.size = len(payload)
            ti.mode = mode
            ti.mtime = now
            tf.addfile(ti, io.BytesIO(payload))
    return buf.getvalue()


def build_deb(out_deb: Path, control_text: str, app_dir: Path) -> None:
    files: list[tuple[str, bytes, int]] = []
    dirs = [".", "./Applications", f"./Applications/{app_dir.name}"]

    total_kb = 0
    for item in sorted(app_dir.rglob("*")):
        rel = item.relative_to(app_dir).as_posix()
        arc = f"./Applications/{app_dir.name}/{rel}"
        if item.is_dir():
            dirs.append(arc)
        else:
            raw = item.read_bytes()
            total_kb += (len(raw) + 1023) // 1024
            mode = 0o755 if item.name == "MuffinStore" else 0o644
            files.append((arc, raw, mode))

    lines = [line for line in control_text.splitlines() if not line.startswith("Installed-Size:")]
    lines.append(f"Installed-Size: {max(1, total_kb)}")
    final_control = ("\n".join(lines) + "\n").encode("utf-8")

    postinst = (
        "#!/bin/sh\n"
        'export PATH="/usr/sbin:/usr/bin:/sbin:/bin:$PATH"\n'
        "chmod 0755 /Applications/MuffinStore.app/MuffinStore 2>/dev/null || true\n"
        "uicache -p /Applications/MuffinStore.app 2>/dev/null || uicache 2>/dev/null || true\n"
    ).encode("utf-8")

    postrm = (
        "#!/bin/sh\n"
        'export PATH="/usr/sbin:/usr/bin:/sbin:/bin:$PATH"\n'
        "uicache -u /Applications/MuffinStore.app 2>/dev/null || uicache 2>/dev/null || true\n"
    ).encode("utf-8")

    control_tgz = _build_tar_gz(
        [
            ("./control", final_control, 0o644),
            ("./postinst", postinst, 0o755),
            ("./postrm", postrm, 0o755),
        ],
        ["."],
    )
    data_tgz = _build_tar_gz(files, dirs)

    deb_bytes = (
        b"!<arch>\n"
        + _ar_member("debian-binary", b"2.0\n")
        + _ar_member("control.tar.gz", control_tgz)
        + _ar_member("data.tar.gz", data_tgz)
    )
    out_deb.parent.mkdir(parents=True, exist_ok=True)
    out_deb.write_bytes(deb_bytes)
    print(f"Built {out_deb} ({len(deb_bytes)} bytes)")


def build_tipa(out_tipa: Path, app_dir: Path) -> None:
    out_tipa.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(out_tipa, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        for item in sorted(app_dir.rglob("*")):
            if item.is_file():
                rel = item.relative_to(app_dir).as_posix()
                arc = f"Payload/{app_dir.name}/{rel}"
                zi = zipfile.ZipInfo(arc)
                perms = 0o100755 if item.name == "MuffinStore" else 0o100644
                zi.external_attr = perms << 16
                zf.writestr(zi, item.read_bytes())
    print(f"Built {out_tipa} ({out_tipa.stat().st_size} bytes)")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--app-dir", required=True)
    parser.add_argument("--control", required=True)
    parser.add_argument("--out-dir", required=True)
    parser.add_argument("--version", required=True)
    args = parser.parse_args()

    app_dir = Path(args.app_dir)
    main_bin = app_dir / "MuffinStore"
    if not main_bin.exists():
        raise FileNotFoundError(f"Missing binary: {main_bin}")

    info = inspect_macho(main_bin)
    print(f"Mach-O MuffinStore: {info}")
    if info["minos"] != "10.0.0":
        raise AssertionError(f"Expected minos 10.0.0 on {main_bin}, got {info['minos']}")
    if info["has_chained"] or info["has_exports_trie"]:
        raise AssertionError(f"Unsupported iOS 15+ dyld fixups in {main_bin}: {info}")
    if not info["signed"]:
        raise AssertionError(f"Binary {main_bin} is not signed")

    control_text = Path(args.control).read_text(encoding="utf-8")
    out_dir = Path(args.out_dir)
    build_deb(out_dir / f"MuffinStore-{args.version}-rootful.deb", control_text, app_dir)
    build_tipa(out_dir / f"MuffinStore-{args.version}.tipa", app_dir)


if __name__ == "__main__":
    main()
