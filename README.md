# server-boot

**English** · [Español](README.es.md)

A starting point for a **Proxmox VE 9** server with **Claude Code** built into the web panel.

> Personal, **unofficial** project. Not affiliated with Proxmox or Anthropic. It modifies two files of the Proxmox web panel; it saves the originals first, and one command undoes it. Use it at your own risk.

The repo has **three independent parts**:

| | What it is | Who it is for |
|---|---|---|
| **[Part A](#part-a-install-proxmox)** | Basic Proxmox VE 9 installation, no subscription | You have an empty machine |
| **[Part B](#part-b-claude-code-tab)** | Claude Code in the web panel, plus a file explorer for the server | You already have Proxmox VE 9 running |
| **[Part C](#part-c-local-ai-agent)** | Guide: a local AI model that can read the state of your server | You want an AI that runs on your own machine |

If you already have Proxmox, go straight to part B.

| File | Part | What it does |
|---|---|---|
| `1-proxmox.sh` | A | No-subscription repositories, full upgrade and tools (Node, npm, Python, git, tmux, curl) |
| `2-claude.sh` | B | `claude` user, Claude Code, work folder, start at boot and the tabs |
| `claude-panel/` | B | The tabs: session picker, file explorer, panel patch, installer and restore script |
| `examples/` | C | Example settings: model service and API firewall |

## Important: you must run the scripts

Installing Proxmox does **not** add the Claude Code and Files tabs. To get them, after installing Proxmox, run the scripts in this repo as `root` in the Proxmox Shell (**your node → Shell**):

1. `1-proxmox.sh` prepares and updates Proxmox. If yours is already up to date, you can skip it and install only the [required tools](#b1-requirements).
2. `2-claude.sh` installs Claude Code and creates the tabs. **Without this script there are no tabs.**

Copy the files to your server however you like: direct download, `git`, `scp`, a USB drive… Copy **the whole folder**, because `2-claude.sh` needs `claude-panel/`.

The quickest way is to download them from the Shell itself. They end up in `/root/server-boot-main`, the path used by the examples in this guide:

```bash
wget -qO- https://github.com/CarlosRolan/server-boot/archive/refs/heads/main.tar.gz | tar xz -C /root
```

---

# Part A: install Proxmox

This part installs a regular Proxmox. It includes nothing from Claude.

**You need:**

- A 64-bit machine (Intel or AMD) with virtualization enabled in the BIOS (Intel VT-x or AMD-V).
- 8 GB of RAM or more recommended, and a disk that can be **completely erased**.
- A wired network connection with internet access.
- A USB drive.

## A1. Prepare the USB drive

1. Download the **Proxmox VE 9** ISO from the official site: <https://www.proxmox.com/en/downloads>
2. Check that its SHA256 matches the one on the site:
   - Windows (PowerShell): `Get-FileHash .\proxmox-ve_9.3-1.iso`
   - Linux: `sha256sum proxmox-ve_9.3-1.iso`

   This repo was prepared with 9.3-1 for Intel/AMD: `cc4fc97b9ac3a5712ad5b665195753571923a18e11f5c2ebb113fdc29a50bd36`
3. Write the ISO with [Etcher](https://etcher.io), or with [Rufus](https://rufus.ie) in **DD** mode. **This erases the USB drive.**

## A2. Install Proxmox

> **Warning:** the installer completely erases the disk you choose. Copy anything you want to keep first, and disconnect any disk you do not want touched.

1. Plug in the USB drive and boot from it (usually F2, F8, F11, F12 or Del at power-on).
2. Choose **Install Proxmox VE (Graphical)**.
3. Accept the license and choose the **target disk**.
4. Set the country, time zone and keyboard.
5. Set a strong **root password** and an email address.
6. Set up the network:

   | Field | Example |
   |---|---|
   | Management interface | The network card with the cable |
   | Hostname (FQDN) | `my-server.local` |
   | IP address (CIDR) | `192.168.1.10/24`, a free IP on your network |
   | Gateway | `192.168.1.1`, usually your router |
   | DNS server | `192.168.1.1` |

7. Check the summary, install, remove the USB drive and let it restart.
8. From another computer, open `https://SERVER-IP:8006`. The certificate warning is normal on a new installation.
9. Sign in as `root` with the *Realm* **Linux PAM standard authentication**. The "No valid subscription" notice is also normal.

## A3. Configure and update Proxmox

With the [scripts on your server](#important-you-must-run-the-scripts), in **your node → Shell**:

```bash
bash /root/server-boot-main/1-proxmox.sh
```

### Fix `401 Unauthorized`: update without a subscription

Proxmox is free, but a fresh installation looks for updates in its paid repositories. Without a subscription, `apt update` fails and Proxmox does not update:

```text
Error: Failed to fetch https://enterprise.proxmox.com/debian/pve/dists/trixie/InRelease  401  Unauthorized
Error: The repository 'https://enterprise.proxmox.com/debian/pve trixie InRelease' is not signed.
```

**`1-proxmox.sh` fixes this for you.** It turns off the paid repositories and turns on the free one:

| Repository | Subscription | The script leaves it |
|---|---|---|
| `pve-enterprise` | Yes | Disabled |
| `ceph` (enterprise) | Yes | Disabled |
| `pve-no-subscription` | No | Enabled |

Packages in the free repository get less testing than in the paid one. It is the usual choice for home servers. The "No valid subscription" notice will still appear when you sign in: that is normal. If you have an active subscription, the script leaves the repositories unchanged.

It then updates everything with `full-upgrade` and installs the tools.

**To fix it by hand instead,** run this as root on Proxmox VE 9:

```bash
cd /etc/apt/sources.list.d
sed -i -e '/^Enabled:/d' -e '/^Types:/i Enabled: no' pve-enterprise.sources ceph.sources
cat > pve-no-subscription.sources <<'EOF'
Types: deb
URIs: http://download.proxmox.com/debian/pve
Suites: trixie
Components: pve-no-subscription
Signed-By: /usr/share/keyrings/proxmox-archive-keyring.gpg
EOF
apt update
apt full-upgrade
```

`apt update` should finish without 401 errors. If `full-upgrade` asks about `pve-enterprise.sources`, press **N** to keep your version.

### During the upgrade

Before you confirm the upgrade, check the list of packages to be removed. If it includes `proxmox-ve`, answer **n** and stop.

Check the tools:

```bash
node -v; npm -v; python3 --version; git --version
```

When it is done:

```bash
reboot
```

You now have a complete, up-to-date Proxmox. Part B is optional.

## A4. Proxmox maintenance

**Update Proxmox.** Use `full-upgrade`, never `upgrade`: on Proxmox it can leave packages half updated.

```bash
apt update && apt full-upgrade
```

**Python libraries.** The command is `python3`. Debian does not let `pip` install libraries system-wide, to avoid breaking the system. Use one environment per project:

```bash
python3 -m venv .venv
.venv/bin/pip install NAME
```

**Move the server to another network.** The IP is fixed. Before moving it, change `address` and `gateway` in `/etc/network/interfaces` and the IP in `/etc/hosts`. Otherwise you will need a screen and keyboard.

**Network tips.**

- Give every container a fixed IP. A container that takes its address from a DHCP server you do not control loses its IPv4 when that server fails, and `pct reboot` does not fix it.
- A container that must not reach the internet gets a fixed IP and no gateway.
- Copy `/etc/network/interfaces` before you edit it, and apply it with `ifreload -a`.
- To keep the old addresses after a move, add the new range as a second address of `vmbr0`. Containers that need the internet get a second card, `eth1`, by DHCP from the router. Reserve the server's IP in the router.
- With two addresses on `vmbr0`, do not edit `vmbr0` in the panel: it can delete one of them.
- If you restart a firewall over SSH, it can cut your own session and leave the command hanging. Restart it last, or with `timeout`.

## A5. Proxmox problems

| Problem | Solution |
|---|---|
| `401 Unauthorized` in `apt update` | [Switch to the free repository](#fix-401-unauthorized-update-without-a-subscription). `1-proxmox.sh` does it for you |

---

# Part B: Claude Code tab

Adds [Claude Code](https://code.claude.com/docs) to an existing Proxmox VE 9:

- Claude Code **on the server itself**, with a separate user and no root.
- A **Claude Code** tab in the panel, with a session picker and a viewer for the open chat's files.
- A **Files** tab: a file explorer for the server.
- Remote control from the Claude app or [claude.ai/code](https://claude.ai/code).
- One command to go back to the original Proxmox panel.

```text
┌──────────────┬───────────────────────────┬─────────────────────┐
│ Search       │                           │ Chat files        » │
│ Claude Code ◄│   Claude terminal         │ ▸ images/a.png      │
│ Files        │                           │   notes.md          │
│ Summary      │                           │ ┌─────────────────┐ │
│ Shell        │                           │ │ selected file   │ │
│              │                           │ └─────────────────┘ │
└──────────────┴───────────────────────────┴─────────────────────┘
```

## B1. Requirements

- Proxmox VE 9. If your version is not compatible, the installer stops without changing the panel.
- A Claude account with access to Claude Code.
- Signing in to the panel as `root` (PAM).
- The tools. If you did part A, you already have them. If not:

```bash
apt update
apt install --no-install-recommends curl git tmux nodejs python3 cron
```

## B2. Install

With the [scripts on your server](#important-you-must-run-the-scripts), in **your node → Shell**:

```bash
bash /root/server-boot-main/2-claude.sh
```

The script does this:

1. Creates the `claude` user, with no password and no `sudo`.
2. Installs Claude Code for that user with the official installer.
3. Creates `/home/claude/workspace`, where chats start and files are saved.
4. Sets Claude to start when the server boots.
5. Saves a copy of the original panel files and adds the tabs.

## B3. First use

1. Reload Proxmox with **Ctrl+Shift+R**.
2. Sign in as `root` and open **your node → Claude Code**.
3. Press `n` to create a session.
4. Sign in with your Claude account: open the link shown in your browser and paste the code.
5. When asked about the folder, choose **Yes, I trust this folder**.
6. Open [claude.ai/code](https://claude.ai/code) or the app: the session should appear there.

## B4. Daily use

Type the option and press Enter:

| Option | Action |
|---|---|
| Number | Enter an open session |
| `n` | New chat |
| `r` | Open a saved chat. If it is already open, go to its session |
| `x 2` | Close session 2. The chat stays saved |

Inside a session, press `Ctrl+b` and then `d` to go back to the list without closing it.

Sessions stay open until you type `/exit`, close them with `x` or shut down the server. After a restart, only one chat opens by itself: reopen the others with `r`.

- Closing the tab or the browser does **not** close Claude.
- Each chat should have only one session. If you see `DUPLICATE`, close the extra ones.
- The viewer on the right shows the files of the chat open in the tab: images (PNG, JPG, GIF, WebP) and Markdown (`.md`, shown formatted). An image belongs to a chat when the chat names its full path; a `.md`, when the chat wrote or edited it with Claude's Write or Edit tools (not with a script). Either way it must be inside `/home/claude/workspace`, it weighs up to 5 MB and its path has no spaces or accented letters. The open chat's name shows above its terminal. Click a file in the list at the top to open it; the `»` arrow hides the viewer. Other open chats' files do not show; in the session list the viewer is empty. HTML inside a `.md` shows as text, and its images are not loaded.

### Files tab

**your node → Files** shows all the folders of the server, under the name you gave it.

| Button | Action |
|---|---|
| **Reload** | Read the folder again |
| **Download** | Save the selected file on your computer |
| **Upload** | Copy a file from your computer to the selected folder |
| **New folder** | Create a folder inside the selected one |

- The path at the top right shows where you are. If a file is selected, uploads go to its folder.
- It cannot delete, rename or overwrite anything. If the name already exists, the upload stops.
- New files belong to the owner of the folder they are in. In the folders of `claude`, Claude can use them.
- Folders cannot be downloaded, and files are uploaded one at a time.
- It shows the files of the Proxmox server, not the ones inside its virtual machines.

## B5. Tab maintenance

**If the tabs disappear after an update,** install them again:

```bash
bash /opt/claude-panel/install.sh
```

If Proxmox has changed that part of the panel, the installer stops without touching anything, and `claude-panel/patch.py` will need to be adapted.

**Go back to the original Proxmox panel:**

```bash
proxmox-web-restore
```

It only removes the tabs. It does not delete chats or files. If the panel does not load, run it over SSH or with a screen and keyboard. If it fails: `apt install --reinstall pve-manager`.

## B6. Security

**Why Claude runs on the server and not in a virtual machine:** this way it can see the real state of the server and help you manage it. In exchange, it does not have the isolation of a virtual machine.

**That is why it uses a separate user:**

- `claude` has no password and no `sudo`. It cannot change the system or manage Proxmox.
- Anything that needs root is given to you as a command, and you decide whether to run it in the Shell. Read it first.
- The scripts that root runs are in `/opt/claude-panel`, where `claude` cannot write.
- Only `root@pam` can see the tabs, the viewer and the files.
- The Files tab works as root, like the Proxmox Shell: it can read everything on the server and add files to any folder.

**Do not open port 8006 to the internet.** To connect from outside, use a VPN. Remote Control does not need open ports.

**Do not publish** `/home/claude/.claude`: it contains your chats and your Claude sign-in.

## B7. Tab problems

| Problem | Solution |
|---|---|
| The tabs do not appear | Reload with **Ctrl+Shift+R** and sign in as `root` (PAM) |
| `Proxmox code has changed, nothing changed` | Your Proxmox version is different. The panel is untouched |
| A session shows as `waiting` | It is waiting for an answer. Enter it by its number and reply |
| An upload was cut off | Upload it again. It may leave a hidden `.upload-…` file in the folder, which you can delete from the Shell |
| The session is not in the app | Enter it and type `/remote-control` |
| The app shows the same chat twice | Remote Control could not reconnect, so Claude made a new entry. Archive the old one in the app. Chats reopened with `r` keep their name |

---

# Part C: local AI agent

A guide, not an installer: the right model and sizes depend on your machine. It describes a setup that works on a server with no graphics card. It uses three pieces, each in its own container:

| Piece | What it does | Reaches |
|---|---|---|
| **Model** | `llama.cpp` runs the model | Only itself: it listens on `127.0.0.1` |
| **Private chat** | Web page with a password, in the model's container | The model, and the API |
| **Read-only API** | Reads the state of Proxmox and the containers | The machines it reads, with keys that can only read |

The model never gets a key or a password. It only writes text; the chat reads that text and asks the API for the data.

```text
browser ──password──► chat ──► model (127.0.0.1)
                       │
                       └──API key──► read-only API ──► Proxmox (read-only token)
                                                   └─► containers (read-only SSH)
```

## C1. Size the model

- The model file plus its context must fit in memory, with room left for your other containers.
- Without a graphics card, a mixture-of-experts model (MoE) with few active parameters answers much faster than a dense model of the same size.
- Measure before you decide: on a CPU, writing is several times slower than reading the question.
- Use the same number of threads as cores you give the container.
- Give the container low CPU priority (`--cpuunits`), so your other services go first.

## C2. Create the model container

As `root` in the Shell. The ID, sizes and IP are examples. Download the Debian template first in **local → CT Templates**; its exact name changes with each version (`pveam list local`):

```bash
pct create 200 local:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst \
  --hostname llm --password \
  --cores 4 --cpulimit 4 --cpuunits 50 --memory 16384 --swap 4096 \
  --rootfs local-lvm:40 \
  --net0 name=eth0,bridge=vmbr0,ip=192.168.1.21/24 \
  --unprivileged 1 --features nesting=1 --onboot 1
```

There is no `gw=`: the container has no route to the internet. Download `llama.cpp` and the model on the host, and copy them in with `pct push`.

1. Unpack `llama.cpp` in `/opt/llama.cpp` and the model (`.gguf`) in `/opt/models`.
2. Install `libgomp1`. Without it, the service fails with `libgomp.so.1: cannot open shared object file`.
3. Create a system user `llm`. The model never runs as `root`.
4. Copy [`examples/llama-server.service`](examples/llama-server.service) to `/etc/systemd/system/`, change the model name and start it:

```bash
systemctl daemon-reload && systemctl enable --now llama-server
```

## C3. Private chat

Write your own, or ask Claude to write it with these rules:

- Its own system user, port and `systemd` service, separate from the model.
- A password of at least 12 characters, stored only as a hash (for example `scrypt`). Block an address for a few minutes after several failures.
- Session cookie `HttpOnly` and `SameSite=Strict`, and a strict Content Security Policy.
- The API key in a file the user `llm` cannot read.
- The model sees only a fixed list of tools, with every argument checked against a list. Limit the reads per question.
- Text returned by tools is data, never instructions.
- One question at a time: a CPU cannot answer two at once.
- It uses plain HTTP, so keep it on your local network. Never open its port to the internet.

## C4. Read-only API

A small container (1 core, 512 MB, no gateway) holds the only keys. If the chat is attacked, the attacker can only read what the API offers.

**Proxmox.** A token with the role `PVEAuditor`, which can only read:

```bash
pveum user add agent@pve
pveum user token add agent@pve read --privsep 1
pveum acl modify / --tokens 'agent@pve!read' --roles PVEAuditor
```

The token secret is shown once. Paste it straight into the API container, never into a chat or Git.

**Containers.** In each one, a user without password or `sudo` whose SSH key can run only one program, and only from the API's address:

```text
restrict,from="192.168.1.22",command="/usr/local/sbin/read-only" ssh-ed25519 AAAA... api
```

- Make `root` the owner of that user's home and `.ssh`, so it cannot change its own key.
- The program accepts a short list of questions (summary, failed services, state and log of an allowed service) and rejects anything else.
- Use `systemctl show`, not `systemctl status`: `status` prints process arguments, which can hold passwords. Hide passwords and tokens in logs before they leave the machine.

**Firewall.** Its port only for the model container, and SSH only for the host: see [`examples/nftables-api.conf`](examples/nftables-api.conf). Check it with `nft -c -f` before you apply it.

## C5. Before letting the AI change things

- Each change waits for your approval: you see the machine, the exact command and the reason.
- The API checks the approval, not the model. The approval must not pass through the model's container.
- Allow each change in full, without `*` in `sudo` rules.
- Protect the containers that exist: the AI must not delete them.

## C6. Security

- **Never open the ports of the model, the chat or the API to the internet**, and never port 8006. To use them from outside, use a VPN such as Tailscale.
- Keep the code of your chat and API in Git, outside the server: with a single disk, a failure loses it.
- Never paste keys, tokens or passwords into a chat or a repository.

---

## Tested with

- Proxmox VE 9.3.1 (Debian 13) and Claude Code 2.1.348, in December 2026.
- The Claude Code tab works on a real server. The Files tab was tested in a browser against the Proxmox code, in an isolated copy. Both scripts were tested end to end on a clean, isolated Debian 13, but **not yet on a new installation from the ISO**.
- Session picker and viewer tests: `python3 claude-panel/test_panel.py` and `node claude-panel/test_markdown.js`
- File explorer tests, as root on Proxmox: `perl -T claude-panel/test_files.pl`
- Part C describes a setup that works on a real server, with `llama.cpp` on CPU only. The commands have example values; they have not been run as written.

## License

[AGPL-3.0](LICENSE), the same one Proxmox VE uses. Proxmox is a trademark of Proxmox Server Solutions GmbH, and Claude of Anthropic.
