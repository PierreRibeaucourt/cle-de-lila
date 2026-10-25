"""Write plan for the 2-partition layout switch (11_hidden_persist.sh) on an already-written key:
  mbr         first MiB: new MBR + zeroed primary GPT
  tail        last MiB of the disk: zeroed backup GPT (+ unchanged end of the persistence area)
  ubuntu      the whole boot partition (initrd add-on + new grub.cfg)
  persistence verify-only: must still match the image byte for byte
usage: python3 -I 05d_export_layout.py IMAGE OUTDIR
"""
import hashlib, json, os, sys

IMG, OUT = sys.argv[1], sys.argv[2]
CHUNK, S = 4 * 1024 * 1024, 512
P2S, P2L, P3S, P3L = 158464000, 14680064, 173144064, 67108864
size = os.path.getsize(IMG)
# "tail" is the last MiB of the disk (backup GPT + the last 768 KiB of the persistence area, rewritten
# with identical bytes) because diskpart "clean" may zero the last MiB. The MBR ("mbr") is written last.
regions = [("mbr", 0, 2048 * S, False), ("tail", size - 2048 * S, 2048 * S, False),
           ("ubuntu", P2S * S, P2L * S, False), ("persistence", P3S * S, P3L * S, True)]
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
