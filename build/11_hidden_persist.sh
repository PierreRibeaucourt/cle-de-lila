#!/bin/bash
# Take the persistence area out of the partition table so that NO Windows version ever sees an
# unreadable volume ("Vous devez formater…"). Windows then sees two normal drives (LILA exFAT,
# UBUNTU FAT32) and 32 GiB of "unallocated" space. Ubuntu finds the persistence through a small
# initrd add-on (/casper/lila.img) that loop-mounts the area given by lila-persist=START:SIZE.
set -euo pipefail
S=$(dirname "$0")
W=/root/lila; IMG=$W/disk.img
P1S=2048; P2S=158464000; P2L=14680064; P3S=173144064; P3L=67108864
P1L=$((P2S - P1S))

# --- 1. patched casper-helpers, packed as an extra cpio appended after the stock initrd
A=$W/initrd-addon; rm -rf $A; mkdir -p $A/scripts
python3 - $W/initrd/main/scripts/casper-helpers $A/scripts/casper-helpers <<'PY'
import sys
src = open(sys.argv[1]).read()
hook = r'''
# Lila's key: the persistence ext4 lives in an area that is NOT listed in the partition table,
# so Windows never offers to format it. Its position is given by lila-persist=START:SIZE (sectors).
lila_hidden_persistence () {
    [ -e "/dev/disk/by-label/${1}" ] && return 0
    spec=$(sed -n 's/.*lila-persist=\([0-9]*:[0-9]*\).*/\1/p' /proc/cmdline)
    [ -n "$spec" ] || return 0
    start=$(( ${spec%%:*} * 512 )); size=$(( ${spec##*:} * 512 ))
    for sysblock in /sys/block/sd*; do
        [ -e "$sysblock/size" ] || continue
        [ $(( $(cat $sysblock/size) * 512 )) -ge $(( start + size )) ] || continue
        disk=/dev/${sysblock##*/}
        probe=$(losetup -f --show -r -o $start --sizelimit $size "$disk" 2>/dev/null) || continue
        label=$(blkid -p -s LABEL -o value "$probe" 2>/dev/null)
        losetup -d "$probe"
        if [ "$label" = "${1}" ]; then
            loop=$(losetup -f --show -o $start --sizelimit $size "$disk") || return 0
            mkdir -p /dev/disk/by-label
            ln -sf "$loop" "/dev/disk/by-label/${1}"
            return 0
        fi
    done
}

'''
a = "find_cow_device() {\n    pers_label=\"${1}\"\n\n    udevadm settle\n"
assert a in src
src = src.replace(a, a + "\n    lila_hidden_persistence \"${pers_label}\"\n", 1)
b = "find_or_create_persistent_partition () {\n"
assert b in src
src = src.replace(b, b + "    # Lila's key: never create a partition (the persistence is in unpartitioned space on purpose)\n    return\n", 1)
c = "root_persistence=\n"
assert c in src
src = src.replace(c, hook + c, 1)
open(sys.argv[2], "w").write(src)
PY
chmod 755 $A/scripts/casper-helpers
diff -u $W/initrd/main/scripts/casper-helpers $A/scripts/casper-helpers | head -60 || true
(cd $A && find . | cpio -o -H newc --quiet) > $W/lila.img
ls -l $W/lila.img

# --- 2. boot partition: add-on + kernel parameter
LOOP=$(losetup -fP --show $IMG); sleep 1
mkdir -p /mnt/lila-esp; mount ${LOOP}p2 /mnt/lila-esp
cp $W/lila.img /mnt/lila-esp/casper/lila.img
cp $S/assets/grub.cfg /mnt/lila-esp/boot/grub/grub.cfg
grep -n -E "initrd|lila-persist" /mnt/lila-esp/boot/grub/grub.cfg
umount /mnt/lila-esp; losetup -d $LOOP

# --- 3. partition table: plain MBR, LILA (exFAT) + UBUNTU (FAT32, active), persistence unlisted
SECTORS=$(( $(stat -c %s $IMG) / 512 ))
dd if=/dev/zero of=$IMG bs=512 seek=1 count=33 conv=notrunc status=none                 # primary GPT
dd if=/dev/zero of=$IMG bs=512 seek=$((SECTORS - 33)) count=33 conv=notrunc status=none # backup GPT
dd if=/dev/zero of=$IMG bs=446 count=1 conv=notrunc status=none                         # boot code
sfdisk -q --wipe never $IMG <<EOF
label: dos
unit: sectors
start=$P1S, size=$P1L, type=7
start=$P2S, size=$P2L, type=c, bootable
EOF
sfdisk -d $IMG
LOOP=$(losetup -fP --show $IMG); sleep 1
blkid ${LOOP}p1 ${LOOP}p2
echo "persistence area: $(blkid -p -s LABEL -s TYPE -o export --offset $((P3S * 512)) $IMG | tr '\n' ' ')"
losetup -d $LOOP
