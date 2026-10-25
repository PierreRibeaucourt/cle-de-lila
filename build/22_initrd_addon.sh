#!/bin/bash
# Initrd add-on /casper/lila.img, v2 (replaces part 1 of 11_hidden_persist.sh): casper finds the hidden
# persistence without any race with udev. v1 probed the label through a temporary loop device and returned
# /dev/disk/by-label/writable; udev, handling that loop device's add/remove in parallel, could leave the
# link pointing at the removed loop ("mounting /dev/disk/by-label/writable on /cow failed").
# v2 reads the label in place (blkid -O), creates one loop device, waits for udev, and hands casper the
# loop device itself. Then copies lila.img into the image's boot partition (partition 1).
set -euo pipefail
W=/root/lila; IMG=$W/disk.img; P3S=173144064
echo "label read in place on the image: $(blkid -p -O $((P3S * 512)) -s LABEL -o value $IMG)"
A=$W/initrd-addon; rm -rf $A; mkdir -p $A/scripts
python3 - $W/initrd/main/scripts/casper-helpers $A/scripts/casper-helpers <<'PY'
import sys
src = open(sys.argv[1]).read()
hook = r'''
# Lila's key: the persistence ext4 lives in an area that is NOT listed in the partition table,
# so Windows never offers to format it. Its position is given by lila-persist=START:SIZE (sectors).
# Prints the loop device holding it (nothing if absent).
lila_hidden_persistence () {
    spec=$(sed -n 's/.*lila-persist=\([0-9]*:[0-9]*\).*/\1/p' /proc/cmdline)
    [ -n "$spec" ] || return 0
    start=$(( ${spec%%:*} * 512 )); size=$(( ${spec##*:} * 512 ))
    for sysblock in /sys/block/sd*; do
        [ -e "$sysblock/size" ] || continue
        [ $(( $(cat $sysblock/size) * 512 )) -ge $(( start + size )) ] || continue
        disk=/dev/${sysblock##*/}
        # label read in place: a temporary loop device would race with udev
        [ "$(blkid -p -O $start -s LABEL -o value "$disk" 2>/dev/null)" = "${1}" ] || continue
        for l in /sys/block/loop*/loop; do  # already set up by an earlier call
            if [ "$(cat $l/backing_file 2>/dev/null)" = "$disk" ] && [ "$(cat $l/offset)" = "$start" ]; then
                l=${l%/loop}
                echo /dev/${l##*/}
                return 0
            fi
        done
        loop=$(losetup -f --show -o $start --sizelimit $size "$disk") || return 0
        udevadm settle >&2
        mkdir -p /dev/disk/by-label
        ln -sf "$loop" "/dev/disk/by-label/${1}"
        echo "$loop"
        return 0
    done
}

'''
a = "find_cow_device() {\n    pers_label=\"${1}\"\n\n    udevadm settle\n"
assert a in src
src = src.replace(a, a + "\n    lila_dev=$(lila_hidden_persistence \"${pers_label}\")\n"
                         "    if [ -n \"${lila_dev}\" ]; then\n        echo \"${lila_dev}\"\n        return 0\n    fi\n", 1)
b = "find_or_create_persistent_partition () {\n"
assert b in src
src = src.replace(b, b + "    # Lila's key: never create a partition (the persistence is in unpartitioned space on purpose)\n    return\n", 1)
c = "root_persistence=\n"
assert c in src
src = src.replace(c, hook + c, 1)
open(sys.argv[2], "w").write(src)
PY
chmod 755 $A/scripts/casper-helpers
sh -n $A/scripts/casper-helpers && echo "syntax OK"
diff -u $W/initrd/main/scripts/casper-helpers $A/scripts/casper-helpers | grep '^[+-]' | grep -v '^+++\|^---' | head -50 || true
(cd $A && find . | cpio -o -H newc --quiet) > $W/lila.img
ls -l $W/lila.img
LOOP=$(losetup -fP --show $IMG); trap 'mountpoint -q /mnt/lila-esp && umount /mnt/lila-esp; losetup -d $LOOP' EXIT; sleep 1
mkdir -p /mnt/lila-esp; mount ${LOOP}p1 /mnt/lila-esp
cp $W/lila.img /mnt/lila-esp/casper/lila.img
cmp $W/lila.img /mnt/lila-esp/casper/lila.img && echo "lila.img installed on partition 1"
umount /mnt/lila-esp
fsck.vfat -n ${LOOP}p1 | tail -1
