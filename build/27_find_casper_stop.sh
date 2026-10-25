#!/bin/bash
# Which systemd unit runs casper-stop (the shutdown script that ejects the key)?
W=/root/lila; L=/mnt/lila-layers
mountpoint -q /mnt/lila-iso || mount -o loop,ro $W/iso/ubuntu-26.04.1-desktop-amd64.iso /mnt/lila-iso
for p in minimal:minimal standard:minimal.standard live:minimal.standard.live; do
  d=${p%%:*}; f=${p#*:}; mkdir -p $L/$d
  mountpoint -q $L/$d || mount -o loop,ro /mnt/lila-iso/casper/$f.squashfs $L/$d
done
for d in live standard minimal; do
  grep -rIl "casper-stop" $L/$d/usr/lib/systemd $L/$d/etc/systemd $L/$d/etc/init.d 2>/dev/null
done | while read f; do echo "=== $f"; cat "$f"; done
ls -la $L/live/usr/lib/systemd/system/*.wants/ 2>/dev/null | grep -i casper
grep -rIl "casper-stop\|casper.service" /root/lila/initrd/main/scripts 2>/dev/null
