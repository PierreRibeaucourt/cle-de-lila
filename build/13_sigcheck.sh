#!/bin/bash
# Inspect the Authenticode signatures of the boot chain on the image's ESP, and the certs in the VM's Secure Boot db.
W=/root/lila; M=$W/mnt_sig; mkdir -p $M
command -v sbverify >/dev/null || DEBIAN_FRONTEND=noninteractive apt-get install -y -qq sbsigntool python3-virt-firmware >/dev/null 2>&1
LOOP=$(losetup -f --show -r -o $((158464000*512)) --sizelimit $((14680064*512)) $W/disk.img)
mount -r $LOOP $M
for f in bootx64.efi mmx64.efi grubx64.efi; do
  echo "=== $f"; sbverify --list $M/EFI/BOOT/$f 2>&1 | grep -E 'signature|subject|issuer'
done
umount $M; losetup -d $LOOP
echo "=== VM db (OVMF_VARS_4M.ms.fd)"
virt-fw-vars -i /usr/share/OVMF/OVMF_VARS_4M.ms.fd --print 2>/dev/null | grep -i -E 'name|subject|CN=' | head -30
