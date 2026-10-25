#!/bin/bash
# Is there an Ubuntu shim signed with "Microsoft UEFI CA 2023" (for PCs whose Secure Boot only trusts the
# 2023 Microsoft certificates)? Look into the shim-signed package of the ISO.
W=/root/lila; T=/tmp/shimchk; rm -rf $T; mkdir -p $T
mountpoint -q /mnt/lila-iso || mount -o loop,ro $W/iso/ubuntu-26.04.1-desktop-amd64.iso /mnt/lila-iso
deb=$(find /mnt/lila-iso/pool -name 'shim-signed_*amd64.deb' | head -1); echo "package: ${deb##*/}"
[ -n "$deb" ] && dpkg-deb -x "$deb" $T
find $T -name '*.efi*' | while read f; do
  echo "=== ${f#$T}"; sbverify --list "$f" 2>/dev/null | grep -E "^signature|subject:.*CN=Microsoft Corporation UEFI CA|issuer:.*UEFI CA" | sed 's/^ *//'
done
