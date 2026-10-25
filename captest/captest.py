"""Full-capacity write/verify test for a USB key (counterfeit check, like H2testw/F3).

Fills the free space of the target volume with 1 GiB files whose every 4 KiB sector is
stamped with its global offset, then reads everything back with unbuffered I/O
(bypassing the Windows cache) and compares. Usage: python captest.py D:\\ logfile
"""
import ctypes, ctypes.wintypes as wt, json, mmap, os, random, shutil, struct, sys, time

ROOT, LOG = sys.argv[1], sys.argv[2]
DIR = os.path.join(ROOT, "_captest")
CHUNK = 4 * 1024 * 1024
FILE_SIZE = 1024 * 1024 * 1024
SECTOR = 4096
BASE = random.Random(20261225).randbytes(CHUNK)


def log(msg):
    line = time.strftime("%H:%M:%S ") + msg
    with open(LOG, "a", encoding="utf-8") as f:
        f.write(line + "\n")


def chunk_for(global_chunk_index):
    buf = bytearray(BASE)
    first = global_chunk_index * (CHUNK // SECTOR)
    for i in range(CHUNK // SECTOR):
        struct.pack_into("<QQ", buf, i * SECTOR, first + i, 0x4C494C41_4E4F454C)
    return buf


def write_phase(total_chunks):
    os.makedirs(DIR, exist_ok=True)
    per_file = FILE_SIZE // CHUNK
    t0, done = time.time(), 0
    nfiles = (total_chunks + per_file - 1) // per_file
    for n in range(nfiles):
        path = os.path.join(DIR, f"{n:04d}.bin")
        with open(path, "wb", buffering=0) as f:
            for k in range(min(per_file, total_chunks - n * per_file)):
                f.write(chunk_for(n * per_file + k))
                done += 1
            os.fsync(f.fileno())
        el = time.time() - t0
        log(f"WRITE {n + 1}/{nfiles} files, {done * CHUNK / 1e9:.1f} GB, {done * CHUNK / 1e6 / el:.1f} MB/s")
    return nfiles, done * CHUNK / 1e6 / (time.time() - t0)


k32 = ctypes.WinDLL("kernel32", use_last_error=True)
k32.CreateFileW.restype = wt.HANDLE
k32.CreateFileW.argtypes = [wt.LPCWSTR, wt.DWORD, wt.DWORD, ctypes.c_void_p, wt.DWORD, wt.DWORD, wt.HANDLE]
k32.ReadFile.argtypes = [wt.HANDLE, ctypes.c_void_p, wt.DWORD, ctypes.POINTER(wt.DWORD), ctypes.c_void_p]
k32.CloseHandle.argtypes = [wt.HANDLE]
GENERIC_READ, OPEN_EXISTING = 0x80000000, 3
FILE_FLAG_NO_BUFFERING, FILE_FLAG_SEQUENTIAL_SCAN = 0x20000000, 0x08000000


def verify_phase(nfiles, total_chunks):
    per_file = FILE_SIZE // CHUNK
    buf = mmap.mmap(-1, CHUNK)  # page-aligned, required for unbuffered reads
    addr = ctypes.addressof(ctypes.c_char.from_buffer(buf))
    got = wt.DWORD()
    t0, done, bad_sectors, first_bad = time.time(), 0, 0, None
    for n in range(nfiles):
        path = os.path.join(DIR, f"{n:04d}.bin")
        h = k32.CreateFileW(path, GENERIC_READ, 1, None, OPEN_EXISTING,
                            FILE_FLAG_NO_BUFFERING | FILE_FLAG_SEQUENTIAL_SCAN, None)
        if h == wt.HANDLE(-1).value:
            raise OSError(ctypes.get_last_error(), path)
        try:
            for k in range(min(per_file, total_chunks - n * per_file)):
                if not k32.ReadFile(h, addr, CHUNK, ctypes.byref(got), None):
                    raise OSError(ctypes.get_last_error(), path)
                expected = chunk_for(n * per_file + k)
                data = buf[:got.value]
                if got.value != CHUNK or data != expected:
                    for i in range(CHUNK // SECTOR):
                        if data[i * SECTOR:(i + 1) * SECTOR] != expected[i * SECTOR:(i + 1) * SECTOR]:
                            bad_sectors += 1
                            if first_bad is None:
                                first_bad = (n * per_file + k) * CHUNK + i * SECTOR
                done += 1
        finally:
            k32.CloseHandle(h)
        el = time.time() - t0
        log(f"VERIFY {n + 1}/{nfiles} files, {done * CHUNK / 1e9:.1f} GB, {done * CHUNK / 1e6 / el:.1f} MB/s, bad sectors {bad_sectors}")
    return bad_sectors, first_bad, done * CHUNK / 1e6 / (time.time() - t0)


free = shutil.disk_usage(ROOT).free
total_chunks = (free - 64 * 1024 * 1024) // CHUNK
log(f"START free={free / 1e9:.2f} GB, testing {total_chunks * CHUNK / 1e9:.2f} GB")
nfiles, wspeed = write_phase(total_chunks)
bad, first_bad, rspeed = verify_phase(nfiles, total_chunks)
result = {"tested_GB": round(total_chunks * CHUNK / 1e9, 2), "write_MBps": round(wspeed, 1),
          "read_MBps": round(rspeed, 1), "bad_sectors": bad, "first_bad_offset": first_bad}
log("RESULT " + json.dumps(result))
if bad == 0:
    shutil.rmtree(DIR)
    log("CLEANED test files removed")
