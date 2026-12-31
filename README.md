<h1 align="center">
  <img src="assets/logo.svg" alt="Logo de Caelestia" width="96">
  <br>
  Sukiestial
</h1>

<p align="center">
  Caelestia para KDE Plasma 6, más ligero y con el código en orden.
  <br>
  Un fork personal de <a href="https://github.com/caelestia-kde/caelestia">Caelestia KDE</a>, hecho por Matsuki Ender.
</p>

## Qué cambia

Sukiestial parte de Caelestia KDE 3.0.1. Se ve y se usa igual; lo que cambia está por dentro.

- **Menos memoria.** La shell en reposo baja de unos 613 MB a 435 MB, y con una conversación larga de IA abierta, de 1021 MB a 723 MB (PSS, en una sesión de prueba con una pantalla).
- **El chat de IA ya no pesa en los ajustes.** El historial vive en `~/.local/state/caelestia/ai-chats.json` en vez de `shell.json`, y solo se dibuja lo que se está viendo.
- **Archivos chicos.** Los paneles, servicios y módulos de C++ de la shell que pasaban de 800 líneas están separados por tema. La pantalla de bloqueo se quedó como estaba a propósito.
- **Modo juego que no interrumpe.** Mientras juegas, las notificaciones se guardan sin salir en pantalla.
- **Agentes de IA** (opencode, agy y Codex) como proveedores del asistente.
- **Cajones de Vesktop y Spotify** en la barra, si tienes el script de KWin `suki-cajones`.
- **Capturas de región:** clic izquierdo para editar, derecho para solo copiar.
- **Toda la interfaz en español de México.**
- **Correcciones:** las llaves de API se pueden poner aunque la API de Claude esté apagada, abrir la shell ya no pisa el modo de relleno del fondo y los plurales de las notificaciones se traducen bien.

Los nombres internos (`caelestia`, sus carpetas y su servicio) se quedan iguales para poder traer las mejoras del proyecto original.

## Instalar

Necesitas KDE Plasma 6 en Wayland, systemd y Qt 6.9 o más nuevo, en una distro basada en Arch, Fedora 42 o posterior, o Debian.

```bash
git clone --recurse-submodules -b sukiestial https://github.com/matsukiender-star/caelestia ~/sukiestial
cd ~/sukiestial
bash scripts/setup.sh
```

`caelestiakde.com/install.sh` instala el proyecto original, no este fork. El botón de actualizar de los ajustes está desactivado por lo mismo: para actualizar, haz `git pull` en la carpeta y corre `scripts/setup.sh` otra vez.

## Probar cambios

```bash
make test
make check
```

Si algo falla, revisa [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md). No reportes al proyecto original problemas que solo pasen aquí.

## Créditos

Casi todo el trabajo es de otras personas. La procedencia completa está en [PROVENANCE.md](PROVENANCE.md).

- [caelestia-dots/shell](https://github.com/caelestia-dots/shell) y [caelestia-dots/caelestia](https://github.com/caelestia-dots/caelestia), de [soramanew](https://github.com/soramanew): el diseño y la shell de origen.
- [caelestia-kde/caelestia](https://github.com/caelestia-kde/caelestia), de [ladybug-me](https://github.com/ladybug-me), [0xSolanaceae](https://github.com/0xSolanaceae) y sus colaboradores: el port a KDE Plasma del que sale este fork.

## Licencia

GPL-3.0 o posterior, igual que el original. Ver [LICENSE](LICENSE) y [docs/LICENCIAS.md](docs/LICENCIAS.md).
