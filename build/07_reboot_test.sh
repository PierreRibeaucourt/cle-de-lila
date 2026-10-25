#!/bin/bash
# Persistence test: create a file, reboot, catch the GRUB menu to test font loading
# from the GRUB console, then let Ubuntu boot again.
B=$(dirname "$0"); V="bash $B/06_vm.sh"; W=/root/lila
$V key t o u c h spc p r e u v e ret; sleep 2
$V key r e b o o t ret
# wait for the GRUB menu (theme background #2c001e)
for i in $(seq 1 120); do
  printf 'screendump %s\n' $W/poll.ppm | socat - UNIX-CONNECT:$W/qmon.sock >/dev/null; sleep 0.5
  px=$(convert $W/poll.ppm -format '%[pixel:p{10,10}]' info: 2>/dev/null)
  case "$px" in *"44,0,30"*) echo "grub after ${i}s"; break;; esac
  sleep 0.5
done
$V key c; sleep 1
# GRUB console uses a US keymap
$V type "loadfont /boot/grub/themes/lila/titre.pf2"; $V key ret; sleep 1
$V type "lsfonts"; $V key ret; sleep 1
$V type "ls /boot/grub/themes/lila/"; $V key ret; sleep 1
$V shot grub_console >/dev/null
$V key esc; sleep 1; $V key ret
sleep 150
$V shot reboot_desktop >/dev/null
$V key ctrl-alt-t; sleep 6
$V key l s spc minus l ret; sleep 2
$V shot reboot_term >/dev/null
echo done
