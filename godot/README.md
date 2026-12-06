# Arena Elemental · versión Godot

**Esta es la versión en la que trabajamos a partir de ahora.** Es el mundo abierto de `site/mundo.html` pasado a un proyecto nativo de **Godot 4.7.2** (GDScript, renderizador *Compatibility*). La versión de navegador sigue en `site/` y Vercel la sigue publicando, pero los cambios nuevos se hacen aquí.

## Cómo jugar

**Sin instalar nada:** descarga el zip de Windows o Linux de la última versión en [Releases](https://github.com/adamnouis3-alt/arena-elemental/releases/latest), descomprímelo y ábrelo.

**Desde el código:**

1. Instala **Godot 4.7.2** (versión estándar, no la .NET): https://godotengine.org/download
2. Clona el repositorio: `git clone https://github.com/adamnouis3-alt/arena-elemental.git`
3. Abre Godot → **Importar** → elige `godot/project.godot` → **Importar y editar**. La primera vez tarda un poco porque importa los modelos.
4. Pulsa **F5** (o el botón ▶) para jugar.

También desde la terminal: `godot --path godot/`

### Controles

| Tecla | Acción |
|---|---|
| WASD / flechas | moverse |
| ratón | mirar |
| clic | atacar · con espada, clic derecho o F: golpe potente |
| magia (báculo en la mano) | clic: bola (10 de maná) · clic derecho: ataque poderoso (3 s, 33) · R: ulti (10 s, todo el maná, mínimo 100) · F: escudo (2 s, 20). Cargando andas despacio y un golpe lo corta |
| Espacio | saltar (tres veces seguidas: volar) · G volar · Z bajar en vuelo |
| Mayús / C | correr / esquivar |
| E | usar, recoger, domar, hablar |
| H | montar / bajar de la mascota |
| 1-8 · Q | elegir elemento (fuego, rayo, hielo, veneno, oscuridad, viento, tierra, luz) · siguiente elemento |
| X | cambiar entre arma y báculo |
| Y / T | comer / beber poción |
| V | primera o tercera persona |
| B | construir (1-6 o rueda: pieza, R girar, clic colocar, X o clic derecho quitar) |
| I / Tab | inventario |
| K | árbol de habilidades (1 punto por nivel) |
| L | clase (se elige una vez) y atributos (3 puntos por nivel) |
| E (junto a un mercader) | comerciar con monedas de oro en los mercados neutrales |
| º / F2 | consola de administrador (`/help`) |
| Esc | pausa (guarda la partida) / cerrar panel |

La partida se guarda sola cada 5 s, al pausar y al cerrar la ventana (`user://mundo-save-v2.json`).

## Jugar juntos (cooperativo)

Hasta 4 jugadores. El que crea la sala es el **anfitrión**: su ordenador manda en el mundo (criaturas, botín, campamentos).

1. **Anfitrión:** en la pantalla de inicio, escribe tu nombre y pulsa **Crear sala cooperativa**. Aparece el código de la sala (`IP:24680`).
2. **Los demás:** escribe ese código en el campo *IP:PUERTO* y pulsa **Unirse a una sala**.

Es conexión directa (ENet, UDP), sin servidor intermedio:

- **Misma red (casa, LAN):** usa la IP local del anfitrión, por ejemplo `192.168.1.20:24680`.
- **Por Internet:** lo más fácil es instalar [Tailscale](https://tailscale.com/) o ZeroTier los dos y usar la IP de Tailscale del anfitrión (`100.x.y.z:24680`). La otra opción es abrir el puerto **UDP 24680** en el router del anfitrión y usar su IP pública.
- Las salas de Godot **no** son compatibles con las de la versión de navegador (PeerJS).

## Estructura

```
godot/
  project.godot        ← proyecto (renderizador Compatibility)
  scenes/main.tscn     ← escena principal
  scripts/core/        ← utilidades (matemáticas compatibles con JavaScript, ruido, generador aleatorio)
  scripts/data/        ← tablas del juego (leídas de data/reference_tables.json)
  scripts/sim/         ← la lógica del juego, sin gráficos: mundo, jugador, combate, criaturas, goblins, hechizos…
  scripts/net/         ← cooperativo (ENet)
  scripts/game/        ← lo visual: escena, modelos, efectos, cielo, interfaz
  assets/              ← modelos GLB (lobo, jabalí, oso) y shaders
  data/                ← tablas y datos de prueba extraídos de mundo.html
  tests/               ← pruebas automáticas
  tools/               ← scripts de Node que regeneran data/ desde mundo.html
  reference/           ← copia de mundo.html de la que se hizo la migración (solo lectura)
  MIGRATION.md         ← estado sistema por sistema: qué está hecho, qué está probado, qué falta
```

La lógica (`scripts/sim/`) no dibuja nada: los gráficos (`scripts/game/`) leen su estado cada fotograma. Así las pruebas pueden ejecutar el juego sin ventana.

## Exportar el juego (ejecutables)

`export_presets.cfg` trae dos perfiles, **Linux** y **Windows**. Hacen falta las plantillas de exportación de Godot 4.7.2 (en el editor: *Editor → Gestionar plantillas de exportación → Descargar*). Después:

```bash
cd godot
./godot-check --export-release Linux build/linux/ArenaElemental.x86_64
./godot-check --export-release Windows build/windows/ArenaElemental.exe
```

Cada uno es un solo archivo con todo dentro. La carpeta `build/` no se sube a git.

**Automático en GitHub:** el flujo `.github/workflows/godot-export.yml` hace lo mismo en la nube. En GitHub, *Actions → Exportar Godot → Run workflow*, escribe la versión (por ejemplo `0.1.6`) y publica `ArenaElemental-godot-windows.zip` y `ArenaElemental-godot-linux.zip` en una release `godot-v<versión>`. También se lanza al subir una etiqueta `godot-v*`. Además publica `ArenaElemental-update-4.7.2.pck`: desde la 0.1.6 el juego lo descarga solo al arrancar y, tras «Reiniciar ahora», ya va con la versión nueva (sin volver a descargar el zip). Si cambia la versión de Godot hay que descargar el zip otra vez.

## Pruebas

```bash
cd godot
./godot-check --script res://tests/compile_all.gd   # compila todos los scripts
./godot-check --script res://tests/run_all.gd       # todas las pruebas (~2 min)
ONLY_TEST=net ./godot-check --script res://tests/run_all.gd   # solo un archivo de pruebas
```

`godot-check` busca Godot en el PATH (`godot` o `godot4`) o en la variable `GODOT=/ruta/al/ejecutable`. Las pruebas no tocan tu partida guardada.

## Reglas para trabajar aquí

- Textos del juego y comentarios en **español**.
- `git pull` antes de empezar y avisa en Discord de qué parte tocas.
- Pasa `run_all.gd` antes de subir cambios. Si añades un sistema, añade sus pruebas y actualiza `MIGRATION.md`.
- No subas la carpeta `.godot/` (es caché; ya está en `.gitignore`).
- La generación del mundo reproduce exactamente la de `mundo.html` (mismas tiradas aleatorias). Si cambias el orden de las tiradas, cambia el mundo y fallan las pruebas de `worldgen`.

## Créditos

- **Castell de Sant Ferran** (`assets/sant_ferran/`): contiene información de OpenStreetMap, © colaboradores de OpenStreetMap, disponible bajo la [Open Database License (ODbL) 1.0](https://opendatacommons.org/licenses/odbl/1-0/); datos catastrales: Dirección General del Catastro; alturas del terreno: © Instituto Geográfico Nacional (scne.es), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Detalles en `assets/sant_ferran/LICENSE.md`. Las tablas de contorno de `scripts/world/landmarks.gd` derivan de esos datos (ODbL 1.0).
- Modelos de orcos (`assets/orc/`), oso, lobo y jabalí: hechos por el equipo.
- Motor: [Godot Engine](https://godotengine.org) (MIT).
