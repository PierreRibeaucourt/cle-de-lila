"""Quick speed benchmark of a USB key, bypassing the Windows cache.

Sequential write/read of a 1 GiB file (4 MiB blocks) and random 4 KiB writes/reads
(the pattern Linux uses for settings, packages, small files). Usage: python bench.py D:\\
"""
import ctypes, ctypes.wintypes as wt, mmap, os, random, sys, time

PATH = os.path.join(sys.argv[1], "_bench.bin")
SIZE, BIG, SMALL = 1024 ** 3, 4 * 1024 ** 2, 4096
k32 = ctypes.WinDLL("kernel32", use_last_error=True)
k32.CreateFileW.restype = wt.HANDLE
k32.CreateFileW.argtypes = [wt.LPCWSTR, wt.DWORD, wt.DWORD, ctypes.c_void_p, wt.DWORD, wt.DWORD, wt.HANDLE]
k32.WriteFile.argtypes = [wt.HANDLE, ctypes.c_void_p, wt.DWORD, ctypes.POINTER(wt.DWORD), ctypes.c_void_p]
k32.ReadFile.argtypes = [wt.HANDLE, ctypes.c_void_p, wt.DWORD, ctypes.POINTER(wt.DWORD), ctypes.c_void_p]
k32.SetFilePointerEx.argtypes = [wt.HANDLE, ctypes.c_longlong, ctypes.c_void_p, wt.DWORD]
k32.CloseHandle.argtypes = [wt.HANDLE]
buf = mmap.mmap(-1, BIG)
buf.write(os.urandom(BIG))
addr = ctypes.addressof(ctypes.c_char.from_buffer(buf))
n = wt.DWORD()


def handle(write):
    access = 0xC0000000 if write else 0x80000000
    disp = 4 if write else 3  # OPEN_ALWAYS / OPEN_EXISTING
    h = k32.CreateFileW(PATH, access, 0, None, disp, 0x20000000 | 0x80000000, None)  # NO_BUFFERING | WRITE_THROUGH
    if h == wt.HANDLE(-1).value:
        raise OSError(ctypes.get_last_error())
    return h


def seq(write):
    h = handle(write); t = time.time()
    for _ in range(SIZE // BIG):
        (k32.WriteFile if write else k32.ReadFile)(h, addr, BIG, ctypes.byref(n), None)
    k32.CloseHandle(h)
    return SIZE / 1e6 / (time.time() - t)


def rnd(write, seconds):
    h = handle(write); t = time.time(); ops = 0
    while time.time() - t < seconds:
        k32.SetFilePointerEx(h, random.randrange(SIZE // SMALL) * SMALL, None, 0)
        (k32.WriteFile if write else k32.ReadFile)(h, addr, SMALL, ctypes.byref(n), None)
        ops += 1
    k32.CloseHandle(h)
    el = time.time() - t
    return ops * SMALL / 1e6 / el, ops / el


try:
    print(f"Ecriture sequentielle : {seq(True):7.1f} Mo/s")
    print(f"Lecture sequentielle  : {seq(False):7.1f} Mo/s")
    mb, iops = rnd(True, 20)
    print(f"Ecriture 4 Ko aleatoire: {mb:7.3f} Mo/s ({iops:.0f} op/s)")
    mb, iops = rnd(False, 10)
    print(f"Lecture 4 Ko aleatoire : {mb:7.3f} Mo/s ({iops:.0f} op/s)")
finally:
    if os.path.exists(PATH):
        os.remove(PATH)
