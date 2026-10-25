"""Write plan for the "boot partition first" layout (14_esp_first.sh) on an already-written key:
  mbr         first MiB: new MBR
  tail        last MiB of the disk (diskpart "clean" may zero it): end of the persistence area
  ubuntu      the whole boot partition, now at 1 MiB
  lila        start of the new LILA partition: every allocated block of its exFAT (the rest is free space)
  persistence verify-only: must still match the image byte for byte
usage: python3 -I 05e_export_espfirst.py IMAGE OUTDIR
"""
import hashlib, json, os, sys

IMG, OUT = sys.argv[1], sys.argv[2]
CHUNK, S = 4 * 1024 * 1024, 512
P1S, P1L, P3S, P3L = 2048, 14680064, 173144064, 67108864
P2S = P1S + P1L
size = os.path.getsize(IMG)

# the image is sparse: the last data extent inside LILA bounds everything mkfs.exfat and the copy wrote
fd = os.open(IMG, os.O_RDONLY)
end, pos = P2S * S, P2S * S
while True:
    try:
        pos = os.lseek(fd, pos, os.SEEK_DATA)
    except OSError:
        break
    if pos >= P3S * S:
        break
    pos = min(os.lseek(fd, pos, os.SEEK_HOLE), P3S * S)
    end = pos
os.close(fd)
lila_len = -(-(end - P2S * S) // CHUNK) * CHUNK + CHUNK  # rounded up, plus one chunk of margin
print(f"LILA data ends {(end - P2S * S) / 2**20:.2f} MiB into the partition -> writing {lila_len / 2**20:.0f} MiB")

regions = [("mbr", 0, 2048 * S, False), ("tail", size - 2048 * S, 2048 * S, False),
           ("ubuntu", P1S * S, P1L * S, False), ("lila", P2S * S, lila_len, False),
           ("persistence", P3S * S, P3L * S, True)]
os.makedirs(OUT, exist_ok=True)
plan = {"chunk": CHUNK, "disk_bytes": size, "regions": []}
with open(IMG, "rb") as f, open(os.path.join(OUT, "data.bin"), "wb") as blob:
    for name, off, length, verify_only in regions:
        h, flags, pos = hashlib.sha256(), "", 0
        f.seek(off)
        while pos < length:
            data = f.read(min(CHUNK, length - pos))
            h.update(data)
            if not verify_only:
                blob.write(data)
                flags += "1"
            pos += len(data)
        reg = {"name": name, "offset": off, "length": length, "flags": flags, "sha256": h.hexdigest()}
        if verify_only:
            reg["verify_only"] = True
        plan["regions"].append(reg)
        print(f"{name:12s} {off:>13d} {length / 2**20:9.2f} MiB {'(verify only)' if verify_only else ''}")
json.dump(plan, open(os.path.join(OUT, "plan.json"), "w"))
