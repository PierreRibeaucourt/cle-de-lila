"""Bring the key's hidden persistence area back to the image's content, writing only the chunks that differ
(e.g. after the key was booted, or after a diff written on top of a key that had diverged). Run elevated:
  python -I 19_sync_persist.py DIR DISKNUMBER [clean | lock]
1. reads the key's area and writes DIR/key_hashes.json (05c_diff.py state format)
2. waits for DIR/plan_sync/READY, made in WSL by:  05c_diff.py diff IMAGE DIR/key_hashes.json DIR/plan_sync
   (or 24_plan_full.py, which also rewrites the boot partition: then pass "lock", or "clean")
3. runs write_key.py on that plan (noclean, unless "lock" or "clean" is given); log in DIR/sync.log
"""
import ctypes, ctypes.wintypes as wt, hashlib, json, mmap, os, subprocess, sys, time

DIR, DISK = sys.argv[1], int(sys.argv[2])
OFF, LEN, CHUNK = 173144064 * 512, 67108864 * 512, 4 * 1024 * 1024
LOG = os.path.join(DIR, "sync.log")


def log(msg):
    with open(LOG, "a", encoding="utf-8") as f:
        f.write(time.strftime("%H:%M:%S ") + msg + "\n")


ps = (f"Get-Disk -Number {DISK} | Select-Object FriendlyName, Size, IsBoot, IsSystem, "
      "@{n='Bus';e={\"$($_.BusType)\"}} | ConvertTo-Json")
info = json.loads(subprocess.run(["powershell", "-NoProfile", "-Command", ps],
                                 capture_output=True, text=True, check=True).stdout)
log(f"disk {DISK}: {info}")
if not ("SanDisk" in info["FriendlyName"] and info["Bus"] == "USB" and info["Size"] == 123009761280
        and not info["IsBoot"] and not info["IsSystem"]):
    log("ERROR disk identity check failed")
    sys.exit(1)

k32 = ctypes.WinDLL("kernel32", use_last_error=True)
k32.CreateFileW.restype = wt.HANDLE
k32.CreateFileW.argtypes = [wt.LPCWSTR, wt.DWORD, wt.DWORD, ctypes.c_void_p, wt.DWORD, wt.DWORD, wt.HANDLE]
k32.ReadFile.argtypes = [wt.HANDLE, ctypes.c_void_p, wt.DWORD, ctypes.POINTER(wt.DWORD), ctypes.c_void_p]
k32.SetFilePointerEx.argtypes = [wt.HANDLE, ctypes.c_longlong, ctypes.c_void_p, wt.DWORD]
k32.CloseHandle.argtypes = [wt.HANDLE]
h = k32.CreateFileW(f"\\\\.\\PhysicalDrive{DISK}", 0x80000000, 3, None, 3, 0x20000000, None)  # read, no buffering
if h == wt.HANDLE(-1).value:
    log(f"ERROR cannot open disk (winerror {ctypes.get_last_error()})")
    sys.exit(1)
buf = mmap.mmap(-1, CHUNK)
addr = ctypes.addressof(ctypes.c_char.from_buffer(buf))
n = wt.DWORD()
hashes = []
k32.SetFilePointerEx(h, OFF, None, 0)
for i in range(LEN // CHUNK):
    if not k32.ReadFile(h, addr, CHUNK, ctypes.byref(n), None) or n.value != CHUNK:
        log(f"ERROR read failed at chunk {i} (winerror {ctypes.get_last_error()})")
        sys.exit(1)
    hashes.append(hashlib.sha256(buf[:CHUNK]).hexdigest())
k32.CloseHandle(h)
json.dump({"offset": OFF, "length": LEN, "hashes": hashes}, open(os.path.join(DIR, "key_hashes.json"), "w"))
log(f"key read: {len(hashes)} chunks")

ready = os.path.join(DIR, "plan_sync", "READY")
for _ in range(1800):
    if os.path.exists(ready):
        break
    time.sleep(1)
else:
    log("ERROR no plan after 30 min, nothing written")
    sys.exit(1)
mode = [] if "clean" in sys.argv[3:] else ["lock"] if "lock" in sys.argv[3:] else ["noclean"]
r = subprocess.run([sys.executable, "-I", os.path.join(os.path.dirname(os.path.abspath(__file__)), "write_key.py"),
                    os.path.join(DIR, "plan_sync"), str(DISK), LOG] + mode)
log(f"write_key exit code {r.returncode}")
