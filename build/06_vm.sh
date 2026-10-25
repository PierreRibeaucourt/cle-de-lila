#!/bin/bash
# Boot the key image in a Secure Boot UEFI VM (changes discarded: snapshot=on).
#   06_vm.sh start | shot NAME | key KEYS... | type TEXT | stop
set -uo pipefail
W=/root/lila
SOCK=$W/qmon.sock
OUT=/mnt/c/Users/pribe/AppData/Local/Temp/claude/c--Users-pribe-Desktop/3a0e3996-c0d9-498e-b244-95c999a7b0d4/scratchpad/shots
mon() { printf '%s\n' "$1" | socat - UNIX-CONNECT:$SOCK >/dev/null; }

case "$1" in
start)
  command -v socat >/dev/null || DEBIAN_FRONTEND=noninteractive apt-get install -y -qq socat >/dev/null
  cp /usr/share/OVMF/OVMF_VARS_4M.ms.fd $W/vars.fd
  rm -f $SOCK
  # -daemonize: QEMU must outlive this wsl.exe session (it exits on SIGHUP otherwise)
  qemu-system-x86_64 -daemonize -pidfile $W/qemu.pid -enable-kvm -machine q35,smm=on -cpu host -m 6144 -smp 4 \
    -global driver=cfi.pflash01,property=secure,value=on \
    -drive if=pflash,format=raw,unit=0,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.secboot.fd \
    -drive if=pflash,format=raw,unit=1,file=$W/vars.fd \
    -device qemu-xhci -drive if=none,id=key,format=raw,file=$W/disk.img,snapshot=on \
    -device usb-storage,drive=key,removable=on \
    -vga virtio -display none -monitor unix:$SOCK,server,nowait \
    -nic user,model=virtio-net-pci > $W/qemu.log 2>&1
  cat $W/qemu.log; echo "started pid $(cat $W/qemu.pid)";;
shot)
  mkdir -p $OUT
  mon "screendump $W/shot.ppm"; sleep 1
  convert $W/shot.ppm -resize '1280x1280>' "$OUT/$2.png" && echo "$OUT/$2.png";;
key)
  shift; for k in "$@"; do mon "sendkey $k"; sleep 0.3; done;;
type)
  # type plain lowercase text / digits / spaces / dash / dot / slash
  echo -n "$2" | fold -w1 | while IFS= read -r c; do
    case "$c" in
      " ") k=spc;; "-") k=minus;; ".") k=dot;; "/") k=slash;; *) k="$c";;
    esac
    mon "sendkey $k"; sleep 0.08
  done;;
stop)
  mon "quit"; echo stopped;;
esac
