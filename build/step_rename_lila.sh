#!/bin/bash
# Rename the shared exFAT space TRAVAIL -> LILA on the Ubuntu side (persistence).
set -euo pipefail
systemctl disable media-TRAVAIL.mount 2>/dev/null || true
rm -f /etc/systemd/system/media-TRAVAIL.mount
rm -rf '/etc/systemd/system/dev-disk-by\x2dlabel-TRAVAIL.device.wants'
cat > /etc/systemd/system/media-LILA.mount <<'EOF'
[Unit]
Description=Espace partagé LILA de la clé (aussi visible sous Windows)

[Mount]
What=/dev/disk/by-label/LILA
Where=/media/LILA
Type=exfat
Options=uid=1000,gid=1000,fmask=0022,dmask=0022,noatime,nofail,x-gvfs-show,x-gvfs-name=LILA

[Install]
WantedBy=dev-disk-by\x2dlabel-LILA.device
EOF
systemctl enable media-LILA.mount
rm -f /etc/skel/TRAVAIL
ln -s /media/LILA /etc/skel/LILA
echo "file:///media/LILA LILA" > /etc/skel/.config/gtk-3.0/bookmarks
install -m 644 /tmp/assets/bienvenue.markup /usr/local/share/lila/bienvenue.markup
install -m 644 /tmp/assets/Bienvenue.txt /etc/skel/Bienvenue.txt
grep -rn TRAVAIL /etc/systemd/system /etc/skel /usr/local/share/lila /usr/local/bin/lila-bienvenue 2>/dev/null || echo "plus aucune trace de TRAVAIL"
ls -la /etc/skel | grep LILA; cat /etc/skel/.config/gtk-3.0/bookmarks; grep -c LILA /usr/local/share/lila/bienvenue.markup
