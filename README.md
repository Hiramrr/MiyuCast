<p align="center">
  <img src="Resources/AppIcon.png" alt="Logo de MiyuCast" width="128" height="128" />
</p>

<h1 align="center">MiyuCast</h1>

<p align="center">
  Lanzador para macOS al estilo Aqua (Mac OS X 10.0–10.4): Swift + AppKit nativo, sin Electron ni SwiftUI.
</p>

<p align="center">
  <img alt="macOS 13+" src="https://img.shields.io/badge/macOS-13%2B-007AFF?style=flat-square" />
  <img alt="Swift 5.10+" src="https://img.shields.io/badge/Swift-5.10%2B-F05138?style=flat-square" />
  <img alt="AppKit nativo" src="https://img.shields.io/badge/UI-AppKit%20nativo-1D6FE2?style=flat-square" />
  <a href="LICENSE"><img alt="Licencia MIT" src="https://img.shields.io/badge/Licencia-MIT-2EA043?style=flat-square" /></a>
</p>

## Requisitos

- macOS 13 (Ventura) o superior
- Xcode Command Line Tools (Swift 5.10+)
- Rust / Cargo (para compilar `core-rs`)

## Instalar

```bash
git clone https://github.com/Hiramrr/MiyuCast.git
cd MiyuCast
./build.sh install   # compila, copia a /Applications y abre
```

Atajo por defecto: **⌥ Espacio** (se cambia desde el ícono de la barra de menús → Atajo).
Portapapeles: **⇧⌘V** (se cambia desde la barra de menús → Atajo del portapapeles, o escribiendo «portapapeles» / «clipboard»).

## Teclas

| Tecla | Acción |
|---|---|
| ↩ | Abrir / copiar cálculo |
| Tab | Explorar carpeta / encadenar cálculo / completar |
| ⌘↩ | Mostrar en Finder |
| ⌘C / ⌘⇧C | Copiar ruta / resultado |
| ⌘⌫ (sin texto) | Quitar de «Lo que más usas» · en un agente: marcarlo como leído |
| ⌘⇧⌫ (en un agente) | Marcar como leídos todos los agentes de Recientes |
| ⌘1 | Todas las apps (otra vez: volver a la búsqueda) |
| ⌘2…⌘9 | Abrir el resultado N |
| ↑ ↓ · ⌃N ⌃P · ⌃J ⌃K | Moverse |
| esc | Borrar la búsqueda / cerrar |

## Apariencia

Desde el ícono de la barra de menús → **Apariencia**, o escribiendo «tema» en el propio lanzador:

- **Temas**:
  - *Clásicos*: Aqua, Aqua Grafito, Platinum (Mac OS 9).
  - *Artesanales*: Archivo (claro, oscuro o según el sistema), Papel (editorial cálido con serif y marcador bermellón), Estudio (chasis mate industrial con visor oscuro y LED naranja), Cianotipo (plano arquitectónico azul prusia con retícula técnica), Medianoche (cristal oscuro translúcido con luz especular) y Terminal (fósforo con líneas de barrido).
  - *Modernos*: Moderno claro/oscuro (con desenfoque) o según el sistema.
  - *Paletas*: Nord, Catppuccin Latte y Mocha, Rosé Pine y Dawn, Tokyo Night, Gruvbox claro y oscuro, Kanagawa, Everforest, Dracula, Solarized claro y oscuro.
- **Color de acento** (temas modernos, Medianoche, paletas y Terminal; con ajuste automático de contraste).
- **Densidad** cómoda o compacta y **resultados visibles** (5, 8, 10 o 12).

## Todas las apps

Una cuadrícula con todas las apps instaladas, como la biblioteca de apps de Spotlight o Launchpad.
Ábrela con **⌘1** desde el lanzador, escribiendo «apps» / «aplicaciones» / «launchpad» → **Todas las apps**, o desde la barra de menús → **Todas las apps**.

