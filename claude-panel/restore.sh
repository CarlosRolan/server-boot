#!/bin/bash
# Puts the original Proxmox web panel files back. Run as root.
# Installed as /usr/local/sbin/proxmox-web-restore; does not need Claude, node or python.
set -euo pipefail
[[ $EUID == 0 ]] || { echo "Run this as root."; exit 1; }
JS=/usr/share/pve-manager/js/pvemanagerlib.js
PM=/usr/share/perl5/PVE/API2/Nodes.pm
# Backups are per version: old files could break a newer Proxmox.
V=$(dpkg-query -W -f='${Version}' pve-manager)
B=/var/backups/claude-panel/$V
if ! (cd "$B" 2>/dev/null && sha256sum --quiet -c SHA256SUMS); then
    echo "No valid backup for pve-manager $V. Nothing changed."
    echo "To get the official files: apt install --reinstall pve-manager"
    exit 1
fi
cat "$B/Nodes.pm" > "$PM"; cat "$B/pvemanagerlib.js" > "$JS"
# after Nodes.pm, which loaded the second one
rm -f /usr/local/bin/claude-panel /usr/share/perl5/PVE/API2/ClaudePanelFiles.pm
systemctl reload-or-restart pvedaemon pveproxy
echo "Original panel restored (pve-manager $V). Reload the page with Ctrl+Shift+R."
