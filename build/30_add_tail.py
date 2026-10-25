"""Add the key's last MiB ("tail") to a write plan made by 05c_diff.py. It holds the end of the hidden
persistence and, in the very last sector, the start mark of "Démarrer sur Ubuntu.exe" (LILA-ATTEMPT):
written from the image, no mark is left behind (a leftover mark would send the next PC to the Windows menu).
usage: python3 -I 30_add_tail.py IMAGE PLANDIR
"""
import hashlib, json, os, sys

IMG, OUT = sys.argv[1], sys.argv[2]
LENGTH = 1024 * 1024
size = os.path.getsize(IMG)
with open(IMG, "rb") as f:
    f.seek(size - LENGTH)
    data = f.read(LENGTH)
assert data[-512:] == bytes(512), "the image's last sector is not empty"

plan = json.load(open(os.path.join(OUT, "plan.json")))
# data.bin holds the regions' data in plan order: the tail goes last in both
with open(os.path.join(OUT, "data.bin"), "ab") as blob:
    blob.write(data)
plan["regions"].append({"name": "tail", "offset": size - LENGTH, "length": LENGTH, "flags": "1",
                        "sha256": hashlib.sha256(data).hexdigest()})
json.dump(plan, open(os.path.join(OUT, "plan.json"), "w"))
print("tail added (last MiB, mark sector empty)")
