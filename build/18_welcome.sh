#!/bin/bash
# Update the welcome texts inside the hidden persistence of disk.img (new "Démarrer sur Ubuntu" wording),
# then make a write plan with only the changed 4 MiB chunks (05c_diff.py), and refresh LILA's files.
set -euo pipefail
W=/root/lila; IMG=$W/disk.img; B=$W/build; M=/mnt/lila-pers
SP=/mnt/c/Users/pribe/AppData/Local/Temp/claude/c--Users-pribe-Desktop/3a0e3996-c0d9-498e-b244-95c999a7b0d4/scratchpad
python3 -I $B/05c_diff.py hash $IMG $W/p3_state.json
L=$(losetup -f --show -o $((173144064 * 512)) --sizelimit $((67108864 * 512)) $IMG)
trap 'mountpoint -q $M && umount $M; losetup -d $L' EXIT
e2fsck -f -p $L
mkdir -p $M; mount $L $M
install -m 644 $SP/build/assets/bienvenue.markup $M/upper/usr/local/share/lila/bienvenue.markup
install -m 644 $SP/build/assets/Bienvenue.txt $M/upper/etc/skel/Bienvenue.txt
grep -n "réponds" $M/upper/usr/local/share/lila/bienvenue.markup $M/upper/etc/skel/Bienvenue.txt
umount $M
e2fsck -f -n $L | tail -1
python3 -I $B/05c_diff.py diff $IMG $W/p3_state.json $SP/plan_welcome
bash $B/14b_lila_files.sh
