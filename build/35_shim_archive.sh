#!/bin/bash
# Which shim-signed versions does the Ubuntu archive offer for the key's release (26.04), and how are they
# signed (Microsoft UEFI CA 2011, 2023, or both)?
W=/root/lila; T=/tmp/shimarch; rm -rf $T; mkdir -p $T
mountpoint -q /mnt/lila-iso || mount -o loop,ro $W/iso/ubuntu-26.04.1-desktop-amd64.iso /mnt/lila-iso
codename=$(ls /mnt/lila-iso/dists | grep -v -E 'stable|unstable' | head -1); echo "release: $codename"
for pocket in $codename $codename-updates $codename-security $codename-proposed; do
  v=$(curl -fsS http://archive.ubuntu.com/ubuntu/dists/$pocket/main/binary-amd64/Packages.gz 2>/dev/null | zcat | \
      awk '/^Package: shim-signed$/{p=1} p&&/^Version:/{print $2} p&&/^Filename:/{print $2; p=0}')
  echo "$pocket: ${v:-none}" | tr '\n' ' '; echo
done
f=$(curl -fsS http://archive.ubuntu.com/ubuntu/dists/$codename-updates/main/binary-amd64/Packages.gz 2>/dev/null | zcat | \
    awk '/^Package: shim-signed$/{p=1} p&&/^Filename:/{print $2; exit}')
[ -n "$f" ] || f=$(curl -fsS http://archive.ubuntu.com/ubuntu/dists/$codename-proposed/main/binary-amd64/Packages.gz 2>/dev/null | zcat | \
    awk '/^Package: shim-signed$/{p=1} p&&/^Filename:/{print $2; exit}')
if [ -n "$f" ]; then
  echo "checking $f"; curl -fsS -o $T/s.deb http://archive.ubuntu.com/ubuntu/$f && dpkg-deb -x $T/s.deb $T/x
  for e in $(find $T/x -name 'shimx64*.efi*' | sort); do
    echo "=== ${e##*/}"; sbverify --list "$e" 2>/dev/null | grep -E "^signature|CN=Microsoft.*UEFI CA" | grep -E "signature|subject" | sed 's/^ *//'
  done
fi