- Escribe para filtrar (también por el nombre en español o el del archivo).
- **← ↑ ↓ →** (o ⌃N ⌃P ⌃B ⌃F) para moverse, **↩** o un clic para abrir, **⌘↩** para mostrarla en Finder, **⌘2…⌘9** para las primeras en pantalla.
- Clic derecho: abrir, mostrar en Finder, copiar ruta o salir de la app si está abierta (las abiertas llevan un punto bajo el nombre).
- **esc** borra el filtro, luego vuelve a la búsqueda; **⌘1** vuelve directo.

## Memoria

MiyuCast aprende de lo que abres: apps, comandos, **archivos, carpetas, enlaces y búsquedas web**.
Lo que más usas aparece al abrir el lanzador sin escribir nada, y al teclear sale de memoria al instante
(sin esperar a Spotlight), por encima de lo demás. También recuerda qué elegiste para cada cosa que
tecleaste, así «c» acaba siendo *tu* Chrome o *tu* Calendario. Los archivos que ya no existen se olvidan solos.

Para quitar algo de «Lo que más usas»: con el lanzador vacío, selecciónalo y pulsa **⌘⌫**, o haz **clic derecho →
Quitar de lo más usado** sobre cualquier resultado. Se olvida también lo aprendido de lo que tecleaste para él (sigue
pudiéndose buscar). Para empezar de cero: barra de menús → **Borrar historial…**

## Qué busca

- **Portapapeles (texto e imágenes)**: guarda texto, enlaces, colores hex e imágenes copiadas (capturas, navegador, Finder) con miniaturas y vista previa lateral. Ábrelo con **⇧⌘V** o escribiendo «portapapeles»; **↩** vuelve a copiar, **⌘↩** revela la imagen en Finder o abre un enlace, **⌘P** fija/desfija, **⌘⌫** elimina y clic derecho permite **Guardar imagen como…**. Ignora entradas confidenciales de gestores de contraseñas.
- **Apps** (`/Applications`, `/System/Applications`, `~/Applications`), también por su nombre en español: "calculadora", "ajustes". Las apps abiertas muestran un punto junto a su etiqueta y pueden cerrarse con clic derecho.
- **Archivos y carpetas** de tu carpeta de inicio desde Spotlight, o navegando rutas directamente con `~/` o `/` (pulsa **Tab** para bajar de carpeta; `~/.` muestra archivos ocultos).
- **Comandos**: bloquear, suspender, apagar pantalla, reiniciar, apagar, cerrar sesión, vaciar papelera, modo oscuro, silenciar sonido, captura de pantalla.
- **Paneles de Ajustes del Sistema** (Wi‑Fi, Bluetooth, Sonido, Batería…).
- **Calculadora y conversor de unidades**: `12*(3+4)/2`, `sqrt(2)`, `2^10`, `5!`, `100 km a mi`, `72 f a c`, `16 gb a mb`. **↩** copia el resultado y **Tab** lo pasa al buscador para encadenar cálculos.
- **Enlaces y atajos web**: `github.com`, `gh swift`, `yt lofi`, `w alan turing`, `g …`, `ddg …`, `maps …`, `tr …`, más búsqueda en Google como último resultado.
- **Comandos con «!»**: `!google`, `!github`, `!youtube`, `!ddg`, `!maps`, `!trad` y tus atajos propios abren la búsqueda en el navegador, cada uno con el logo oficial del servicio. Escribe solo `!` para ver la lista; **↩** o **Tab** completan el comando.
  - `!imagen gatos` muestra las imágenes ahí mismo, en una galería: flechas para moverte, la vista previa la agranda, **↩** abre la página de donde viene y la última casilla abre la búsqueda completa en Google. Google no tiene API pública, así que MiyuCast carga la página en un WebKit oculto (se libera a los dos minutos sin usarlo). Si Google pide comprobar que no eres un robot, **↩** abre su página en una ventana; al pasarla, MiyuCast vuelve con las imágenes.
  - `!wiki alan turing` (o `!wikipedia …`) lista los artículos de Wikipedia en español; el seleccionado se abre ahí mismo con su imagen y sus primeros párrafos debajo. **↑ ↓** cambian de artículo y **↩** lo abre en el navegador.
  - `!dic efímero` (o `!diccionario …`, `!def …`) muestra las definiciones de los diccionarios que tengas activados en la app Diccionario de macOS, primero los de español, sin conexión. Las palabras quedan a la izquierda y la definición de la seleccionada a la derecha, con una acepción por línea (sin los ejemplos), la categoría en cursiva y la etimología aparte. **↑ ↓** cambian de diccionario, la rueda sobre la definición o **⇞ ⇟** la desplazan y **↩** abre la entrada completa en Diccionario. También reconoce formas conjugadas: `!dic corriendo` da «correr».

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

