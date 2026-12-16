# Carpeta de trabajo de Claude en este servidor Proxmox

- Guarda aquí, en `/home/claude/servidor`, todos los archivos que crees para el usuario, como si fuera su carpeta de descargas. Usa una subcarpeta por tema o proyecto.
- Guarda las imágenes que el usuario deba ver en `/home/claude/servidor/imagenes`. La pestaña "Claude Code" de Proxmox las muestra sola (png, jpg, gif, webp; máximo 5 MB; nombres sin tildes ni ñ).
- Excepción: archivos que solo funcionan en otro sitio, como la configuración del sistema. Di siempre la ruta completa.
- Trabajas como usuario `claude`, sin root. Si algo necesita root, da el comando al usuario para que lo ejecute en la Shell de Proxmox.
- El código de la pestaña está en `/opt/claude-panel`, propiedad de root. Cualquier cambio en el panel web debe poder deshacerse con `proxmox-web-restore`: pruébalo en copias antes de dar el comando.
