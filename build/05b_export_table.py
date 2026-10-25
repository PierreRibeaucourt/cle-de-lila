"""Export only the partition-table areas of the image (first and last MiB) as a write plan.

Used to switch the already-written key from MBR to GPT: the partitions' content is
unchanged, only the protective MBR + primary GPT (head) and backup GPT (tail) differ.
usage: python3 -I 05b_export_table.py IMAGE OUTDIR
"""
import hashlib, json, os, sys

IMG, OUT = sys.argv[1], sys.argv[2]
MIB = 1024 * 1024
size = os.path.getsize(IMG)
os.makedirs(OUT, exist_ok=True)
plan = {"chunk": MIB, "disk_bytes": size, "regions": []}
with open(IMG, "rb") as f, open(os.path.join(OUT, "data.bin"), "wb") as blob:
    for name, off in (("table_head", 0), ("table_tail", size - MIB)):
        f.seek(off)
        data = f.read(MIB)
        blob.write(data)
        plan["regions"].append({"name": name, "offset": off, "length": MIB, "flags": "1",
                                "sha256": hashlib.sha256(data).hexdigest()})
        print(name, off, hashlib.sha256(data).hexdigest()[:16])
json.dump(plan, open(os.path.join(OUT, "plan.json"), "w"))
