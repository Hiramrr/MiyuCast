# Instrucciones para agentes

Deja MiyuCast abierta al terminar cualquier tarea. No cierres la app como paso de limpieza después de compilar, probar o revisar cambios.

Si necesitas reiniciarla para aplicar una actualización, vuelve a abrirla y comprueba que siga ejecutándose antes de entregar el trabajo. Solo déjala cerrada si el usuario lo pide.

## Cómo abrirla para que no la cierre tu sesión

Abre la app instalada solo con `./build.sh install` o `open /Applications/MiyuCast.app`. Nunca ejecutes el binario directamente para dejarlo corriendo (`/Applications/MiyuCast.app/Contents/MacOS/MiyuCast &`, `build/MiyuCast.app/Contents/MacOS/MiyuCast &`, `.build/release/MiyuCast &`, `nohup …`, `setsid …`). Si lo haces, la app queda como proceso hijo de tu sesión y el host del agente (T3 Code) la mata con `SIGKILL` cuando tu sesión termina, aunque tú no la hayas cerrado.

Ejecutar el binario directamente sí está bien para los modos de diagnóstico que terminan solos: `--snapshot`, `--snapshot-settings`, `--selftest`, `--bench`, `--bench-core` e `--iconset`.

Con `open` también hay riesgo: le pasa tu entorno a la app, incluida la marca `T3CODE_THREAD_ID` con la que T3 Code identifica los procesos que debe matar al cerrar tu sesión. `AgentEnvironment.detachIfTagged()` (en `Sources/MiyuCast/Platform/AgentEnvironment.swift`, llamado desde `main.swift`) quita esa marca al arrancar. No lo borres ni lo saltes.

Para reiniciar la app, no uses `kill -9` ni `killall`. Usa `./build.sh install`, que ya la cierra y la vuelve a abrir, o `pkill -x MiyuCast; open /Applications/MiyuCast.app`. Después comprueba con `pgrep -xl MiyuCast` que siga en ejecución.

Si la app se cerró sin que nadie lo pidiera, revisa quién la mató antes de suponer que fue un fallo:

```bash
/usr/bin/log show --last 1d --style compact --predicate 'process == "launchd" AND eventMessage CONTAINS "exited due to"' | grep MiyuCast
```

`sent by pkill` es normal: es `build.sh install` reiniciándola. `sent by T3 Code` significa que la abrieron de una de las formas prohibidas arriba.
