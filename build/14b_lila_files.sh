#!/bin/bash
# Refill LILA (partition 2 after 14_esp_first.sh) with the files currently on the real key
# (copied from Windows into scratchpad/lila_files): fresh exFAT, same files and dates.
set -euo pipefail
W=/root/lila; IMG=$W/disk.img; M=/mnt/lila-swap
SRC=/mnt/c/Users/pribe/AppData/Local/Temp/claude/c--Users-pribe-Desktop/3a0e3996-c0d9-498e-b244-95c999a7b0d4/scratchpad/lila_files
LOOP=$(losetup -fP --show $IMG); trap 'mountpoint -q $M && umount $M; losetup -d $LOOP' EXIT; sleep 1
[ "$(blkid -s LABEL -o value ${LOOP}p2)" = LILA ] || { echo "p2 is not LILA"; exit 1; }
fallocate -p -o $((14682112 * 512)) -l $((158461952 * 512)) $IMG
mkfs.exfat -q -L LILA ${LOOP}p2 >/dev/null
mount.exfat-fuse ${LOOP}p2 $M
cp -p "$SRC"/* $M/
ls -l --time-style=+%F_%T $M
umount $M
fsck.exfat -n ${LOOP}p2 | tail -1
