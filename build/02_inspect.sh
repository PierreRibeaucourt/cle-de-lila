#!/bin/bash
# Inspect the Ubuntu ISO: boot config, squashfs layers, casper persistence/user handling.
set -uo pipefail
ISO=/root/lila/iso/ubuntu-26.04.1-desktop-amd64.iso
M=/mnt/lila-iso
mkdir -p $M
mountpoint -q $M || mount -o loop,ro $ISO $M
echo "=== top level"; ls -la $M
echo "=== casper"; ls -la $M/casper
echo "=== EFI"; find $M/EFI -type f | head; ls -la $M/boot/grub 2>/dev/null
echo "=== grub.cfg"; cat $M/boot/grub/grub.cfg
echo "=== install-sources"; cat $M/casper/install-sources.yaml 2>/dev/null | head -60
# Unpack initrd to look at casper scripts
W=/root/lila/initrd; rm -rf $W; mkdir -p $W
cd $W && unmkinitramfs $M/casper/initrd* . 2>/dev/null; ls
echo "=== casper scripts"; ls main/scripts/casper-bottom 2>/dev/null | head -60
