"""Vérifie que le fichier Android à livrer reste léger et complet."""

import pathlib
import sys
import zipfile

LIMIT = 40_000_000
WANTED = {"arm64-v8a", "armeabi-v7a"}

path = pathlib.Path(sys.argv[1])
with zipfile.ZipFile(path) as apk:
    found: dict[str, set[str]] = {}
    for name in apk.namelist():
        if name.startswith("lib/"):
            _, folder, library = name.split("/")
            found.setdefault(folder, set()).add(library)

size = path.stat().st_size
print(f"{size / 1e6:.1f} Mo", {folder: len(files) for folder, files in found.items()})
if size > LIMIT:
    sys.exit("Fichier trop lourd.")
if set(found) != WANTED:
    sys.exit(f"Processeurs inattendus : {sorted(found)}")
if found["arm64-v8a"] != found["armeabi-v7a"]:
    sys.exit("Un des deux processeurs est incomplet.")
if not {"libapp.so", "libflutter.so"} <= found["arm64-v8a"]:
    sys.exit("KATCHI manque.")
