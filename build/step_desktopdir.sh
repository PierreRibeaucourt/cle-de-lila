#!/bin/bash
# Install the updated login script (also removes the empty English ~/Desktop).
set -euo pipefail
install -m 755 /tmp/assets/lila-bienvenue /usr/local/bin/lila-bienvenue
grep -n rmdir /usr/local/bin/lila-bienvenue
