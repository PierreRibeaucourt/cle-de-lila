#!/bin/bash
# Where could Ubuntu eject / stop the key at shutdown? Look in the live system's layers + persistence.
W=/root/lila; L=/mnt/lila-layers
mountpoint -q /mnt/lila-iso || mount -o loop,ro $W/iso/ubuntu-26.04.1-desktop-amd64.iso /mnt/lila-iso
for p in minimal:minimal standard:minimal.standard live:minimal.standard.live; do
  d=${p%%:*}; f=${p#*:}; mkdir -p $L/$d
  mountpoint -q $L/$d || mount -o loop,ro /mnt/lila-iso/casper/$f.squashfs $L/$d
done
for d in live standard minimal; do
  for f in usr/sbin/casper-stop sbin/casper-stop usr/lib/systemd/system/casper.service lib/systemd/system/casper.service; do
    [ -f $L/$d/$f ] && { echo "=== $d/$f"; cat $L/$d/$f; }
  done
done 2>/dev/null | head -120
grep -rl -E "eject|start.?stop|manage_(system_)?start_stop|manage_shutdown" $L/live/usr/lib/systemd/system-shutdown $L/live/usr/lib/udev/rules.d $L/standard/usr/lib/udev/rules.d $L/minimal/usr/lib/udev/rules.d 2>/dev/null | head
