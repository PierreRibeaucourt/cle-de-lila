#!/bin/bash
# Make the key hybrid: besides UEFI, it also starts on PCs in legacy BIOS mode ("Legacy" or "Legacy+UEFI",
# e.g. an MSI B250I from 2017 that fell back to legacy boot: "Reboot and select proper boot device").
# GRUB i386-pc goes into the MBR boot code (partition table and disk signature kept) and the free first MiB,
# its modules into /boot/grub/i386-pc of the boot partition; both modes share /boot/grub/grub.cfg.
set -euo pipefail
W=/root/lila; IMG=$W/disk.img; M=/mnt/lila-esp
SP=/mnt/c/Users/pribe/AppData/Local/Temp/claude/c--Users-pribe-Desktop/3a0e3996-c0d9-498e-b244-95c999a7b0d4/scratchpad
before=$(sfdisk -d $IMG; dd if=$IMG bs=1 skip=440 count=6 status=none | xxd -p)
LOOP=$(losetup -fP --show $IMG); trap 'mountpoint -q $M && umount $M; losetup -d $LOOP' EXIT; sleep 1
mkdir -p $M; mount ${LOOP}p1 $M
grub-install --target=i386-pc --boot-directory=$M/boot --modules="part_msdos fat" --no-floppy $LOOP
install -m 644 $SP/build/assets/grub.cfg $M/boot/grub/grub.cfg
ls $M/boot/grub/; ls $M/boot/grub/i386-pc | wc -l
umount $M
fsck.vfat -n ${LOOP}p1 | tail -1
after=$(sfdisk -d $IMG; dd if=$IMG bs=1 skip=440 count=6 status=none | xxd -p)
[ "$before" = "$after" ] && echo "partition table and disk signature unchanged" || { echo "TABLE CHANGED"; diff <(echo "$before") <(echo "$after"); exit 1; }
echo "MBR boot code: $(dd if=$IMG bs=440 count=1 status=none | tr -d '\0' | wc -c) non-zero bytes; used gap: $(dd if=$IMG bs=512 skip=1 count=2047 status=none | tr -d '\0' | wc -c) bytes"
