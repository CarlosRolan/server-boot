#!/bin/bash
# Paso 2: usuario claude, Claude Code, arranque automatico y pestana en el panel. Ejecutar como root tras reiniciar.
# Se puede repetir: no borra chats, archivos ni ajustes.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
[[ $EUID == 0 ]] || { echo "Ejecuta esto como root."; exit 1; }
for c in pveversion curl git tmux node python3 crontab; do
    command -v "$c" >/dev/null || { echo "Falta $c. Ejecuta antes 1-proxmox.sh"; exit 1; }
done

H=/home/claude
CLAUDE=$H/.local/bin/claude

echo "== Usuario claude (sin contrasena y sin sudo)"
id claude >/dev/null 2>&1 || adduser --disabled-password --comment "Claude Code" claude

echo "== Claude Code"
[[ -x $CLAUDE ]] || su - claude -c 'curl -fsSL https://claude.ai/install.sh | bash'
[[ -x $CLAUDE ]] || { echo "Claude Code no se ha instalado."; exit 1; }

echo "== Carpeta de trabajo"
install -d -o claude -g claude "$H/servidor" "$H/servidor/imagenes"
[[ -e $H/servidor/CLAUDE.md ]] || install -m 644 -o claude -g claude CLAUDE.md "$H/servidor/CLAUDE.md"

echo "== Plugins"
for r in JuliusBrussee/caveman DietrichGebert/ponytail; do
    n=${r#*/}
    su - claude -c "$CLAUDE plugin marketplace add $r && $CLAUDE plugin install $n@$n" ||
        echo "AVISO: no se pudo instalar el plugin $n. El resto sigue."
done

echo "== Arranque automatico"
cron=$(crontab -u claude -l 2>/dev/null || true)
if [[ $cron != *"tmux new-session -d -s claude "* ]]; then
    name=$(hostname -s)
    {
        [[ -z $cron ]] || printf '%s\n' "$cron"
        echo "@reboot sleep 30; cd $H/servidor && PATH=$H/.local/bin:/usr/local/bin:/usr/bin:/bin tmux new-session -d -s claude 'claude --continue --remote-control $name || claude --remote-control $name'"
    } | crontab -u claude -
fi

echo "== Pestana Claude Code"
# Copia de root: el usuario claude no puede cambiar lo que root ejecuta.
install -d -o root -g root /opt/claude-panel
install -m 644 -o root -g root claude-panel/* /opt/claude-panel/
bash /opt/claude-panel/install.sh

echo
echo "Paso 2 terminado. Recarga Proxmox con Ctrl+Shift+R y abre la pestana Claude Code."
