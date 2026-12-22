# server-boot

[English](README.md) · **Español**

Punto de partida para montar un servidor **Proxmox VE 9** con **Claude Code** integrado en el panel web.

> Proyecto personal, **no oficial**. No está afiliado a Proxmox ni a Anthropic. Modifica dos archivos del panel web de Proxmox; guarda antes los originales y se puede deshacer con un comando. Úsalo bajo tu responsabilidad.

El repo tiene **dos partes independientes**:

| | Qué es | Para quién |
|---|---|---|
| **[Parte A](#parte-a-instalar-proxmox)** | Instalación básica de Proxmox VE 9, sin suscripción | Tienes una máquina vacía |
| **[Parte B](#parte-b-pestaña-claude-code)** | Claude Code en el panel web y un explorador de archivos del servidor | Ya tienes Proxmox VE 9 funcionando |

Si ya tienes Proxmox, ve directo a la parte B.

| Archivo | Parte | Qué hace |
|---|---|---|
| `1-proxmox.sh` | A | Repositorios sin suscripción, actualización completa y herramientas (Node, npm, Python, git, tmux, curl) |
| `2-claude.sh` | B | Usuario `claude`, Claude Code, carpeta de trabajo, arranque automático y pestañas |
| `claude-panel/` | B | Las pestañas: selector, explorador de archivos, parche del panel, instalador y restauración |

## Importante: hay que ejecutar los scripts

Instalar Proxmox **no** añade las pestañas Claude Code y Files. Para tenerlas, después de instalar Proxmox hay que ejecutar los scripts de este repo, como `root`, en la Shell de Proxmox (**tu nodo → Shell**):

1. `1-proxmox.sh` prepara y actualiza Proxmox. Si ya tienes el tuyo actualizado, puedes saltártelo e instalar solo las [herramientas necesarias](#b1-requisitos).
2. `2-claude.sh` instala Claude Code y crea las pestañas. **Sin este script no hay pestañas.**

Pasa los archivos a tu servidor como prefieras: descarga directa, `git`, `scp`, un USB… Copia **la carpeta completa**, porque `2-claude.sh` necesita `claude-panel/`.

La forma más rápida es descargarlos desde la propia Shell. Quedan en `/root/server-boot-main`, la ruta que usan los ejemplos de esta guía:

```bash
wget -qO- https://github.com/CarlosRolan/server-boot/archive/refs/heads/main.tar.gz | tar xz -C /root
```

---

# Parte A: instalar Proxmox

Esta parte instala un Proxmox normal. No incluye nada de Claude.

**Necesitas:**

- Un equipo de 64 bits (Intel o AMD) con virtualización activada en la BIOS (Intel VT-x o AMD-V).
- 8 GB de RAM o más recomendados, y un disco que se pueda **borrar entero**.
- Conexión por cable a la red e internet.
- Un pendrive.

## A1. Preparar el pendrive

1. Descarga la ISO de **Proxmox VE 9** de la web oficial: <https://www.proxmox.com/en/downloads>
2. Comprueba que su SHA256 coincide con el de la web:
   - Windows (PowerShell): `Get-FileHash .\proxmox-ve_9.3-1.iso`
   - Linux: `sha256sum proxmox-ve_9.3-1.iso`

   Este repo se preparó con la 9.3-1 para Intel/AMD: `cc4fc97b9ac3a5712ad5b665195753571923a18e11f5c2ebb113fdc29a50bd36`
3. Graba la ISO con [Etcher](https://etcher.io), o con [Rufus](https://rufus.ie) en modo **DD**. **Esto borra el pendrive.**

## A2. Instalar Proxmox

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

## A3. Configurar y actualizar Proxmox

Con los [scripts ya en tu servidor](#importante-hay-que-ejecutar-los-scripts), en **tu nodo → Shell**:

```bash
bash /root/server-boot-main/1-proxmox.sh
```

### Arreglar `401 Unauthorized`: actualizar sin suscripción

Proxmox es gratuito, pero recién instalado busca las actualizaciones en sus repositorios de pago. Sin suscripción, `apt update` falla y Proxmox no se actualiza:

```text
Error: Failed to fetch https://enterprise.proxmox.com/debian/pve/dists/trixie/InRelease  401  Unauthorized
Error: The repository 'https://enterprise.proxmox.com/debian/pve trixie InRelease' is not signed.
```

**`1-proxmox.sh` lo arregla solo.** Desactiva los repositorios de pago y activa el gratuito:

| Repositorio | Suscripción | El script lo deja |
|---|---|---|
| `pve-enterprise` | Sí | Desactivado |
| `ceph` (enterprise) | Sí | Desactivado |
| `pve-no-subscription` | No | Activado |

El repositorio gratuito recibe los paquetes con menos pruebas que el de pago. Es lo habitual en servidores domésticos. El aviso de "No valid subscription" al entrar en el panel seguirá saliendo: es normal. Si tienes una suscripción activa, el script no cambia los repositorios.

Después actualiza todo con `full-upgrade` e instala las herramientas.

**Para arreglarlo a mano,** ejecuta esto como root en Proxmox VE 9:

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

Con esto tienes un Proxmox completo y actualizado. La parte B es opcional.

## A4. Mantenimiento de Proxmox

**Actualizar Proxmox.** Usa `full-upgrade`, nunca `upgrade`: en Proxmox puede dejar paquetes a medias.

```bash
apt update && apt full-upgrade
```

**Librerías de Python.** El comando es `python3`. Debian no deja instalar librerías con `pip` en todo el sistema, para no romperlo. Usa un entorno por proyecto:

```bash
python3 -m venv .venv
.venv/bin/pip install NOMBRE
```

**Mover el servidor a otra red.** La IP es fija. Antes de moverlo, cambia `address` y `gateway` en `/etc/network/interfaces` y la IP en `/etc/hosts`. Si no, necesitarás pantalla y teclado.

## A5. Problemas de Proxmox

| Problema | Solución |
|---|---|
| `401 Unauthorized` en `apt update` | [Cambia al repositorio gratuito](#arreglar-401-unauthorized-actualizar-sin-suscripción). `1-proxmox.sh` lo hace solo |

---

# Parte B: pestaña Claude Code

Añade [Claude Code](https://code.claude.com/docs) a un Proxmox VE 9 ya instalado:

- Claude Code **en el propio servidor**, con un usuario aparte y sin root.
- Una pestaña **Claude Code** en el panel, con selector de sesiones y visor de los archivos del chat abierto.
- Una pestaña **Files**: un explorador de archivos del servidor.
- Control remoto desde la app de Claude o [claude.ai/code](https://claude.ai/code).
- Un comando para volver al panel original de Proxmox.

```text
┌──────────────┬───────────────────────────┬─────────────────────┐
│ Search       │                           │ Chat files        » │
│ Claude Code ◄│   Terminal de Claude      │ ▸ images/a.png      │
│ Files        │                           │   notas.md          │
│ Summary      │                           │ ┌─────────────────┐ │
│ Shell        │                           │ │ archivo elegido │ │
│              │                           │ └─────────────────┘ │
└──────────────┴───────────────────────────┴─────────────────────┘
```

## B1. Requisitos

- Proxmox VE 9. El instalador se detiene sin cambiar el panel si tu versión no es compatible.
- Una cuenta de Claude con acceso a Claude Code.
- Entrar en el panel como `root` (PAM).
- Las herramientas. Si hiciste la parte A, ya las tienes. Si no:

```bash
apt update
apt install --no-install-recommends curl git tmux nodejs python3 cron
```

## B2. Instalar

Con los [scripts ya en tu servidor](#importante-hay-que-ejecutar-los-scripts), en **tu nodo → Shell**:

```bash
bash /root/server-boot-main/2-claude.sh
```

El script hace esto:

1. Crea el usuario `claude`, sin contraseña y sin `sudo`.
2. Instala Claude Code para ese usuario con el instalador oficial.
3. Crea `/home/claude/workspace`, donde empiezan los chats y se guardan los archivos.
4. Programa el arranque de Claude al encender el servidor.
5. Guarda una copia de los archivos originales del panel y añade las pestañas.

## B3. Primer uso

1. Recarga Proxmox con **Ctrl+Shift+R**.
2. Entra como `root` y abre **tu nodo → Claude Code**.
3. Pulsa `n` para crear una sesión.
4. Inicia sesión con tu cuenta de Claude: abre en tu navegador el enlace que aparece y pega el código.
5. A la pregunta sobre la carpeta, elige **Yes, I trust this folder**.
6. Abre [claude.ai/code](https://claude.ai/code) o la app: la sesión debe aparecer ahí.

## B4. Uso diario

| Tecla | Acción |
|---|---|
| Número | Entrar en una sesión abierta |
| `n` | Chat nuevo |
| `r` | Abrir un chat guardado. Si ya está abierto, entra en su sesión |
| `x 2` | Cerrar la sesión 2. El chat queda guardado |
| `Ctrl+b` y luego `d` | Volver a la lista sin cerrar la sesión |

- Cerrar la pestaña o el navegador **no** cierra Claude.
- Un chat debe tener una sola sesión. Si ves `DUPLICATE`, cierra las que sobren.
- El visor de la derecha muestra los archivos del chat abierto en la pestaña: imágenes (PNG, JPG, GIF, WebP) y Markdown (`.md`, con formato). Una imagen es de un chat si el chat nombra su ruta completa; un `.md`, si el chat lo creó o editó con las herramientas Write o Edit de Claude (no con un script). En los dos casos debe estar dentro de `/home/claude/workspace`, pesa hasta 5 MB y su ruta no tiene espacios, tildes ni ñ. El nombre del chat abierto sale encima de su terminal. Pulsa un archivo de la lista de arriba para abrirlo; la flecha `»` oculta el visor. Los archivos de otros chats abiertos no salen; en la lista de sesiones el visor está vacío. El HTML dentro de un `.md` se ve como texto y sus imágenes no se cargan.

### Pestaña Files

**tu nodo → Files** muestra todas las carpetas del servidor, bajo el nombre que le pusiste.

| Botón | Acción |
|---|---|
| **Reload** | Volver a leer la carpeta |
| **Download** | Guardar en tu ordenador el archivo seleccionado |
| **Upload** | Copiar un archivo de tu ordenador a la carpeta seleccionada |
| **New folder** | Crear una carpeta dentro de la seleccionada |

- La ruta de arriba a la derecha indica dónde estás. Si hay un archivo seleccionado, se sube a su carpeta.
- No puede borrar, renombrar ni sobrescribir nada. Si el nombre ya existe, la subida se detiene.
- Los archivos nuevos son del dueño de la carpeta donde están. En las carpetas de `claude`, Claude puede usarlos.
- No se pueden descargar carpetas, y los archivos se suben de uno en uno.
- Muestra los archivos del servidor Proxmox, no los de dentro de sus máquinas virtuales.

Los botones salen en el idioma de tu panel, salvo **New folder**.

## B5. Mantenimiento de las pestañas

**Si las pestañas desaparecen tras actualizar,** vuelve a instalarlas:

```bash
bash /opt/claude-panel/install.sh
```

Si Proxmox ha cambiado esa parte del panel, el instalador se detiene sin tocar nada y habrá que adaptar `claude-panel/patch.py`.

**Volver al panel original de Proxmox:**

```bash
proxmox-web-restore
```

Solo quita las pestañas. No borra chats ni archivos. Si el panel no carga, ejecútalo por SSH o con pantalla y teclado. Si fallara: `apt install --reinstall pve-manager`.

## B6. Seguridad

**Por qué Claude está en el servidor y no en una máquina virtual:** así puede ver el estado real de Proxmox y ayudarte a administrarlo. A cambio, no tiene el aislamiento de una máquina virtual.

**Por eso usa un usuario aparte:**

- `claude` no tiene contraseña ni `sudo`. No puede cambiar el sistema ni administrar Proxmox.
- Lo que necesite root te lo da como comando, y tú decides si lo ejecutas en la Shell. Léelo antes.
- Los scripts que ejecuta root están en `/opt/claude-panel`, donde `claude` no puede escribir.
- Solo `root@pam` ve las pestañas, el visor y los archivos.
- La pestaña Files funciona como root, igual que la Shell de Proxmox: puede leer todo el servidor y añadir archivos en cualquier carpeta.

**No abras el puerto 8006 a internet.** Para entrar desde fuera, usa una VPN. Remote Control no necesita abrir puertos.

**No publiques** `/home/claude/.claude`: contiene tus chats y tu acceso a Claude.

## B7. Problemas de la pestaña

| Problema | Solución |
|---|---|
| Las pestañas no aparecen | Recarga con **Ctrl+Shift+R** y entra como `root` (PAM) |
| `Proxmox code has changed, nothing changed` | Tu versión de Proxmox es distinta. El panel sigue intacto |
| Una sesión sale como `waiting` | Espera una respuesta. Entra con su número y contesta |
| Se cortó una subida | Vuelve a subir el archivo. Puede quedar un archivo oculto `.upload-…` en la carpeta, que puedes borrar desde la Shell |
| La sesión no sale en la app | Entra en ella y escribe `/remote-control` |
| La app muestra el mismo chat dos veces | Remote Control no pudo reconectar y Claude creó otra entrada. Archiva la vieja en la app. Los chats que reabres con `r` conservan su nombre |

---

## Probado con

- Proxmox VE 9.3.1 (Debian 13) y Claude Code 2.1.348, en diciembre de 2026.
- La pestaña Claude Code funciona en un servidor real. La pestaña Files se ha probado en un navegador con el código de Proxmox, en una copia aislada. Los dos scripts se han probado de principio a fin en un Debian 13 limpio y aislado, pero **todavía no en una instalación nueva desde la ISO**.
- Pruebas del selector y del visor: `python3 claude-panel/test_panel.py` y `node claude-panel/test_markdown.js`
- Pruebas del explorador, como root en Proxmox: `perl -T claude-panel/test_files.pl`

## Licencia

[AGPL-3.0](LICENSE), la misma que usa Proxmox VE. Proxmox es una marca de Proxmox Server Solutions GmbH, y Claude, de Anthropic.
