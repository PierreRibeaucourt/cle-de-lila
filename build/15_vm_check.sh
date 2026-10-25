#!/bin/bash
# Boot the image in the Secure Boot VM: GRUB screen, desktop, then lsblk in a terminal
# (boot partition = /cdrom, LILA = /media/LILA, persistence = loop device on /var/lib/casper-rw…).
B=$(dirname "$0"); V="bash $B/06_vm.sh"
$V start >/dev/null; sleep 7
$V shot espfirst_grub; sleep 163
$V shot espfirst_desktop
$V key ret; sleep 3; $V key ctrl-alt-t; sleep 6
$V key l s b l k ret; sleep 2
$V key d f spc shift-h ret; sleep 2
$V shot espfirst_lsblk; $V stop >/dev/null; echo done
