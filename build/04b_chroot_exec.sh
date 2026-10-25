#!/bin/bash
# Re-enter the persistence of an existing disk.img and run one script in the chroot.
# usage: 04b_chroot_exec.sh SCRIPT   (script path visible from WSL)
set -euo pipefail
W=/root/lila; IMG=$W/disk.img; ROOT=/mnt/lila-root; L=/mnt/lila-layers
cleanup() {
  set +e
  for m in $ROOT/tmp $ROOT/cdrom $ROOT/run $ROOT/dev/pts $ROOT/dev $ROOT/sys $ROOT/proc $ROOT /mnt/lila-pers; do
    mountpoint -q $m && umount -l $m
  done
  [ -n "${LOOP:-}" ] && losetup -d $LOOP
}
trap cleanup EXIT
mkdir -p /mnt/lila-iso $L/{minimal,standard,live} /mnt/lila-pers $ROOT
mountpoint -q /mnt/lila-iso || mount -o loop,ro $W/iso/ubuntu-26.04.1-desktop-amd64.iso /mnt/lila-iso
for p in minimal:minimal standard:minimal.standard live:minimal.standard.live; do
  d=${p%%:*}; f=${p#*:}
  mountpoint -q $L/$d || mount -o loop,ro /mnt/lila-iso/casper/$f.squashfs $L/$d
done
LOOP=$(losetup -fP --show $IMG); sleep 1
e2fsck -f -p ${LOOP}p3
mount ${LOOP}p3 /mnt/lila-pers
mount -t overlay overlay \
  -o lowerdir=$L/live:$L/standard:$L/minimal,upperdir=/mnt/lila-pers/upper,workdir=/mnt/lila-pers/work,redirect_dir=off,index=off,metacopy=off \
  $ROOT
mount -t proc proc $ROOT/proc; mount --rbind /sys $ROOT/sys; mount --bind /dev $ROOT/dev
mount -t devpts devpts $ROOT/dev/pts; mount -t tmpfs tmpfs $ROOT/run; mount -t tmpfs tmpfs $ROOT/tmp
mount --bind /mnt/lila-iso $ROOT/cdrom
mkdir -p $ROOT/run/systemd/resolve
grep -E '^nameserver' /etc/resolv.conf > $ROOT/run/systemd/resolve/stub-resolv.conf
cp "$1" $ROOT/tmp/step.sh
cp -r "$(dirname "$1")/assets" $ROOT/tmp/assets
chroot $ROOT /bin/bash /tmp/step.sh
for m in $ROOT/tmp $ROOT/cdrom $ROOT/run $ROOT/dev/pts $ROOT/dev $ROOT/sys $ROOT/proc $ROOT; do umount -l $m; done
echo "== persistence usage"; du -sh /mnt/lila-pers/upper; df -h /mnt/lila-pers | tail -1
umount /mnt/lila-pers
e2fsck -f -n ${LOOP}p3 | tail -2
echo "STEP OK"
