#!/bin/bash
# Boot the key image on a legacy BIOS (SeaBIOS, no UEFI at all), like a PC in "Legacy" mode:
# screenshots of the GRUB menu and of the desktop (persistence: welcome window, apps).
B=$(dirname "$0"); W=/root/lila; V="bash $B/06_vm.sh"
rm -f $W/qmon.sock
qemu-system-x86_64 -daemonize -pidfile $W/qemu.pid -enable-kvm -machine q35 -cpu host -m 6144 -smp 4 \
  -device qemu-xhci -drive if=none,id=key,format=raw,file=$W/disk.img,snapshot=on \
  -device usb-storage,drive=key,removable=on,bootindex=0 \
  -vga virtio -display none -monitor unix:$W/qmon.sock,server,nowait -nic none
sleep 3; $V shot legacy_grub_3s; sleep 2; $V shot legacy_grub_5s
sleep 150; $V shot legacy_desktop
$V stop >/dev/null
