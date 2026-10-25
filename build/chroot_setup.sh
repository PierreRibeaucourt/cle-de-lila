#!/bin/bash
# Runs INSIDE the chroot (live root overlaid with the persistence upper dir).
# Everything written here lands in the persistence partition of Lila's key.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive LC_ALL=C.UTF-8
A=/tmp/assets

# --- build-time safety: no daemons, no initramfs rebuilds -------------------
printf '#!/bin/sh\nexit 101\n' > /usr/sbin/policy-rc.d && chmod +x /usr/sbin/policy-rc.d
sed -i 's/^update_initramfs=.*/update_initramfs=no/' /etc/initramfs-tools/update-initramfs.conf

# The kernel, bootloader and firmware come from the ISO on the boot partition:
# never upgrade them inside the persistence (that would break booting).
# firefox/thunderbird/snapd debs are snap wrappers whose upgrade needs a running snapd.
apt-mark hold $(dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' \
  | awk '$1=="ii" {print $2}' \
  | grep -E '^(linux-(image|modules|headers|generic|firmware|signed|hwe)|grub|shim|firefox$|thunderbird$|snapd$)') >/dev/null
APT_OPTS=(-y -q -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold)

# --- packages ----------------------------------------------------------------
sed -i 's#http://archive.ubuntu.com/ubuntu/#http://fr.archive.ubuntu.com/ubuntu/#' /etc/apt/sources.list.d/ubuntu.sources
wget -qO- https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor > /usr/share/keyrings/microsoft.gpg
cat > /etc/apt/sources.list.d/vscode.sources <<'EOF'
Types: deb
URIs: https://packages.microsoft.com/repos/code
Suites: stable
Components: main
Architectures: amd64
Signed-By: /usr/share/keyrings/microsoft.gpg
EOF
echo "code code/add-microsoft-repo boolean false" | debconf-set-selections
echo "wireshark-common wireshark-common/install-setuid boolean true" | debconf-set-selections
# The live user is (re)created at each boot from this debconf value: add serial + capture rights.
echo "user-setup passwd/user-default-groups string adm cdrom dip lpadmin plugdev sambashare users dialout wireshark" | debconf-set-selections

apt-get update -q
apt-get "${APT_OPTS[@]}" upgrade
apt-get "${APT_OPTS[@]}" install \
  code git build-essential gdb gdb-multiarch cmake python3-venv python3-pip python3-serial \
  minicom screen picocom \
  pulseview sigrok-firmware-fx2lafw \
  wireshark \
  openocd dfu-util esptool stlink-tools \
  gcc-arm-none-eabi libnewlib-arm-none-eabi
# KiCad without the multi-GB 3D model library
apt-get "${APT_OPTS[@]}" install --no-install-recommends kicad kicad-symbols kicad-footprints kicad-templates
# VS Code ships its own source file; keep a single definition
ls /etc/apt/sources.list.d/

# --- VS Code: French UI + useful extensions, copied into Lila's home at first boot
mkdir -p /etc/skel/.vscode
printf '{\n  "locale": "fr"\n}\n' > /etc/skel/.vscode/argv.json
for ext in MS-CEINTL.vscode-language-pack-fr ms-python.python ms-vscode.cpptools; do
  # DONT_PROMPT_WSL_INSTALL: the build runs inside WSL, where `code` would otherwise ask a question
  DONT_PROMPT_WSL_INSTALL=1 code --no-sandbox --user-data-dir /tmp/vscode-root --extensions-dir /etc/skel/.vscode/extensions \
       --install-extension "$ext" || echo "WARN: extension $ext not installed"
done

# --- hardware access: DFU bootloaders (serial = dialout group, probes = openocd/sigrok rules)
cat > /etc/udev/rules.d/70-lila-dfu.rules <<'EOF'
# STM32 and generic USB DFU bootloaders, accessible to the logged-in user
SUBSYSTEM=="usb", ATTRS{idVendor}=="0483", ATTRS{idProduct}=="df11", TAG+="uaccess"
SUBSYSTEM=="usb", ATTR{bInterfaceClass}=="fe", ATTR{bInterfaceSubClass}=="01", TAG+="uaccess"
EOF
# minicom: sane defaults (no hardware flow control, the classic "nothing is sent" trap)
mkdir -p /etc/minicom
cat > /etc/minicom/minirc.dfl <<'EOF'
pu port             /dev/ttyUSB0
pu baudrate         115200
pu bits             8
pu parity           N
pu stopbits         1
pu rtscts           No
EOF

# --- shell ---------------------------------------------------------------------
cat >> /etc/skel/.bashrc <<'EOF'

# --- Raccourcis de Lila ---
alias serie='minicom -D /dev/ttyUSB0 -b 115200'   # Ctrl+A puis X pour quitter
alias ports='ls /dev/ttyUSB* /dev/ttyACM* 2>/dev/null || echo "Aucun port série détecté"'
EOF

# --- LILA partition: mounted at /media/LILA as soon as it appears ----------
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
ln -s /media/LILA /etc/skel/LILA
mkdir -p /etc/skel/.config/gtk-3.0
echo "file:///media/LILA LILA" > /etc/skel/.config/gtk-3.0/bookmarks

# --- desktop: no installer, normal dock, desktop icons, Lila's favourites --------
ln -sf /dev/null /etc/systemd/user/ubuntu-desktop-installer.service
rm -f /etc/systemd/user/graphical-session.target.wants/ubuntu-desktop-installer.service
rm -f /var/lib/snapd/desktop/applications/ubuntu-desktop-bootstrap_ubuntu-desktop-bootstrap.desktop
rm -f /usr/share/glib-2.0/schemas/livecd-rootfs.gschema.override
cat > /usr/share/glib-2.0/schemas/99_lila.gschema.override <<'EOF'
[org.gnome.shell:ubuntu]
favorite-apps = [ 'firefox_firefox.desktop', 'org.gnome.Nautilus.desktop', 'org.gnome.Ptyxis.desktop', 'com.microsoft.VSCode.desktop', 'org.kicad.kicad.desktop', 'org.sigrok.PulseView.desktop', 'org.wireshark.Wireshark.desktop', 'snap-store_snap-store.desktop' ]
EOF
glib-compile-schemas /usr/share/glib-2.0/schemas/

# --- time: French time zone, RTC in local time like Windows (no clock jump) -----
ln -sf /usr/share/zoneinfo/Europe/Paris /etc/localtime
echo Europe/Paris > /etc/timezone
printf '0.0 0 0.0\n0\nLOCAL\n' > /etc/adjtime

# --- updates: re-enable automatic security updates (casper turns them off at boot)
cat > /etc/apt/apt.conf.d/52lila-securite <<'EOF'
Unattended-Upgrade::Allowed-Origins:: "${distro_id}:${distro_codename}-security";
EOF
# casper holds snap refreshes at every boot: lift it so Firefox stays up to date
cat > /etc/systemd/system/lila-snap-unhold.service <<'EOF'
[Unit]
Description=Autoriser les mises a jour des snaps (Firefox)
After=snapd.service snapd.hold.service
Wants=snapd.service

[Service]
Type=oneshot
ExecStart=-/usr/bin/snap unset system refresh.hold
# the unused installer and firmware tool never need to be downloaded again
ExecStart=-/usr/bin/snap refresh --hold ubuntu-desktop-bootstrap firmware-updater

[Install]
WantedBy=multi-user.target
EOF
systemctl enable lila-snap-unhold.service

# --- welcome -------------------------------------------------------------------
install -D -m 644 $A/bienvenue.markup /usr/local/share/lila/bienvenue.markup
install -D -m 755 $A/lila-bienvenue /usr/local/bin/lila-bienvenue
install -D -m 644 $A/lila-bienvenue.desktop /etc/xdg/autostart/lila-bienvenue.desktop
install -m 644 $A/Bienvenue.txt "/etc/skel/Bienvenue.txt"

# --- cleanup -------------------------------------------------------------------
apt-get clean
rm -rf /tmp/vscode-root
rm -f /usr/sbin/policy-rc.d
echo "--- checks"; ls /usr/bin/esptool* /usr/bin/code /usr/bin/kicad /usr/bin/pulseview /usr/bin/wireshark
ls /usr/share/applications | grep -i -E 'kicad|PulseView|Wireshark|code' || true
ls /etc/skel/.vscode/extensions || true
echo "CHROOT SETUP DONE"
