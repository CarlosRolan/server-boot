#!/bin/bash
# Step 2: claude user, Claude Code, start at boot and the panel tab. Run as root after restarting.
# Safe to repeat: it does not delete chats, files or settings.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
[[ $EUID == 0 ]] || { echo "Run this as root."; exit 1; }
for c in pveversion curl git tmux node python3 crontab; do
    command -v "$c" >/dev/null || { echo "$c is missing. Run 1-proxmox.sh first"; exit 1; }
done

H=/home/claude
CLAUDE=$H/.local/bin/claude

echo "== User claude (no password, no sudo)"
id claude >/dev/null 2>&1 || adduser --disabled-password --comment "Claude Code" claude

echo "== Claude Code"
[[ -x $CLAUDE ]] || su - claude -c 'curl -fsSL https://claude.ai/install.sh | bash'
[[ -x $CLAUDE ]] || { echo "Claude Code was not installed."; exit 1; }

echo "== Work folder"
install -d -o claude -g claude "$H/workspace" "$H/workspace/images"

echo "== Start at boot"
cron=$(crontab -u claude -l 2>/dev/null || true)
if [[ $cron != *"tmux new-session -d -s claude "* ]]; then
    name=$(hostname -s)
    {
        [[ -z $cron ]] || printf '%s\n' "$cron"
        echo "@reboot sleep 30; cd $H/workspace && PATH=$H/.local/bin:/usr/local/bin:/usr/bin:/bin tmux new-session -d -s claude 'claude --continue --remote-control $name || claude --remote-control $name'"
    } | crontab -u claude -
fi

echo "== Claude Code and Files tabs"
# Root's own copy: user claude cannot change what root runs.
install -d -o root -g root /opt/claude-panel
install -m 644 -o root -g root claude-panel/* /opt/claude-panel/
bash /opt/claude-panel/install.sh

echo
echo "Step 2 done. Reload Proxmox with Ctrl+Shift+R and open the Claude Code or Files tab."
