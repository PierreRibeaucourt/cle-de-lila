#!/bin/bash
# Test the "Ubuntu did start" service: put LILA-ATTEMPT in the image's last sector, boot the usual
# Secure Boot VM (snapshot=on), then read the guest's view of that sector through QEMU's monitor
# (qemu-io), and restore the image. Zeros = Ubuntu erased the mark.
set -uo pipefail
W=/root/lila; IMG=$W/disk.img; B=$(dirname "$0")
LAST=$(( $(stat -c %s $IMG) / 512 - 1 ))
printf 'LILA-ATTEMPT' | dd of=$IMG bs=512 seek=$LAST conv=notrunc,sync status=none
bash $B/06_vm.sh start >/dev/null
for t in 20 150; do
  sleep $([ $t = 20 ] && echo 20 || echo 130)
  echo "after ${t}s:"
  printf 'qemu-io key "read -v %d 16"\n' $((LAST * 512)) | socat - UNIX-CONNECT:$W/qmon.sock | grep -a ':  ' | head -1
done
bash $B/06_vm.sh shot mark_test >/dev/null
bash $B/06_vm.sh stop >/dev/null; sleep 2
dd if=/dev/zero of=$IMG bs=512 seek=$LAST count=1 conv=notrunc status=none
echo "image restored: [$(dd if=$IMG bs=512 skip=$LAST count=1 status=none | tr -d '\0')]"
