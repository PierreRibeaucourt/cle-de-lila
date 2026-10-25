#!/bin/bash
# Reboot test with timing: create a file, reboot, show shutdown messages (Esc hides the splash),
# measure how long until the GRUB menu is back, then check the file survived.
B=$(dirname "$0"); V="bash $B/06_vm.sh"; W=/root/lila
$V start >/dev/null; sleep 170
$V key ret; sleep 3; $V key ctrl-alt-t; sleep 6
$V key t o u c h spc p r e u v e ret; sleep 2
$V key r e b o o t ret
t0=$(date +%s); n=0
while :; do
  sleep 2
  printf 'screendump %s\n' $W/poll.ppm | socat - UNIX-CONNECT:$W/qmon.sock >/dev/null; sleep 0.5
  px=$(convert $W/poll.ppm -format '%[pixel:p{10,10}]' info: 2>/dev/null)
  el=$(( $(date +%s) - t0 ))
  case "$px" in *"44,0,30"*) echo "GRUB back after ${el}s"; break;; esac
  $V key esc   # only while shutting down: Esc on the GRUB menu would open its console
  n=$((n+1)); [ $((n % 4)) = 0 ] && $V shot "shutdown_${el}s" >/dev/null
  [ $el -gt 300 ] && { echo "no GRUB after 300s"; break; }
done
sleep 170
$V key ctrl-alt-t; sleep 6
$V key l s ret; sleep 2
$V shot after_reboot >/dev/null; $V stop >/dev/null; echo done
