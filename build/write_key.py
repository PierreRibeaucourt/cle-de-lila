"""Write the prepared key image (plan.json + data.bin from 05_export.py) to the USB key,
then read everything back and compare SHA-256 per region. Must run elevated.

usage: python write_key.py PLANDIR DISKNUMBER LOGFILE [noclean | lock]
  (default) diskpart "clean" first: for a new partition table. Until the MBR is written (last), Windows
            sees a blank key and may offer to format it: answer Annuler.
  noclean: keep the current partitions (for a plan that only rewrites areas outside them)
  lock: keep the current partitions; the key's volumes are locked and dismounted while writing, so their
        content can be rewritten without Windows ever seeing a blank key (no format prompt)
Safety: refuses unless disk DISKNUMBER is a USB "SanDisk" disk of exactly the planned size,
and neither a boot nor a system disk.
"""
import ctypes, ctypes.wintypes as wt, hashlib, json, mmap, os, subprocess, sys, tempfile, time

PLANDIR, DISK, LOG = sys.argv[1], int(sys.argv[2]), sys.argv[3]


def log(msg):
    line = time.strftime("%H:%M:%S ") + msg
    print(line, flush=True)
    with open(LOG, "a", encoding="utf-8") as f:
        f.write(line + "\n")


def fail(msg):
    log("ERROR " + msg)
    sys.exit(1)


plan = json.load(open(os.path.join(PLANDIR, "plan.json")))
CHUNK = plan["chunk"]

# --- 1. identity check -------------------------------------------------------
ps = (f"Get-Disk -Number {DISK} | Select-Object FriendlyName, Size, IsBoot, IsSystem, "
      "LogicalSectorSize, @{n='Bus';e={\"$($_.BusType)\"}} | ConvertTo-Json")
info = json.loads(subprocess.run(["powershell", "-NoProfile", "-Command", ps],
                                 capture_output=True, text=True, check=True).stdout)
log(f"disk {DISK}: {info}")
if not ("SanDisk" in info["FriendlyName"] and info["Bus"] == "USB" and info["Size"] == plan["disk_bytes"]
        and not info["IsBoot"] and not info["IsSystem"] and info["LogicalSectorSize"] in (512, 4096)):
    fail("disk identity check failed, nothing written")

# --- 2. remove the old partition table (dismounts the FAT32 volume) ----------
if not {"noclean", "lock"} & set(sys.argv[4:]):
    with tempfile.NamedTemporaryFile("w", suffix=".txt", delete=False) as t:
        t.write(f"select disk {DISK}\nclean\nrescan\n")
    r = subprocess.run(["diskpart", "/s", t.name], capture_output=True, text=True, encoding="cp850")
    log("diskpart: " + " | ".join(l.strip() for l in r.stdout.splitlines() if l.strip())[-300:])
    if r.returncode != 0:
        fail(f"diskpart clean failed (rc={r.returncode})")
    time.sleep(3)

# --- 3. raw write ----------------------------------------------------------------
k32 = ctypes.WinDLL("kernel32", use_last_error=True)
k32.CreateFileW.restype = wt.HANDLE
k32.CreateFileW.argtypes = [wt.LPCWSTR, wt.DWORD, wt.DWORD, ctypes.c_void_p, wt.DWORD, wt.DWORD, wt.HANDLE]
k32.WriteFile.argtypes = [wt.HANDLE, ctypes.c_void_p, wt.DWORD, ctypes.POINTER(wt.DWORD), ctypes.c_void_p]
k32.ReadFile.argtypes = [wt.HANDLE, ctypes.c_void_p, wt.DWORD, ctypes.POINTER(wt.DWORD), ctypes.c_void_p]
k32.SetFilePointerEx.argtypes = [wt.HANDLE, ctypes.c_longlong, ctypes.c_void_p, wt.DWORD]
k32.DeviceIoControl.argtypes = [wt.HANDLE, wt.DWORD, ctypes.c_void_p, wt.DWORD, ctypes.c_void_p,
                                wt.DWORD, ctypes.POINTER(wt.DWORD), ctypes.c_void_p]
k32.FlushFileBuffers.argtypes = [wt.HANDLE]
k32.CloseHandle.argtypes = [wt.HANDLE]
INVALID = wt.HANDLE(-1).value


def open_disk():
    h = k32.CreateFileW(f"\\\\.\\PhysicalDrive{DISK}", 0xC0000000, 3, None, 3, 0xA0000000, None)
    if h == INVALID:
        fail(f"cannot open disk (winerror {ctypes.get_last_error()})")
    return h


