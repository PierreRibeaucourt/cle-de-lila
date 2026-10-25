#!/bin/bash
# Check the boot entry written by "Démarrer sur Ubuntu.exe": inject it (aimed at MokManager, which only
# starts when the firmware follows the entry) as Boot0099 + BootNext into a fresh non-Secure-Boot OVMF,
# boot the key image and take screenshots. Usage: 17_vm_bootnext.sh HEX_OF_LOAD_OPTION
set -euo pipefail
B=$(dirname "$0"); W=/root/lila; V="bash $B/06_vm.sh"
G=8be4df61-93ca-11d2-aa0d-00e098032b8c
cat > $W/bootnext.json <<J
{"version": 2, "variables": [
 {"name": "Boot0099", "guid": "$G", "attr": 7, "data": "$1"},
 {"name": "BootNext", "guid": "$G", "attr": 7, "data": "9900"}]}
J
virt-fw-vars -i /usr/share/OVMF/OVMF_VARS_4M.fd --set-json $W/bootnext.json -o $W/vars.fd 2>&1 | tail -3
virt-fw-vars -i $W/vars.fd --print 2>/dev/null | grep -E "Boot0099|BootNext" || true
rm -f $W/qmon.sock
qemu-system-x86_64 -daemonize -pidfile $W/qemu.pid -enable-kvm -machine q35 -cpu host -m 4096 -smp 2 \
  -drive if=pflash,format=raw,unit=0,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
  -drive if=pflash,format=raw,unit=1,file=$W/vars.fd \
  -device qemu-xhci -drive if=none,id=key,format=raw,file=$W/disk.img,snapshot=on \
  -device usb-storage,drive=key,removable=on \
  -vga virtio -display none -monitor unix:$W/qmon.sock,server,nowait -nic none
for t in 4 8 14; do sleep $([ $t = 4 ] && echo 4 || echo 5); $V shot bootnext_${t}s; done
$V stop
