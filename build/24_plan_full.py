"""Write plan bringing the whole key back to the image, except LILA (kept as it is on the key):
  mbr, tail          first and last MiB (diskpart "clean" zeroes them; the tail holds the start mark)
  ubuntu             the whole boot partition
  p3_chunk_N         the persistence chunks that differ from the key (key_hashes.json, from 19_sync_persist.py)
  persistence check  verify-only, the whole persistence area
usage: python3 -I 24_plan_full.py IMAGE KEY_HASHES.json OUTDIR
"""
import hashlib, json, os, sys

IMG, KEY, OUT = sys.argv[1], sys.argv[2], sys.argv[3]
CHUNK, S = 4 * 1024 * 1024, 512
P1S, P1L, P3S, P3L = 2048, 14680064, 173144064, 67108864
size = os.path.getsize(IMG)
key = json.load(open(KEY))
assert key["offset"] == P3S * S and key["length"] == P3L * S

os.makedirs(OUT, exist_ok=True)
plan = {"chunk": CHUNK, "disk_bytes": size, "regions": []}
with open(IMG, "rb") as f, open(os.path.join(OUT, "data.bin"), "wb") as blob:
    for name, off, length in [("mbr", 0, 2048 * S), ("tail", size - 2048 * S, 2048 * S), ("ubuntu", P1S * S, P1L * S)]:
        h, flags, pos = hashlib.sha256(), "", 0
        f.seek(off)
        while pos < length:
            data = f.read(min(CHUNK, length - pos))
            h.update(data)
            blob.write(data)
            flags += "1"
            pos += len(data)
        plan["regions"].append({"name": name, "offset": off, "length": length, "flags": flags, "sha256": h.hexdigest()})
    full, changed = hashlib.sha256(), 0
    f.seek(P3S * S)
    for i in range(P3L * S // CHUNK):
        data = f.read(CHUNK)
        full.update(data)
        h = hashlib.sha256(data).hexdigest()
        if h != key["hashes"][i]:
            blob.write(data)
            changed += 1
            plan["regions"].append({"name": f"p3_chunk_{i}", "offset": P3S * S + i * CHUNK, "length": CHUNK,
                                    "flags": "1", "sha256": h})
plan["regions"].append({"name": "persistence_full_check", "offset": P3S * S, "length": P3L * S,
                        "flags": "", "sha256": full.hexdigest(), "verify_only": True})
json.dump(plan, open(os.path.join(OUT, "plan.json"), "w"))
print(f"mbr + tail + ubuntu (7 GiB) + {changed} persistence chunks ({changed * 4} MiB)")
