#!/bin/bash
# Boot the image N times in the Secure Boot VM and report, for each boot, whether the desktop came up
# (screen center not black) or the boot stopped in the initramfs shell (black screen with text).
B=$(dirname "$0"); W=/root/lila; N=${1:-4}
for i in $(seq 1 $N); do
  bash $B/06_vm.sh start >/dev/null; sleep 140
  printf 'screendump %s\n' $W/poll.ppm | socat - UNIX-CONNECT:$W/qmon.sock >/dev/null; sleep 1
  px=$(convert $W/poll.ppm -format '%[pixel:p{640,400}]' info:)
  bash $B/06_vm.sh shot boot_loop_$i >/dev/null
  bash $B/06_vm.sh stop >/dev/null; sleep 3
  echo "boot $i: center pixel $px"
done
