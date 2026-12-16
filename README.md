# server-boot

Punto de partida para montar un servidor **Proxmox VE 9** con **Claude Code** integrado en el panel web.

Contiene lo necesario para pasar de una máquina vacía a esto:

- Proxmox actualizado, con los repositorios gratuitos configurados.
- Herramientas para todo el servidor: Node, npm, Python 3 (con `pip` y entornos virtuales), git, tmux y curl.
- Claude Code instalado **en el propio servidor**, con un usuario aparte y sin root.
- Una pestaña **Claude Code** en el panel, con selector de sesiones y visor de imágenes.
- Control remoto desde la app de Claude o [claude.ai/code](https://claude.ai/code).
- Un comando para volver al panel original de Proxmox.

Incluye también la ISO de Proxmox VE 9.3, guardada con Git LFS. No incluye contraseñas ni tus contenedores.

## Contenido

| Archivo | Qué hace |
|---|---|
| `1-proxmox.sh` | Repositorios sin suscripción, actualización completa y herramientas (Node, npm, Python, git, tmux, curl) |
| `2-claude.sh` | Usuario `claude`, Claude Code, plugins, carpeta de trabajo, arranque automático y pestaña |
| `CLAUDE.md` | Instrucciones que Claude leerá en ese servidor |
| `iso/` | ISO oficial de Proxmox VE 9.3-1 (1,8 GB, Intel/AMD) y su SHA256 |
| `claude-panel/` | La pestaña: selector, parche del panel, instalador y restauración |

## Qué necesitas

- Un equipo de 64 bits (Intel o AMD) con virtualización activada en la BIOS (Intel VT-x o AMD-V).
- 8 GB de RAM o más recomendados, y un disco que se pueda **borrar entero**.
- Conexión por cable a la red e internet durante la instalación.
- Una cuenta de Claude con acceso a Claude Code.
- Un pendrive para la ISO de Proxmox.

## 1. Preparar el pendrive

1. Consigue la ISO. Elige una opción:
   - **De este repo:** necesitas [Git LFS](https://git-lfs.com) en tu ordenador.
     ```bash
     git lfs install
     git clone https://github.com/CarlosRolan/server-boot.git
     ```
     Debe quedar `iso/proxmox-ve_9.3-1.iso` con 1,8 GB. Si pesa menos de 1 KB, falta Git LFS: instálalo y ejecuta `git lfs pull`. El botón **Download ZIP** de GitHub normalmente no incluye la ISO.
   - **De la web oficial**, si quieres una versión más nueva: <https://www.proxmox.com/en/downloads>
2. Comprueba que el SHA256 coincide con `iso/proxmox-ve_9.3-1.iso.sha256`, o con el de la web si la descargaste de ahí:
   - Windows (PowerShell): `Get-FileHash .\iso\proxmox-ve_9.3-1.iso`
   - Linux: `cd iso && sha256sum -c proxmox-ve_9.3-1.iso.sha256`
3. Graba la ISO con [Etcher](https://etcher.io), o con [Rufus](https://rufus.ie) en modo **DD**. **Esto borra el pendrive.**

### Cómo llevar este repo

- **Con internet (recomendado):** no hace falta llevarlo. Se descarga en el paso 3, sin la ISO, porque el servidor nuevo no tiene Git LFS.
- **En un segundo pendrive** (FAT32 o exFAT): copia la carpeta `server-boot`.
- **Todo en un solo pendrive:** usa [Ventoy](https://www.ventoy.net) y copia dentro la carpeta `server-boot`, que ya contiene la ISO. Arranca la ISO en **modo normal**, no en modo GRUB2: hay informes de que ese modo deja Proxmox sin arrancar después de instalarlo (ver [Problemas](#problemas)).

Aunque lleves el repo en un pendrive, los scripts necesitan internet para descargar los paquetes y Claude.

## 2. Instalar Proxmox

> **Atención:** el instalador borra por completo el disco que elijas. Antes, copia lo que quieras conservar y desconecta los discos que no quieras tocar.

1. Conecta el pendrive y arranca desde él (suele ser F2, F8, F11, F12 o Supr al encender).
2. Elige **Install Proxmox VE (Graphical)**.
3. Acepta la licencia y elige el **disco de destino**.
4. Indica país, zona horaria y teclado.
5. Pon una **contraseña de root** fuerte y un correo.
6. Configura la red:

   | Campo | Ejemplo |
   |---|---|
   | Management interface | La tarjeta que tiene el cable |
   | Hostname (FQDN) | `mi-servidor.local` |
   | IP address (CIDR) | `192.168.1.10/24`, una IP libre de tu red |
   | Gateway | `192.168.1.1`, normalmente tu router |
   | DNS server | `192.168.1.1` |

7. Revisa el resumen, instala, retira el pendrive y deja que reinicie.
8. Desde otro ordenador abre `https://IP-DEL-SERVIDOR:8006`. El aviso de certificado es normal en una instalación nueva.
9. Entra con usuario `root` y *Realm* **Linux PAM standard authentication**. El aviso de "No valid subscription" también es normal.

## 3. Copiar este repo al servidor

En el panel, abre **tu nodo → Shell**. Elige una opción.

**Desde internet**:

```bash
apt-get update; apt-get install -y git
git clone https://github.com/CarlosRolan/server-boot.git /root/server-boot
```

`apt-get update` dará errores 401 de `enterprise.proxmox.com`. Es normal: el paso 4 lo arregla. Si el repo es privado, Git pedirá tu usuario y un token de acceso, no tu contraseña.

**Desde un pendrive:**

```bash
lsblk                        # busca tu pendrive, por ejemplo sdb1
mount /dev/sdb1 /mnt
cp -r /mnt/server-boot /root/
umount /mnt
```

## 4. Preparar Proxmox

```bash
bash /root/server-boot/1-proxmox.sh
```

### Qué hace: usar Proxmox sin suscripción

Proxmox es gratuito, pero recién instalado busca las actualizaciones en sus repositorios de pago. Sin suscripción, `apt update` falla con `401 Unauthorized` y Proxmox no se actualiza.

| Repositorio | Suscripción | El script lo deja |
|---|---|---|
| `pve-enterprise` | Sí | Desactivado |
| `ceph` (enterprise) | Sí | Desactivado |
| `pve-no-subscription` | No | Activado |

El repositorio gratuito recibe los paquetes con menos pruebas que el de pago. Es lo habitual en servidores domésticos. El aviso de "No valid subscription" al entrar en el panel seguirá saliendo: es normal. Si tienes una suscripción activa, el script no cambia los repositorios.

Después actualiza todo con `full-upgrade` e instala las herramientas.

<details>
<summary>Hacer el cambio de repositorios a mano</summary>

Solo si no usas el script. Ejecuta esto como root en Proxmox VE 9:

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

`apt update` debe terminar sin errores 401. Si `full-upgrade` pregunta por `pve-enterprise.sources`, pulsa **N** para conservar tu versión.

</details>

### Durante la actualización

Antes de confirmar la actualización, mira la lista de paquetes que se van a quitar. Si aparece `proxmox-ve`, responde **n** y no sigas.

Comprueba las herramientas:

```bash
node -v; npm -v; python3 --version; git --version
```

Cuando termine:

```bash
reboot
```

## 5. Instalar Claude Code y la pestaña

Después del reinicio, en la Shell:

```bash
bash /root/server-boot/2-claude.sh
```

El script hace esto:

1. Crea el usuario `claude`, sin contraseña y sin `sudo`.
2. Instala Claude Code para ese usuario con el instalador oficial.
3. Crea `/home/claude/servidor`, donde empiezan los chats y se guardan los archivos.
4. Instala los plugins [caveman](https://github.com/JuliusBrussee/caveman) (respuestas cortas) y [ponytail](https://github.com/DietrichGebert/ponytail) (código mínimo). Son de terceros y ejecutan código como `claude`. Si no los quieres, borra ese bloque del script.
5. Programa el arranque de Claude al encender el servidor.
6. Guarda una copia de los archivos originales del panel y añade la pestaña.

## 6. Primer uso

1. Recarga Proxmox con **Ctrl+Shift+R**.
2. Entra como `root` y abre **tu nodo → Claude Code**.
3. Pulsa `n` para crear una sesión.
4. Inicia sesión con tu cuenta de Claude: abre en tu navegador el enlace que aparece y pega el código.
5. A la pregunta sobre la carpeta, elige **Yes, I trust this folder**.
6. Abre [claude.ai/code](https://claude.ai/code) o la app: la sesión debe aparecer ahí.

## Uso diario

| Tecla | Acción |
|---|---|
| Número | Entrar en una sesión abierta |
| `n` | Chat nuevo |
| `r` | Abrir un chat guardado. Si ya está abierto, entra en su sesión |
| `x 2` | Cerrar la sesión 2. El chat queda guardado |
| `Ctrl+b` y luego `d` | Volver a la lista sin cerrar la sesión |

- Cerrar la pestaña o el navegador **no** cierra Claude.
- Un chat debe tener una sola sesión. Si ves `DUPLICATE`, cierra las que sobren.
- El visor de la derecha muestra las imágenes de `/home/claude/servidor/imagenes`.

## Mantenimiento

**Actualizar Proxmox.** Usa `full-upgrade`, nunca `upgrade`: en Proxmox puede dejar paquetes a medias.

```bash
apt update && apt full-upgrade
```

**Si la pestaña desaparece tras actualizar,** vuelve a instalarla:

```bash
bash /opt/claude-panel/install.sh
```

Si Proxmox ha cambiado esa parte del panel, el instalador se detiene sin tocar nada y habrá que adaptar `claude-panel/patch.py`.

**Volver al panel original de Proxmox:**

```bash
proxmox-web-restore
```

Solo quita la pestaña. No borra chats, archivos ni contenedores. Si el panel no carga, ejecútalo por SSH o con pantalla y teclado. Si fallara: `apt install --reinstall pve-manager`.

**Librerías de Python.** El comando es `python3`. Debian no deja instalar librerías con `pip` en todo el sistema, para no romperlo. Usa un entorno por proyecto:

```bash
python3 -m venv .venv
.venv/bin/pip install NOMBRE
```

**Tus aplicaciones.** Instálalas en contenedores, no en el propio Proxmox. Así un fallo no afecta a todo el servidor.

**Cambiar la ISO por una más nueva.** Pon la ISO y su `.sha256` en `iso/`, borra las anteriores y cambia la versión en este README. GitHub guarda también las versiones antiguas, y cada una ocupa espacio de Git LFS. El límite por archivo en cuentas Free y Pro es de 2 GB.

**Arranque de contenedores.** Para que un contenedor se encienda con el servidor, activa **contenedor → Options → Start at boot**.

**Mover el servidor a otra red.** La IP es fija. Antes de moverlo, cambia `address` y `gateway` en `/etc/network/interfaces` y la IP en `/etc/hosts`. Si no, necesitarás pantalla y teclado.

## Seguridad

**Por qué Claude está en el servidor y no en una máquina virtual:** así puede ver el estado real de Proxmox y ayudarte a administrarlo. A cambio, no tiene el aislamiento de una máquina virtual.

**Por eso usa un usuario aparte:**

- `claude` no tiene contraseña ni `sudo`. No puede cambiar el sistema ni controlar tus contenedores.
- Lo que necesite root te lo da como comando, y tú decides si lo ejecutas en la Shell. Léelo antes.
- Los scripts que ejecuta root están en `/opt/claude-panel`, donde `claude` no puede escribir.
- Solo `root@pam` ve la pestaña y las imágenes.

**No abras el puerto 8006 a internet.** Para entrar desde fuera, usa una VPN. Remote Control no necesita abrir puertos.

**No subas a este repo** contraseñas, tokens ni copias de `/home/claude/.claude`.

## Problemas

| Problema | Solución |
|---|---|
| `401 Unauthorized` en `apt update` | Ejecuta `1-proxmox.sh`: desactiva los repositorios de pago |
| La pestaña no aparece | Recarga con **Ctrl+Shift+R** y entra como `root` (PAM) |
| `Proxmox code has changed, nothing changed` | Tu versión de Proxmox es distinta. El panel sigue intacto |
| Una sesión sale como `waiting` | Espera una respuesta. Entra con su número y contesta |
| La sesión no sale en la app | Entra en ella y escribe `/remote-control` |
| *Kernel panic* tras instalar con Ventoy | Arranca en modo de recuperación y quita `rdinit=/vtoy/vtoy` de `/boot/grub/grub.cfg`. [Más información](https://forum.proxmox.com/threads/proxmox-ve-9-0-1-install-via-ventoy-kernel-panic.174830/) |

## Probado con

- Proxmox VE 9.3.1 (Debian 13) y Claude Code 2.1.348, en diciembre de 2026.
- La pestaña funciona en un servidor real. Los dos scripts se han probado de principio a fin en un Debian 13 limpio y aislado, pero **todavía no en una instalación nueva desde la ISO**.
- Pruebas del selector: `python3 claude-panel/test_panel.py`
