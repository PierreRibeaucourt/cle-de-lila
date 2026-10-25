#!/bin/bash
# Replace the MBR partition table of disk.img by a GPT with the exact same partitions.
# On GPT, Windows never gives a drive letter to an EFI System Partition, so only TRAVAIL shows up.
set -euo pipefail
IMG=/root/lila/disk.img
sfdisk -d $IMG
read P1S P1L P2S P2L P3S P3L < <(sfdisk -d $IMG | awk -F'[=,]' '/start=/ {printf "%s %s ", $2+0, $4+0} END {print ""}')
echo "P1 $P1S+$P1L  P2 $P2S+$P2L  P3 $P3S+$P3L"
[ "$P2S" = 158464000 ] && [ "$P3L" = 67108864 ] || { echo "unexpected layout"; exit 1; }
wipefs -a -t dos -q $IMG || true
sfdisk -q $IMG <<EOF
label: gpt
unit: sectors
start=$P1S, size=$P1L, type=EBD0A0A2-B9E5-4433-87C0-68B6B72699C7, name="LILA"
start=$P2S, size=$P2L, type=C12A7328-F81F-11D2-BA4B-00A0C93EC93B, name="UBUNTU", attrs="RequiredPartition,GUID:62,63"
start=$P3S, size=$P3L, type=E3C9E316-0B5C-4DB8-817D-F92DF00215AE, name="writable", attrs="GUID:62,63"
EOF
# P2: Windows 11 gives removable ESPs a letter (access-denied popup) unless hidden/no-letter (bits 62,63).
# P3: typed "Microsoft Reserved" so NO Windows version creates a volume for it (some offered to format
#     the ext4 partition); casper finds the persistence by its filesystem label "writable", not its type.
sfdisk -d $IMG
LOOP=$(losetup -fP --show $IMG); sleep 1
blkid ${LOOP}p1 ${LOOP}p2 ${LOOP}p3
losetup -d $LOOP
