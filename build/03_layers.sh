#!/bin/bash
# Mount the three live squashfs layers read-only as one overlay to inspect the live system.
set -uo pipefail
mkdir -p /mnt/lila-iso
mountpoint -q /mnt/lila-iso || mount -o loop,ro /root/lila/iso/ubuntu-26.04.1-desktop-amd64.iso /mnt/lila-iso
C=/mnt/lila-iso/casper
L=/mnt/lila-layers
mkdir -p $L/minimal $L/standard $L/live $L/merged
for p in minimal:minimal standard:minimal.standard live:minimal.standard.live; do
  d=${p%%:*}; f=${p#*:}
  mountpoint -q $L/$d || mount -o loop,ro $C/$f.squashfs $L/$d
done
mountpoint -q $L/merged || mount -t overlay overlay -o ro,lowerdir=$L/live:$L/standard:$L/minimal $L/merged
R=$L/merged
echo "=== autostart"; ls $R/etc/xdg/autostart/
echo "=== snaps seeded"; ls $R/var/lib/snapd/seed/snaps/ 2>/dev/null
echo "=== installer bits"; grep -rl -i "bootstrap\|ubuntu-desktop-provision\|installer" $R/etc/xdg/autostart/ $R/usr/lib/systemd/user/ 2>/dev/null | head
echo "=== gdm custom.conf"; cat $R/etc/gdm3/custom.conf 2>/dev/null | grep -v '^#' | grep .
echo "=== lang packs"; ls $R/usr/share/locale-langpack/ 2>/dev/null | head; ls $R/usr/share/locale-langpack 2>/dev/null | grep -c . ; ls $R/usr/share/locale/fr/LC_MESSAGES 2>/dev/null | wc -l
echo "=== kernel"; ls $R/boot $R/usr/lib/modules
echo "=== apt sources"; cat $R/etc/apt/sources.list.d/*.sources 2>/dev/null | head -20
echo "=== firefox"; ls $R/usr/bin/firefox $R/snap 2>&1 | head
echo "=== release"; cat $R/etc/os-release | head -3
