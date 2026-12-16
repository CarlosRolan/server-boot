#!/bin/bash
# Step 1: repositories, full upgrade and tools. Run as root on a fresh Proxmox VE 9.
set -euo pipefail
[[ $EUID == 0 ]] || { echo "Run this as root."; exit 1; }
[[ $(pveversion 2>/dev/null) == pve-manager/9.* ]] || { echo "This needs Proxmox VE 9."; exit 1; }

S=/etc/apt/sources.list.d
if pvesubscription get 2>/dev/null | grep -qi '^status: active'; then
    echo "Active subscription: repositories left unchanged."
else
    # Without a subscription, the enterprise repositories return error 401.
    for f in "$S/pve-enterprise.sources" "$S/ceph.sources"; do
        [[ -f $f ]] || continue
        sed -i '/^Enabled:/d' "$f"
        sed -i '/^Types:/i Enabled: no' "$f"
    done
    . /etc/os-release
    cat > "$S/pve-no-subscription.sources" <<EOF
Types: deb
URIs: http://download.proxmox.com/debian/pve
Suites: $VERSION_CODENAME
Components: pve-no-subscription
Signed-By: /usr/share/keyrings/proxmox-archive-keyring.gpg
EOF
fi

apt-get update
# full-upgrade, never upgrade: on Proxmox, upgrade can leave packages half updated.
# confold keeps the repositories we just configured.
apt-get -o Dpkg::Options::=--force-confold full-upgrade
apt-get install -y --no-install-recommends curl git tmux nodejs npm python3 python3-pip python3-venv cron

echo
echo "Step 1 done. Restart with: reboot"
echo "Then run 2-claude.sh"