Capas de arriba abajo; cada una solo usa las de abajo. Un tipo por archivo.

```
Sources/
  MiyuCore/                  núcleo de búsqueda, solo Foundation (sin AppKit), con tests
    Fuzzy/                   Fuzzy (constantes, plegado), Query, SearchKey, KeyIndex (SoA),
                             FuzzyMatcher (puntuación) + Positions (resaltado), TopK
    Ranking/                 SearchIndex, Ranker (puntuación final), Frecency y RememberedItem (aprendizaje)
    Catalog/                 Item, ItemKind, IconSpec (+ OrbColor), Action
    Calculator/              Calculator (API) + Parser, UnitConverter
    Clipboard/               ClipboardEntry, ClipboardHistory (deduplicación, fijado, búsqueda y persistencia)
  MiyuCast/                  la app
    App/                     raíz de composición: main, LaunchMode, AppDelegate, StatusMenu, AppearanceMenu, WorkQueues
    Clipboard/               ClipboardStore (monitor NSPasteboard, imágenes PNG en disco, vista previa)
    Launcher/                la ventana: LauncherHost (crea/libera), LauncherController (+Keyboard, +Actions),
                             LauncherPanel, BlurBackground, ItemActions, KeyCode, ClosureMenuItem
    Search/                  SearchEngine (mantiene el índice y aprende), SearchSession (texto → resultados,
                             Spotlight con pausa), RememberedItems (Item ↔ lo que guarda Frecency)
    Catalog/                 de dónde salen los resultados
      Apps/                  AppScanner, LocalizedAppNames, AppCatalogCache (caché en disco)
      Commands/              SystemCommands, AppearanceCommands («Tema: …»), SettingsPanes
                             FileSearcher (Spotlight), QuickResults (cálculo, enlace, búsqueda web)
    Platform/                macOS: HotKey, Preferences, LoginItem, SystemActions, Memory
    UI/
      Views/                 LauncherRootView, ResultsView + ResultRowDrawer, SearchField, LauncherLayout, Metrics
      Appearance/            ajustes: ThemeID, AccentChoice, Density, Appearance (guardado, vista previa de temas)
      Themes/                ThemeRenderer (estilo plano) + Modern/Aqua/Platinum/Terminal/Archivo,
                             Palette, Palettes, ThemeFactory
      Drawing/               primitivas: Aqua (gel, orbes), Candy (caramelos y píldoras), Bitmap, SymbolImage,
                             PhotoFrame, AppIcon, BundledFonts, NSColor+Hex
      Icons/                 IconCache
      Preview/               vista previa lateral de imágenes, PDF y video
    Diagnostics/             --bench, --bench-core, --selftest, --snapshot, --snapshot-settings, --iconset
Tests/MiyuCoreTests/         swift test
core-rs/                     port del núcleo en Rust (solo para comparar)
Resources/
  AppIcon.png                ícono principal de la app (usado por --iconset y la barra de menús)
  Fonts/                     Katagami Sans y Mono (SIL OFL 1.1) para el tema Archivo
  ProviderLogos/             logos de proveedores de agentes
  ServiceLogos/              logos de servicios web para comandos con «!»
```

## Tests

```bash
swift test
```

## Licencia

Distribuido bajo la licencia [MIT](LICENSE). Las tipografías Katagami incluidas en `Resources/Fonts/` se distribuyen bajo [SIL OFL 1.1](Resources/Fonts/OFL-Katagami.txt).
