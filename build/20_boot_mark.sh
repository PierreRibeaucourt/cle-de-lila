#!/bin/bash
# Install the "Ubuntu did start" service in the hidden persistence of disk.img (files go straight into
# the overlay's upper dir, like 18_welcome.sh), then test it in the VM: put the LILA-ATTEMPT mark in the
# image's last sector, boot through a qcow2 overlay, check the guest erased it, restore the image.
set -euo pipefail
W=/root/lila; IMG=$W/disk.img; M=/mnt/lila-pers; B=$(dirname "$0")
SP=/mnt/c/Users/pribe/AppData/Local/Temp/claude/c--Users-pribe-Desktop/3a0e3996-c0d9-498e-b244-95c999a7b0d4/scratchpad
L=$(losetup -f --show -o $((173144064 * 512)) --sizelimit $((67108864 * 512)) $IMG)
e2fsck -f -p $L; mkdir -p $M; mount $L $M
U=$M/upper
install -D -m 755 $SP/build/assets/lila-demarrage-ok $U/usr/local/sbin/lila-demarrage-ok
install -D -m 644 $SP/build/assets/lila-demarrage-ok.service $U/etc/systemd/system/lila-demarrage-ok.service
mkdir -p $U/etc/systemd/system/multi-user.target.wants
ln -sf /etc/systemd/system/lila-demarrage-ok.service $U/etc/systemd/system/multi-user.target.wants/lila-demarrage-ok.service
ls -l $U/usr/local/sbin/lila-demarrage-ok $U/etc/systemd/system/multi-user.target.wants/lila-demarrage-ok.service
umount $M; e2fsck -f -n $L | tail -1; losetup -d $L

LAST=$(( $(stat -c %s $IMG) / 512 - 1 ))
printf 'LILA-ATTEMPT' | dd of=$IMG bs=512 seek=$LAST conv=notrunc,sync status=none
rm -f $W/ov.qcow2; qemu-img create -q -f qcow2 -b $IMG -F raw $W/ov.qcow2
rm -f $W/qmon.sock; cp /usr/share/OVMF/OVMF_VARS_4M.ms.fd $W/vars.fd
qemu-system-x86_64 -daemonize -pidfile $W/qemu.pid -enable-kvm -machine q35,smm=on -cpu host -m 6144 -smp 4 \
  -global driver=cfi.pflash01,property=secure,value=on \
  -drive if=pflash,format=raw,unit=0,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.secboot.fd \
  -drive if=pflash,format=raw,unit=1,file=$W/vars.fd \
  -device qemu-xhci -drive if=none,id=key,format=qcow2,file=$W/ov.qcow2 \
  -device usb-storage,drive=key,removable=on \
  -vga virtio -display none -monitor unix:$W/qmon.sock,server,nowait -nic none
sleep 150
bash $B/06_vm.sh shot mark_desktop >/dev/null
bash $B/06_vm.sh stop >/dev/null; sleep 3
echo "image last sector before restore: $(dd if=$IMG bs=512 skip=$LAST count=1 status=none | tr -d '\0' | head -c 20)"
echo "guest last sector (overlay, read before the image is restored; zeros = erased by Ubuntu):"
qemu-io -f qcow2 -r -c "read -v $((LAST * 512)) 32" $W/ov.qcow2 | head -2
dd if=/dev/zero of=$IMG bs=512 seek=$LAST count=1 conv=notrunc status=none   # image back to normal
echo "image last sector after restore: [$(dd if=$IMG bs=512 skip=$LAST count=1 status=none | tr -d '\0' | head -c 20)]"
rm -f $W/ov.qcow2
