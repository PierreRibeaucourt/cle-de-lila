#!/bin/bash
# Install the casper.service drop-in (no eject at power-off, eject kept at reboot) in the hidden persistence
# of disk.img, then check both cases with 28_eject_test.sh: power-off → tray closed, reboot → tray open.
set -euo pipefail
W=/root/lila; IMG=$W/disk.img; M=/mnt/lila-pers; B=$(dirname "$0")
SP=/mnt/c/Users/pribe/AppData/Local/Temp/claude/c--Users-pribe-Desktop/3a0e3996-c0d9-498e-b244-95c999a7b0d4/scratchpad
L=$(losetup -f --show -o $((173144064 * 512)) --sizelimit $((67108864 * 512)) $IMG)
e2fsck -f -p $L; mkdir -p $M; mount $L $M
install -D -m 644 $SP/build/assets/casper-sans-ejection.conf $M/upper/etc/systemd/system/casper.service.d/lila-sans-ejection.conf
cat $M/upper/etc/systemd/system/casper.service.d/lila-sans-ejection.conf | grep ExecStart
umount $M; e2fsck -f -n $L | tail -1; losetup -d $L
bash $B/28_eject_test.sh poweroff
bash $B/28_eject_test.sh reboot
