#!/bin/bash
# Finish the interrupted part of chroot_setup.sh: VS Code extensions + final cleanup + checks.
set -uo pipefail
for ext in MS-CEINTL.vscode-language-pack-fr ms-python.python ms-vscode.cpptools; do
  DONT_PROMPT_WSL_INSTALL=1 code --no-sandbox --user-data-dir /tmp/vscode-root \
    --extensions-dir /etc/skel/.vscode/extensions --install-extension "$ext" </dev/null 2>&1 | tail -1
done
ls /etc/skel/.vscode/extensions
cat /etc/skel/.vscode/argv.json
ls /usr/share/applications | grep -i code
rm -rf /root/.gnupg /root/.cache /root/.vscode /root/.wget-hsts /root/.config/Code
esptool version 2>/dev/null | head -2
apt-mark showhold | tr '\n' ' '; echo
id -nG 2>/dev/null; debconf-show user-setup 2>/dev/null | grep default-groups
ls -la /etc/skel/ /etc/systemd/user/ubuntu-desktop-installer.service /usr/share/glib-2.0/schemas/livecd-rootfs.gschema.override 2>&1 | tail -25