def take_volumes():
    """"lock": lock (if nothing else has a file open on it) and dismount each of the key's volumes; the
    handles stay open until the end, so that Windows cannot mount them again while they are rewritten."""
    ps = f"(Get-Partition -DiskNumber {DISK} | Where-Object DriveLetter).DriveLetter -join ''"
    letters = subprocess.run(["powershell", "-NoProfile", "-Command", ps],
                             capture_output=True, text=True, check=True).stdout.strip()
    handles, n = [], wt.DWORD()
    for letter in letters:
        v = k32.CreateFileW(f"\\\\.\\{letter}:", 0xC0000000, 3, None, 3, 0, None)
        if v == INVALID:
            fail(f"cannot open volume {letter}: (winerror {ctypes.get_last_error()})")
        locked = False
        for _ in range(5):
            locked = k32.DeviceIoControl(v, 0x90018, None, 0, None, 0, ctypes.byref(n), None)  # FSCTL_LOCK_VOLUME
            if locked:
                break
            time.sleep(0.5)
        if not k32.DeviceIoControl(v, 0x90020, None, 0, None, 0, ctypes.byref(n), None):  # FSCTL_DISMOUNT_VOLUME
            fail(f"cannot dismount volume {letter}: (winerror {ctypes.get_last_error()}), nothing written")
        if not locked:  # a forced dismount closed the other handles: the lock usually works now
            locked = k32.DeviceIoControl(v, 0x90018, None, 0, None, 0, ctypes.byref(n), None)
        log(f"volume {letter}: dismounted, {'locked' if locked else 'NOT locked'}")
        handles.append(v)
    return handles


volumes = take_volumes() if "lock" in sys.argv[4:] else []
buf = mmap.mmap(-1, CHUNK)  # page-aligned buffer for unbuffered I/O
addr = ctypes.addressof(ctypes.c_char.from_buffer(buf))
done_n = wt.DWORD()

# blob offset of each region (data chunks are stored in region order)
blob_start, pos = {}, 0
for reg in plan["regions"]:
    blob_start[reg["name"]] = pos
    pos += sum(min(CHUNK, reg["length"] - i * CHUNK) for i, c in enumerate(reg["flags"]) if c == "1")

h = open_disk()
blob = open(os.path.join(PLANDIR, "data.bin"), "rb")
total = sum(r["length"] for r in plan["regions"] if not r.get("verify_only"))
written, t0 = 0, time.time()
# partition table last, so partitions only appear once their content is complete
order = sorted(plan["regions"], key=lambda r: r["name"] in ("mbr", "table_head"))
for reg in order:
    if reg.get("verify_only"):  # only read back and compared in step 4
        continue
    log(f"writing {reg['name']} ({reg['length'] / 2**20:.0f} MiB)")
    blob.seek(blob_start[reg["name"]])
    for i, c in enumerate(reg["flags"]):
        n = min(CHUNK, reg["length"] - i * CHUNK)
        if c == "1":
            buf[:n] = blob.read(n)
        else:
            buf[:n] = bytes(n)
        if not k32.SetFilePointerEx(h, reg["offset"] + i * CHUNK, None, 0):
            fail(f"seek failed (winerror {ctypes.get_last_error()})")
        if not k32.WriteFile(h, addr, n, ctypes.byref(done_n), None) or done_n.value != n:
            fail(f"write failed at {reg['offset'] + i * CHUNK} (winerror {ctypes.get_last_error()})")
        written += n
        if written % (1024 * CHUNK) < CHUNK:
            el = time.time() - t0
            log(f"  {written / 2**30:.1f}/{total / 2**30:.1f} GiB, {written / 1e6 / el:.1f} MB/s, "
                f"reste ~{(total - written) / (written / el) / 60:.0f} min")
k32.FlushFileBuffers(h)
k32.CloseHandle(h)
log(f"write done in {(time.time() - t0) / 60:.1f} min")

# --- 4. verify by reading back ---------------------------------------------------
h = open_disk()
ok = True
for reg in plan["regions"]:
    sha = hashlib.sha256()
    k32.SetFilePointerEx(h, reg["offset"], None, 0)
    left = reg["length"]
    while left:
        n = min(CHUNK, left)
        if not k32.ReadFile(h, addr, n, ctypes.byref(done_n), None) or done_n.value != n:
            fail(f"read-back failed in {reg['name']} (winerror {ctypes.get_last_error()})")
        sha.update(buf[:n])
        left -= n
    match = sha.hexdigest() == reg["sha256"]
    ok &= match
    log(f"verify {reg['name']}: {'OK' if match else 'MISMATCH'}")
# give the volumes back, then ask Windows to re-read the partition table
for v in volumes:
    k32.CloseHandle(v)
k32.DeviceIoControl(h, 0x70140, None, 0, None, 0, ctypes.byref(done_n), None)  # IOCTL_DISK_UPDATE_PROPERTIES
k32.CloseHandle(h)
log("RESULT OK" if ok else "RESULT VERIFY FAILED")
