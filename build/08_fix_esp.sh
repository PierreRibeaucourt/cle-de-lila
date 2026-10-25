#!/bin/bash
# Apply the final GRUB menu/theme to the boot partition of the existing disk.img.
set -euo pipefail
S=$(dirname "$0")
LOOP=$(losetup -fP --show /root/lila/disk.img); sleep 1
trap 'umount /mnt/lila-esp 2>/dev/null; losetup -d $LOOP' EXIT
mkdir -p /mnt/lila-esp && mount ${LOOP}p2 /mnt/lila-esp
G=/mnt/lila-esp/boot/grub; T=$G/themes/lila
rm -f $G/fonts/titre.pf2 $G/fonts/menu.pf2 $G/fonts/petit.pf2 $T/*.pf2 $T/fond.jpg
convert -size 1920x1080 xc:'#2c001e' -font DejaVu-Sans-Bold -pointsize 104 -fill white \
        -gravity north -annotate +0+250 'Bienvenue Lila' $T/fond.png
cp $S/assets/theme.txt $T/theme.txt
cp $S/assets/grub.cfg $G/grub.cfg
ls -la $T $G/fonts; cat $G/grub.cfg | head -12
