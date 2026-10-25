#!/bin/bash
# Download Ubuntu 26.04.1 desktop ISO and verify it against the signed SHA256SUMS.
set -euo pipefail
mkdir -p /root/lila/iso && cd /root/lila/iso
U=https://releases.ubuntu.com/26.04
wget -q -N "$U/SHA256SUMS" "$U/SHA256SUMS.gpg"
gpg -q --keyserver hkps://keyserver.ubuntu.com --recv-keys 843938DF228D22F7B3742BC0D94AA3F0EFE21092
gpg --status-fd 1 --verify SHA256SUMS.gpg SHA256SUMS 2>/dev/null | grep -E "VALIDSIG|GOODSIG"
# ISO from a fast French mirror; integrity is guaranteed by the signed SHA256SUMS above.
wget -q -c "https://mirrors.ircam.fr/pub/ubuntu/releases/26.04/ubuntu-26.04.1-desktop-amd64.iso"
sha256sum -c SHA256SUMS --ignore-missing
ls -l ./*.iso
