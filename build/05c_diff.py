"""Incremental update of an already-written key.

  hash IMAGE STATE.json          record a SHA-256 per 4 MiB chunk of the persistence partition
  diff IMAGE STATE.json OUTDIR   write plan with only the chunks that changed since STATE,
                                 plus a verify-only region covering the whole partition
Streams the partition chunk by chunk (it is 32 GiB).
"""
import hashlib, json, os, struct, sys

CHUNK = 4 * 1024 * 1024
mode, IMG, STATE = sys.argv[1], sys.argv[2], sys.argv[3]


def p3_bounds(f):
    """Persistence = 3rd GPT entry (entries start at LBA 2, 128 bytes each) on the old GPT layouts,
    else the unpartitioned area given to the kernel as lila-persist=START:SIZE."""
    f.seek(512)
    if f.read(8) != b"EFI PART":
        return 173144064 * 512, 67108864 * 512
    f.seek(512 * 2 + 128 * 2 + 32)
    first, last = struct.unpack("<QQ", f.read(16))
    return first * 512, (last - first + 1) * 512


def chunks(f, off, length):
    f.seek(off)
    for i in range(-(-length // CHUNK)):
        yield i, f.read(min(CHUNK, length - i * CHUNK))


with open(IMG, "rb") as f:
    off, length = p3_bounds(f)
    if mode == "hash":
        hashes = [hashlib.sha256(d).hexdigest() for _, d in chunks(f, off, length)]
        json.dump({"offset": off, "length": length, "hashes": hashes}, open(STATE, "w"))
        print(f"recorded {len(hashes)} chunks at offset {off}")
        sys.exit(0)

    old = json.load(open(STATE))
    assert old["offset"] == off and old["length"] == length
    OUT = sys.argv[4]
    os.makedirs(OUT, exist_ok=True)
    plan = {"chunk": CHUNK, "disk_bytes": os.path.getsize(IMG), "regions": []}
    full = hashlib.sha256()
    with open(os.path.join(OUT, "data.bin"), "wb") as blob:
        for i, data in chunks(f, off, length):
            full.update(data)
            h = hashlib.sha256(data).hexdigest()
            if h != old["hashes"][i]:
                blob.write(data)
                plan["regions"].append({"name": f"p3_chunk_{i}", "offset": off + i * CHUNK,
                                        "length": len(data), "flags": "1", "sha256": h})
n = len(plan["regions"])
plan["regions"].append({"name": "persistence_full_check", "offset": off, "length": length,
                        "flags": "", "sha256": full.hexdigest(), "verify_only": True})
json.dump(plan, open(os.path.join(OUT, "plan.json"), "w"))
print(f"{n} changed chunks ({n * 4} MiB) to write")
