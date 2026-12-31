# Remote Control y comandos en el asistente

El panel abre un `claude -p` por mensaje y lo cierra al terminar. Remote Control necesita un proceso que siga vivo, así que un chat con Remote Control tiene uno propio y los demás no cambian.

- `ClaudeLive.qml`: el proceso abierto. Se le escribe por stdin (`stream-json`) y se le pide `remote_control`, `set_model`, `set_permission_mode`, `apply_flag_settings` e `interrupt` como `control_request`.
- `claudelive.js`: arma y lee esos mensajes, distingue lo escrito en otro dispositivo (por `uuid`) y filtra el menú. Sin Qt; se prueba en `tests/test_ai_assistant.sh`.
- `CliRuns.qml`: `lives` guarda los procesos por chat. Cada respuesta sigue siendo un `ClaudeCodeSession`, que lee de `live` en vez de su propio proceso.
- `SlashCommands.qml` y `CommandMenu.qml`: la lista sale de `initialize`, sin gastar tokens; la de los otros agentes, de `commands` en `cliagents.js`. Solo agy ejecuta comandos fuera de su pantalla: a Codex se le pide la skill con `$nombre` y a opencode, con palabras. `/rc`, `/model`, `/effort` y `/clear` actúan sobre el panel.

- `SharedAssistant.qml`: un solo asistente para todas las pantallas; con uno por pantalla se borraban los chats entre sí.

Opciones descartadas: dejar un proceso abierto en todos los chats (más memoria) y abrir `/rc` en una terminal (saca del panel).

Límites: se corta al reiniciar la shell, y cambiar de carpeta o de cuenta lo apaga. Con «Aceptar ediciones», una sesión abierta no permite comandos de antemano, porque ese permiso no se podría retirar al cambiar de modo.
