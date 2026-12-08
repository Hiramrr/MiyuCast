# MiyuCast

Lanzador para macOS al estilo Aqua (Mac OS X 10.0–10.4): Swift + AppKit nativo, sin Electron ni SwiftUI.

## Instalar

```bash
./build.sh install   # compila, copia a /Applications y abre
```

Atajo por defecto: **⌥ Espacio** (se cambia desde el ícono de la barra de menús → Atajo).

## Teclas

| Tecla | Acción |
|---|---|
| ↩ | Abrir |
| ⌘↩ | Mostrar en Finder |
| ⌘⇧C | Copiar ruta / resultado |
| ⌘⌫ (sin texto) | Quitar de «Lo que más usas» |
| ⌘1…⌘9 | Abrir el resultado N |
| ↑ ↓ · ⌃N ⌃P · ⌃J ⌃K | Moverse |
| esc | Borrar la búsqueda / cerrar |

## Apariencia

Desde el ícono de la barra de menús → **Apariencia**, o escribiendo «tema» en el propio lanzador:

- **Temas**: Aqua, Aqua Grafito, Platinum (Mac OS 9), Moderno claro/oscuro (con desenfoque) o según el
  sistema, Nord, Terminal (fósforo con líneas de barrido) y Archivo (el de mi sitio: papel con grano,
  tipografía Katagami, botones de caramelo y la píldora brillante como selección; claro, oscuro o según
  el sistema).
- **Color de acento** (temas modernos y Nord; en Terminal cambia el color del fósforo: verde, ámbar…).
- **Densidad** cómoda o compacta y **resultados visibles** (5, 8, 10 o 12).

## Memoria

MiyuCast aprende de lo que abres: apps, comandos, **archivos, carpetas, enlaces y búsquedas web**.
Lo que más usas aparece al abrir el lanzador sin escribir nada, y al teclear sale de memoria al instante
(sin esperar a Spotlight), por encima de lo demás. También recuerda qué elegiste para cada cosa que
tecleaste, así «c» acaba siendo *tu* Chrome o *tu* Calendario. Los archivos que ya no existen se olvidan solos.

Para quitar algo de «Lo que más usas»: con el lanzador vacío, selecciónalo y pulsa **⌘⌫**, o haz **clic derecho →
Quitar de lo más usado** sobre cualquier resultado. Se olvida también lo aprendido de lo que tecleaste para él (sigue
pudiéndose buscar). Para empezar de cero: barra de menús → **Borrar historial…**

## Qué busca

- **Apps** (`/Applications`, `/System/Applications`, `~/Applications`), también por su nombre en español: "calculadora", "ajustes".
- **Archivos y carpetas** de tu carpeta de inicio, desde el índice de Spotlight (MiyuCast no guarda índice propio).
- **Comandos**: bloquear, suspender, apagar pantalla, reiniciar, apagar, cerrar sesión, vaciar papelera, modo oscuro, captura de pantalla.
- **Paneles de Ajustes del Sistema** (Wi‑Fi, Bluetooth, Sonido, Batería…).
- **Calculadora**: `12*(3+4)/2`, `sqrt(2)`, `2^10`, `5!`. ↩ copia el resultado.
- **Enlaces** (`github.com`) y **búsqueda en Google** como último resultado.

## Algoritmo

Puntuación difusa de **fzy** (programación dinámica tipo Smith‑Waterman con huecos afines y bonus en inicios de palabra, camelCase y separadores; la misma familia que fzf v2 y nucleo), más:

1. **Bitmask de 64 bits por candidato**: descarta con una sola instrucción AND los que no contienen las letras.
2. **Escaneo de subsecuencia** antes de la programación dinámica.
3. **Buffers reutilizados**: cero asignaciones de memoria por tecla.
4. **Top‑K** con inserción binaria en vez de ordenar todo.
5. **Aprendizaje**: frecencia (frecuencia × recencia) + memoria de qué elegiste para cada prefijo que tecleaste.

`MiyuCast --bench` mide la búsqueda, `MiyuCast --selftest` mide la memoria y `MiyuCast --bench-core`
compara el núcleo Swift con el port en Rust (`core-rs/`) y verifica que den los mismos resultados.

## Estructura

```
Sources/
  MiyuCore/            núcleo de búsqueda, solo Foundation (sin AppKit), con tests
    Fuzzy/             Fuzzy (constantes, plegado), Query, SearchKey, KeyIndex (SoA), FuzzyMatcher, TopK
    Ranking/           SearchIndex + Ranker (puntuación final), Frecency (aprendizaje)
    Catalog/           Item y sus tipos (ItemKind, IconSpec, Action…)
    Calculator/        calculadora
  MiyuCast/            la app
    App/               main (modos de arranque), AppDelegate, StatusMenu, HotKey, Preferences
    Search/            SearchEngine (mantiene el índice), AppScanner, SystemCommands, FileSearcher (Spotlight), QuickResults
    Launcher/          LauncherController (+Keyboard), LauncherHost (crea/libera la ventana), LauncherPanel, ItemActions
    Search/RememberedItems  archivos/enlaces/búsquedas recordados ↔ Item
    UI/                Metrics, LauncherRootView, SearchField, ResultsView, Aqua/ (dibujo, IconCache), Archivo/ (botones de caramelo y píldoras), Preview/
      Theme/           Appearance (ajustes), ThemeRenderer (estilo plano) + Aqua/Platinum/Terminal/Archivo, BundledFonts, Themes (paletas)
    Diagnostics/       --bench, --bench-core, --selftest, --snapshot, --iconset
Tests/MiyuCoreTests/   swift test
core-rs/               port del núcleo en Rust (solo para comparar)
Resources/Fonts/       Katagami Sans y Mono (SIL OFL 1.1) para el tema Archivo
```

## Tests

```bash
swift test
```
