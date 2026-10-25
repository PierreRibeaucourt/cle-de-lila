#!/bin/bash
# Does Ubuntu eject the key when it powers off (or reboots)? Boot the image (Secure Boot VM, snapshot=on,
# -no-shutdown so QEMU survives the guest's power-off; -no-reboot turns a reboot into one), run the command
# from a terminal, then ask QEMU for the key's tray state:
# "tray open" = the guest ejected the key (what makes it invisible to Windows until unplugged).
# usage: 28_eject_test.sh [poweroff|reboot]
B=$(dirname "$0"); W=/root/lila; V="bash $B/06_vm.sh"; CMD=${1:-poweroff}
case $CMD in
  poweroff) KEYS="p o z e r o f f"; EXTRA= ;;   # "poweroff" on the guest's AZERTY keyboard
  reboot) KEYS="r e b o o t"; EXTRA=-no-reboot ;;
esac
mon() { printf '%s\n' "$1" | socat -t2 - UNIX-CONNECT:$W/qmon.sock | tr -d '\r' | grep -a -E "^key|[Tt]ray|Removable|VM status"; }
rm -f $W/qmon.sock; cp /usr/share/OVMF/OVMF_VARS_4M.ms.fd $W/vars.fd
qemu-system-x86_64 -daemonize -pidfile $W/qemu.pid -enable-kvm -machine q35,smm=on -cpu host -m 6144 -smp 4 -no-shutdown $EXTRA \
  -global driver=cfi.pflash01,property=secure,value=on \
  -drive if=pflash,format=raw,unit=0,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.secboot.fd \
  -drive if=pflash,format=raw,unit=1,file=$W/vars.fd \
  -device qemu-xhci -drive if=none,id=key,format=raw,file=$W/disk.img,snapshot=on \
  -device usb-storage,drive=key,removable=on \
  -vga virtio -display none -monitor unix:$W/qmon.sock,server,nowait -nic none
sleep 170
echo "before $CMD:"; mon "info block key"
$V key ret; sleep 3; $V key ctrl-alt-t; sleep 6
$V key $KEYS ret
sleep 60
$V shot eject_after_$CMD >/dev/null
echo "after $CMD:"; mon "info block key"; mon "info status"
$V stop >/dev/null
