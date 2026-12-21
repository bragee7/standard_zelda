#!/usr/bin/env python3
"""Repackage a signed APK as an unsigned, BLA-admissible APK.

BLA only admits a metadata-free classic ZIP: zero timestamps, no extra fields,
no comments, no data descriptors, no external attributes, no ZIP64, and no
signing structures. This script rewrites every member to that shape, drops v1
signature files, and stores resources.arsc + lib/**/*.so so zipalign can
page-align them.

Usage: python make_unsigned_apk.py <signed.apk> <unsigned.apk> [entry-to-drop ...]
"""
import sys
import zipfile

SIG_SUFFIXES = (".SF", ".RSA", ".DSA", ".EC")
ZERO_TIME = (1980, 0, 0, 0, 0, 0)


def is_top_level_signature(name: str) -> bool:
    prefix = "META-INF/"
    if not name.startswith(prefix):
        return False
    rest = name[len(prefix):]
    if "/" in rest:
        return False
    base = rest.upper()
    return base == "MANIFEST.MF" or base.endswith(SIG_SUFFIXES)


def main(src: str, dst: str, drop=()) -> None:
    drop = set(drop)
    with zipfile.ZipFile(src) as zin:
        all_infos = zin.infolist()
        infos = [
            i for i in all_infos
            if not is_top_level_signature(i.filename) and i.filename not in drop
        ]
        dropped = [i.filename for i in all_infos if is_top_level_signature(i.filename)]
        omitted = [i.filename for i in all_infos if i.filename in drop]
        with zipfile.ZipFile(dst, "w", zipfile.ZIP_DEFLATED, allowZip64=False) as zout:
            for info in infos:
                data = zin.read(info.filename)
                zi = zipfile.ZipInfo(info.filename, date_time=ZERO_TIME)
                zi.create_system = 0
                zi.create_version = 20
                zi.extract_version = 20
                zi.external_attr = 0
                zi.internal_attr = 0
                if info.filename == "resources.arsc" or (
                    info.filename.startswith("lib/") and info.filename.endswith(".so")
                ):
                    zi.compress_type = zipfile.ZIP_STORED
                else:
                    zi.compress_type = zipfile.ZIP_DEFLATED
                zout.writestr(zi, data)
    # CPython forces 0o600<<16 on any entry whose external_attr is 0, so zero
    # every central-directory external-attribute field after the fact.
    with open(dst, "r+b") as fh:
        blob = bytearray(fh.read())
        eocd = len(blob) - 22
        if blob[eocd:eocd + 4] != b"PK\x05\x06":
            raise SystemExit("missing EOCD after rewrite")
        count = int.from_bytes(blob[eocd + 10:eocd + 12], "little")
        pos = int.from_bytes(blob[eocd + 16:eocd + 20], "little")
        for _ in range(count):
            if blob[pos:pos + 4] != b"PK\x01\x02":
                raise SystemExit("bad central header during attribute patch")
            blob[pos + 38:pos + 42] = b"\x00\x00\x00\x00"
            name_len = int.from_bytes(blob[pos + 28:pos + 30], "little")
            extra_len = int.from_bytes(blob[pos + 30:pos + 32], "little")
            comment_len = int.from_bytes(blob[pos + 32:pos + 34], "little")
            pos += 46 + name_len + extra_len + comment_len
        fh.seek(0)
        fh.write(blob)
    print(f"wrote {dst}")
    print(f"dropped {len(dropped)} signature entries")
    for name in dropped:
        print(f"  - {name}")
    if omitted:
        print(f"omitted {len(omitted)} requested entries")
        for name in omitted:
            print(f"  - {name}")


if __name__ == "__main__":
    if len(sys.argv) < 3:
        raise SystemExit(__doc__)
    main(sys.argv[1], sys.argv[2], sys.argv[3:])
