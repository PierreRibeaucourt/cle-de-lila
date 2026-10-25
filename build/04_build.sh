#!/bin/bash
# Build a byte-exact image of Lila's key (same size as the real Lexar) in WSL:
#   P1 LILA  exFAT  (Windows + Ubuntu shared files)
#   P2 UBUNTU   FAT32 ESP, active (Ubuntu ISO content + custom GRUB menu/theme)
#   P3 writable ext4 (casper persistence, pre-filled from a chroot)
set -euo pipefail
S=/mnt/c/Users/pribe/AppData/Local/Temp/claude/c--Users-pribe-Desktop/3a0e3996-c0d9-498e-b244-95c999a7b0d4/scratchpad/build
W=/root/lila
ISO=$W/iso/ubuntu-26.04.1-desktop-amd64.iso
IMG=$W/disk.img
DISK_BYTES=123009761280            # exact size of the SanDisk key (Get-Disk)
P1_START=2048
P2_START=158464000; P2_SIZE=14680064   # 7 GiB
P3_START=173144064; P3_SIZE=67108864   # 32 GiB, ends 256 KiB before the end of the disk
P1_SIZE=$((P2_START - P1_START))

export DEBIAN_FRONTEND=noninteractive
apt-get install -y -qq imagemagick fonts-dejavu-core rsync exfat-fuse python3 >/dev/null

ROOT=/mnt/lila-root
cleanup() {
  set +e
  for m in $ROOT/tmp $ROOT/cdrom $ROOT/run $ROOT/dev/pts $ROOT/dev $ROOT/sys $ROOT/proc $ROOT \
           /mnt/lila-pers /mnt/lila-esp /mnt/lila-travail; do
    mountpoint -q $m && umount -l $m
  done
  [ -n "${LOOP:-}" ] && losetup -d $LOOP
}
trap cleanup EXIT

echo "== disk image"
rm -f $IMG; truncate -s $DISK_BYTES $IMG
sfdisk -q $IMG <<EOF
label: dos
unit: sectors
start=$P1_START, size=$P1_SIZE, type=7
start=$P2_START, size=$P2_SIZE, type=ef, bootable
start=$P3_START, size=$P3_SIZE, type=83
EOF
LOOP=$(losetup -fP --show $IMG)
sleep 1
mkfs.exfat -q -L LILA ${LOOP}p1 >/dev/null
mkfs.vfat -F 32 -n UBUNTU ${LOOP}p2 >/dev/null
mkfs.ext4 -q -L writable -m 0 -E lazy_itable_init=0,lazy_journal_init=0,nodiscard ${LOOP}p3

echo "== ISO + layers"
mkdir -p /mnt/lila-iso /mnt/lila-layers/{minimal,standard,live}
mountpoint -q /mnt/lila-iso || mount -o loop,ro $ISO /mnt/lila-iso
C=/mnt/lila-iso/casper
for p in minimal:minimal standard:minimal.standard live:minimal.standard.live; do
  d=${p%%:*}; f=${p#*:}
  mountpoint -q /mnt/lila-layers/$d || mount -o loop,ro $C/$f.squashfs /mnt/lila-layers/$d
done

echo "== boot partition"
mkdir -p /mnt/lila-esp && mount ${LOOP}p2 /mnt/lila-esp
rsync -r --exclude=/ubuntu --exclude=/boot.catalog /mnt/lila-iso/ /mnt/lila-esp/ 2>&1 | grep -v "skipping non-regular" || true
T=/mnt/lila-esp/boot/grub/themes/lila; mkdir -p $T
# Secure Boot GRUB refuses custom fonts but accepts images: the title is drawn into the background
convert -size 1920x1080 xc:'#2c001e' -font DejaVu-Sans-Bold -pointsize 104 -fill white \
        -gravity north -annotate +0+250 'Bienvenue Lila' $T/fond.png
cp $S/assets/theme.txt $T/theme.txt
cp $S/assets/grub.cfg /mnt/lila-esp/boot/grub/grub.cfg
df -h /mnt/lila-esp | tail -1
umount /mnt/lila-esp

echo "== LILA partition"
mkdir -p /mnt/lila-travail && mount.exfat-fuse ${LOOP}p1 /mnt/lila-travail
{ printf '\xEF\xBB\xBF'; sed 's/$/\r/' $S/assets/Bienvenue.txt; } > "/mnt/lila-travail/LISEZ-MOI.txt"
# small Windows program with the Ubuntu icon (built by csc from assets/DemarrerUbuntu.cs)
cp "$S/assets/Démarrer sur Ubuntu.exe" "/mnt/lila-travail/Démarrer sur Ubuntu.exe"
cp $S/assets/memo.pdf "/mnt/lila-travail/Mémo électronique & Linux.pdf"
ls -la /mnt/lila-travail
umount /mnt/lila-travail

echo "== persistence (chroot)"
mkdir -p /mnt/lila-pers && mount ${LOOP}p3 /mnt/lila-pers
mkdir -p /mnt/lila-pers/upper /mnt/lila-pers/work
mkdir -p $ROOT
L=/mnt/lila-layers
mount -t overlay overlay \
  -o lowerdir=$L/live:$L/standard:$L/minimal,upperdir=/mnt/lila-pers/upper,workdir=/mnt/lila-pers/work,redirect_dir=off,index=off,metacopy=off \
  $ROOT
mount -t proc proc $ROOT/proc
mount --rbind /sys $ROOT/sys
mount --bind /dev $ROOT/dev
mount -t devpts devpts $ROOT/dev/pts
mount -t tmpfs tmpfs $ROOT/run
mount -t tmpfs tmpfs $ROOT/tmp
mkdir -p $ROOT/cdrom && mount --bind /mnt/lila-iso $ROOT/cdrom
mkdir -p $ROOT/run/systemd/resolve
grep -E '^nameserver' /etc/resolv.conf > $ROOT/run/systemd/resolve/stub-resolv.conf
cp -r $S/assets $ROOT/tmp/assets
cp $S/chroot_setup.sh $ROOT/tmp/assets/
chroot $ROOT /bin/bash /tmp/assets/chroot_setup.sh
chroot $ROOT /bin/bash -c 'rm -rf /root/.gnupg /root/.cache /root/.vscode /root/.wget-hsts' || true
for m in $ROOT/tmp $ROOT/cdrom $ROOT/run $ROOT/dev/pts $ROOT/dev $ROOT/sys $ROOT/proc $ROOT; do umount -l $m; done
echo "== persistence usage"; du -sh /mnt/lila-pers/upper; df -h /mnt/lila-pers | tail -1
umount /mnt/lila-pers
e2fsck -f -n ${LOOP}p3 | tail -2
echo "BUILD OK"
