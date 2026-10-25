#!/bin/bash
# Fix the dock favourites (VS Code's desktop file is com.microsoft.VSCode.desktop).
set -euo pipefail
sed -i "s/'code.desktop'/'com.microsoft.VSCode.desktop'/" /usr/share/glib-2.0/schemas/99_lila.gschema.override
cat /usr/share/glib-2.0/schemas/99_lila.gschema.override
for f in $(grep -o "'[^']*\.desktop'" /usr/share/glib-2.0/schemas/99_lila.gschema.override | tr -d "'"); do
  if [ -e /usr/share/applications/$f ] || [ -e /var/lib/snapd/desktop/applications/$f ]; then echo "ok  $f"; else echo "MISSING $f"; fi
done
glib-compile-schemas /usr/share/glib-2.0/schemas/
