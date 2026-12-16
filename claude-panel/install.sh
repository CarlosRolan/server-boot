#!/bin/bash
# Adds the "Claude Code" and "Files" tabs to the Proxmox panel. Run as root.
# Run again after a Proxmox update removes the tabs. --remove restores the original panel.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
[[ $EUID == 0 ]] || { echo "Run this as root."; exit 1; }
[[ ${1:-} != --remove ]] || exec bash restore.sh
JS=/usr/share/pve-manager/js/pvemanagerlib.js
PM=/usr/share/perl5/PVE/API2/Nodes.pm
FILES=/usr/share/perl5/PVE/API2/ClaudePanelFiles.pm
B=/var/backups/claude-panel/$(dpkg-query -W -f='${Version}' pve-manager)

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/orig" "$T/new"
cp "$JS" "$PM" "$T/orig/"
# Strip our own patch first, so the backup is always the original, even on a second run.
python3 -I patch.py remove "$T/orig/pvemanagerlib.js" "$T/orig/Nodes.pm"
cp "$T/orig/"* "$T/new/"
python3 -I patch.py add "$T/new/pvemanagerlib.js" "$T/new/Nodes.pm"
node --check "$T/new/pvemanagerlib.js"
mkdir -p "$T/lib/PVE/API2"
cp ClaudePanelFiles.pm "$T/lib/PVE/API2/"
perl -I "$T/lib" -c "$T/new/Nodes.pm"

if [[ ! -f $B/SHA256SUMS ]]; then
    mkdir -p "$B"
    cp "$T/orig/"* "$B/"
    (cd "$B" && sha256sum Nodes.pm pvemanagerlib.js > SHA256SUMS)
fi
(cd "$B" && sha256sum --quiet -c SHA256SUMS)
# Never install unless the backup is exactly the panel that Proxmox ships.
for f in usr/share/perl5/PVE/API2/Nodes.pm usr/share/pve-manager/js/pvemanagerlib.js; do
    want=$(awk -v f="$f" '$2 == f {print $1}' /var/lib/dpkg/info/pve-manager.md5sums)
    if [[ -z $want || $(md5sum < "$B/${f##*/}") != "$want  -" ]]; then
        echo "The backup of ${f##*/} is not the official file. Panel not changed."
        echo "Run: rm -r '$B' && apt install --reinstall pve-manager    then run this again."
        exit 1
    fi
done
echo "Originals saved in $B"

install -m 755 restore.sh /usr/local/sbin/proxmox-web-restore
install -m 755 claude-panel /usr/local/bin/claude-panel
# before Nodes.pm, which loads it
install -m 644 ClaudePanelFiles.pm "$FILES"
# cat keeps the owner and mode of the Proxmox files
cat "$T/new/Nodes.pm" > "$PM"; cat "$T/new/pvemanagerlib.js" > "$JS"
systemctl reload-or-restart pvedaemon pveproxy
echo "Done. Reload the Proxmox page with Ctrl+Shift+R."
echo "To restore the original panel: proxmox-web-restore"
