"""Export the key image to Windows as a compact "write plan" (runs in WSL).

The image is cut into regions that must be written to the key byte for byte:
MBR area, the used head of TRAVAIL (exFAT metadata + files), the whole Ubuntu
partition and the whole persistence partition. Inside each region, 4 MiB chunks
that are all zeros are not stored (the writer recreates them), so the blob only
holds real data. Each region carries a SHA-256 to verify the key after writing.

usage: python3 -I 05_export.py IMAGE OUTDIR
"""
import hashlib, json, os, struct, sys

IMG, OUT = sys.argv[1], sys.argv[2]
CHUNK = 4 * 1024 * 1024
SECTOR = 512
ZERO = bytes(CHUNK)

# partition layout read from the image's own MBR (entries at 446, 16 bytes each)
with open(IMG, "rb") as f:
    mbr = f.read(512)
(P1_START, _), (P2_START, P2_SIZE), (P3_START, P3_SIZE) = [
    struct.unpack_from("<II", mbr, 446 + 16 * i + 8) for i in range(3)]


def p1_used_head(f):
    """Length of the head of P1 that contains anything non-zero (rounded up to a chunk)."""
    start, end = P1_START * SECTOR, P2_START * SECTOR
    last, off = 0, start
    fd = f.fileno()
    while True:
        try:
            off = os.lseek(fd, off, os.SEEK_DATA)
        except OSError:
            break
        if off >= end:
            break
        hole = min(os.lseek(fd, off, os.SEEK_HOLE), end)
        f.seek(off)
        pos = off
        while pos < hole:
            n = min(CHUNK, hole - pos)
            if f.read(n).strip(b"\0"):
                last = pos + n
            pos += n
        off = hole
    head = last - start
    return max(CHUNK, -(-head // CHUNK) * CHUNK)


os.makedirs(OUT, exist_ok=True)
with open(IMG, "rb") as f:
    regions = [
        ("mbr", 0, P1_START * SECTOR),
        ("travail_head", P1_START * SECTOR, p1_used_head(f)),
        ("ubuntu", P2_START * SECTOR, P2_SIZE * SECTOR),
        ("persistence", P3_START * SECTOR, P3_SIZE * SECTOR),
    ]
    plan = {"chunk": CHUNK, "disk_bytes": os.path.getsize(IMG), "regions": []}
    blob_off = 0
    with open(os.path.join(OUT, "data.bin"), "wb") as blob:
        for name, off, length in regions:
            h = hashlib.sha256()
            flags = bytearray()
            f.seek(off)
            pos = 0
            while pos < length:
                n = min(CHUNK, length - pos)
                data = f.read(n)
                h.update(data)
                if data == ZERO[:n]:
                    flags += b"0"
                else:
                    flags += b"1"
                    blob.write(data)
                    blob_off += n
                pos += n
            plan["regions"].append({"name": name, "offset": off, "length": length,
                                    "flags": flags.decode(), "sha256": h.hexdigest()})
            print(f"{name:13s} offset={off:>13d} length={length / 2**20:9.1f} MiB "
                  f"data chunks={flags.count(b'1')}/{len(flags)}")
    with open(os.path.join(OUT, "plan.json"), "w") as p:
        json.dump(plan, p)
print(f"blob {blob_off / 1e9:.2f} GB")
