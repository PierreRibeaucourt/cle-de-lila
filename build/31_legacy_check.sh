#!/bin/bash
# Can the key also boot on PCs in legacy BIOS (CSM) mode? Look for BIOS GRUB files in the ISO / boot
# partition, and for the tools to install GRUB i386-pc in WSL.
W=/root/lila
mountpoint -q /mnt/lila-iso || mount -o loop,ro $W/iso/ubuntu-26.04.1-desktop-amd64.iso /mnt/lila-iso
echo "ISO boot/grub: $(ls /mnt/lila-iso/boot/grub | tr '\n' ' ')"
ls -d /mnt/lila-iso/boot/grub/i386-pc 2>/dev/null && ls /mnt/lila-iso/boot/grub/i386-pc | wc -l
xorriso -indev $W/iso/ubuntu-26.04.1-desktop-amd64.iso -report_el_torito plain 2>/dev/null | grep -i -E "boot|platform|img" | head
LOOP=$(losetup -fP --show -r $W/disk.img); sleep 1; mkdir -p /mnt/k1; mount -r ${LOOP}p1 /mnt/k1
echo "key boot/grub: $(ls /mnt/k1/boot/grub | tr '\n' ' ')"; ls /mnt/k1/boot/grub/fonts 2>/dev/null
umount /mnt/k1; losetup -d $LOOP
dpkg -l grub-pc-bin 2>/dev/null | tail -1; ls /usr/lib/grub/ 2>/dev/null
dd if=$W/disk.img bs=446 count=1 status=none | tr -d '\0' | wc -c
