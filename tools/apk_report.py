import hashlib
import os
import sys
import zipfile

base = sys.argv[1] if len(sys.argv) > 1 else r"D:\br_project\bla zelda\mobile-hardened\signed"
names = [
    "zelda-arm64-hardened.apk",
    "zelda-armeabi-v7a-hardened.apk",
    "zelda-x86_64-hardened.apk",
    "zelda-universal-hardened.apk",
]

for name in names:
    path = os.path.join(base, name)
    z = zipfile.ZipFile(path)
    infos = z.infolist()
    dex = [i for i in infos if i.filename.startswith("classes") and i.filename.endswith(".dex")]
    shield = [i for i in infos if i.filename.startswith("assets/bla-shield/")]
    so = [i for i in infos if i.filename.startswith("lib/") and i.filename.endswith(".so")]
    digest = hashlib.sha256(open(path, "rb").read()).hexdigest().upper()
    print(f"{name}\n  bytes={os.path.getsize(path)} entries={len(infos)} "
          f"dex={len(dex)} shield={len(shield)} so={len(so)} stored_so="
          f"{sum(1 for i in so if i.compress_type == 0)}\n  sha256={digest}")
