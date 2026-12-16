#!/bin/bash
# Paso 1: repositorios, actualizacion completa y herramientas. Ejecutar como root en un Proxmox VE 9 recien instalado.
set -euo pipefail
[[ $EUID == 0 ]] || { echo "Ejecuta esto como root."; exit 1; }
[[ $(pveversion 2>/dev/null) == pve-manager/9.* ]] || { echo "Esto necesita Proxmox VE 9."; exit 1; }

S=/etc/apt/sources.list.d
if pvesubscription get 2>/dev/null | grep -qi '^status: active'; then
    echo "Suscripcion activa: no cambio los repositorios."
else
    # Sin suscripcion, los repositorios de pago dan error 401.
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
# full-upgrade, nunca upgrade: en Proxmox, upgrade deja paquetes a medias.
# confold conserva los repositorios que acabamos de configurar.
apt-get -o Dpkg::Options::=--force-confold full-upgrade
apt-get install -y --no-install-recommends curl git tmux nodejs npm python3 python3-pip python3-venv cron

echo
echo "Paso 1 terminado. Reinicia con: reboot"
echo "Despues ejecuta 2-claude.sh"
