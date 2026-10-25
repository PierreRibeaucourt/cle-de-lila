#!/bin/bash
# Some firmware (Acer/Insyde: "System doesn't have any USB boot option", "Linpus lite boot failed")
# only look for \EFI\BOOT\BOOTX64.EFI on the FIRST partition of a USB key. Put the boot partition
# (FAT32 UBUNTU) first, at 1 MiB, like a Windows install key; LILA (exFAT) follows it. The hidden
# persistence area does not move, so grub.cfg (lila-persist=…) and the persistence stay as they are.
set -euo pipefail
W=/root/lila; IMG=$W/disk.img; S=512
OLD_ESP_S=158464000; ESP_L=14680064; P3S=173144064
NEW_ESP_S=2048; NEW_LILA_S=$((NEW_ESP_S + ESP_L)); NEW_LILA_L=$((P3S - NEW_LILA_S))
F=$W/lila_files; M=/mnt/lila-swap; LOOP=

cleanup() {
  mountpoint -q $M && umount $M
  [ -n "$LOOP" ] && losetup -d $LOOP
  return 0
}
trap cleanup EXIT

# --- 0. only run on the current layout (LILA first, UBUNTU second)
sfdisk -d $IMG
sfdisk -d $IMG | grep -q "start= *$OLD_ESP_S, size= *$ESP_L, type=c, bootable" || { echo "unexpected layout"; exit 1; }
ID=$(sfdisk --disk-id $IMG)

# --- 1. keep LILA's files
rm -rf $F; mkdir -p $F $M
LOOP=$(losetup -fP --show $IMG); sleep 1
mount.exfat-fuse -o ro ${LOOP}p1 $M
cp -p $M/* $F/
ls -l $F
umount $M; losetup -d $LOOP; LOOP=

# --- 2. boot partition: byte copy to 1 MiB (tested filesystem, unchanged), then fix its BPB
#        "hidden sectors" (= partition start) in the boot sector and in its backup copy
dd if=$IMG of=$IMG bs=4M iflag=skip_bytes,count_bytes oflag=seek_bytes conv=notrunc status=none \
   skip=$((OLD_ESP_S * S)) seek=$((NEW_ESP_S * S)) count=$((ESP_L * S))
python3 - $IMG $((NEW_ESP_S * S)) $NEW_ESP_S <<'PY'
import struct, sys
img, off, start = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
with open(img, "r+b") as f:
    f.seek(off); bs = f.read(512)
    assert bs[3:11] == b"mkfs.fat" and bs[510:] == b"\x55\xaa"
    backup = struct.unpack_from("<H", bs, 0x32)[0]
    for sec in (0, backup):
        f.seek(off + sec * 512 + 0x1C); f.write(struct.pack("<I", start))
    print("hidden sectors ->", start, "(boot sectors 0 and", backup, ")")
PY

# --- 3. free the rest (old LILA tail + old boot partition) so the new exFAT starts clean
fallocate -p -o $((NEW_LILA_S * S)) -l $((NEW_LILA_L * S)) $IMG

# --- 4. partition table: UBUNTU first (active), then LILA; persistence still unlisted
sfdisk -q --wipe never $IMG <<EOF
label: dos
label-id: $ID
unit: sectors
start=$NEW_ESP_S, size=$ESP_L, type=c, bootable
start=$NEW_LILA_S, size=$NEW_LILA_L, type=7
EOF
sfdisk -d $IMG

# --- 5. new LILA (exFAT) with the same files
LOOP=$(losetup -fP --show $IMG); sleep 1
mkfs.exfat -q -L LILA ${LOOP}p2 >/dev/null
mount.exfat-fuse ${LOOP}p2 $M
cp -p $F/* $M/
ls -l $M
umount $M

# --- 6. checks
fsck.vfat -n ${LOOP}p1 | tail -2
fsck.exfat -n ${LOOP}p2 | tail -2
blkid ${LOOP}p1 ${LOOP}p2
echo "persistence area: $(blkid -p -s LABEL -s TYPE -o export --offset $((P3S * S)) $IMG | tr '\n' ' ')"
mount -o ro ${LOOP}p1 $M
ls $M/EFI/BOOT/ $M/casper/ | tr '\n' ' '; echo
grep -c lila-persist $M/boot/grub/grub.cfg
umount $M
