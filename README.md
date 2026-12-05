# Arena Elemental

> 🎮 **Ahora trabajamos en la versión Godot, en la carpeta [`godot/`](godot/).** Es el mismo mundo abierto pasado a Godot 4.7.2. Para jugar sin instalar nada, descarga el ejecutable de Windows o Linux en [Releases](https://github.com/adamnouis3-alt/arena-elemental/releases/latest). Cómo abrirlo en Godot y jugar juntos: [godot/README.md](godot/README.md). La versión de navegador (`site/`) se queda como está y Vercel la sigue publicando, pero los cambios nuevos van a `godot/`.

Juego de navegador en 3D hecho con [Three.js](https://threejs.org/). No hace falta instalar nada: es HTML y JavaScript y se juega desde el navegador.

| Qué | Enlace | Archivo |
|---|---|---|
| **Mundo abierto 3D** (el juego principal, en el que trabajamos) | https://arena-elemental-five.vercel.app/mundo.html | `site/mundo.html` |
| Arena 1 contra 1 (la primera versión, en 2D/3D sencillo) | https://arena-elemental-five.vercel.app | `site/index.html` + `site/arena3d.js` |

> ⚠️ Si al abrir el juego ves la arena en 2D, estás en la página principal. El mundo abierto está en **`/mundo.html`**.

## El mundo abierto

- **Exploración:** biomas (pradera, bosque, desierto, tundra), ciclo de día y noche, clima, vuelo y monturas.
- **Combate:**
  - armas cuerpo a cuerpo (katana, dagas, espada, lanza, hacha, mandoble), cada una con su animación;
  - magia de 6 elementos, que solo funciona con el báculo en la mano.
- **Criaturas con nivel (1–200) y rareza:** Común, Poco común, Raro, Épico, Legendario, Mítico y Único.
- **Reino goblin:**
  - campamentos con empalizada, torres, trampas y un sistema de alarma;
  - goblins guerrero, explorador o asesino, arquero, chamán, escudero y el Rey goblin.
- **Razas con territorio:**
  - la Fortaleza orca, el Santuario élfico, la Ciudadela oscura y la Fortaleza enana;
  - cada una con su líder, sus guerreros y su estilo.
- **Mercados neutrales:** zonas seguras con mercaderes de cada raza. Ahí se compra y se vende con monedas de oro.
- **Árbol de habilidades** (tecla `K`): tres ramas, guerrero, arcano y explorador.
- **Construcción estilo ARK** (tecla `B`): suelos y paredes de madera, piedra y metal, puertas, ventanas, tejados, cofres, cama, antorchas y torretas defensivas.
- **Jefes:** Lobo Alfa, Titán de Magma y Wyvern de Tormenta.
- **Supervivencia:** hambre, sed, recolectar, fabricar, construir, domar mascotas y misiones de la Maestra Ilia.
- **Hechizos y fusión:** las criaturas sueltan esencias. Con ellas se fabrican hechizos en la mesa arcana y se fusionan con un arma.
- **Cooperativo online:** hasta 4 jugadores con código de sala (PeerJS, sin servidor propio).
- **Consola de administrador:** se abre con `º` o `F2`, y `/help` lista los comandos. Sirve para probar cosas, por ejemplo `/god`, `/spawn goblin 50` o `/teleport goblin_camp`.

## Estructura del repositorio

```
godot/           ← ⭐ versión Godot 4.7.2: la que desarrollamos ahora (ver godot/README.md)
site/            ← lo que publica Vercel (ver vercel.json)
  mundo.html     ← TODO el mundo abierto: CSS + HTML + JavaScript en un solo archivo
  index.html     ← arena 1 contra 1 (versión antigua, no tocar para el mundo abierto)
  arena3d.js     ← gráficos 3D de la arena antigua
serve.ps1        ← servidor local para Windows (PowerShell)
vercel.json      ← configuración de Vercel: publica la carpeta site/
CLAUDE.md        ← guía técnica detallada del código (para personas y para IA)
AGENTS.md        ← apunta a CLAUDE.md (para otras IA como Codex o Cursor)
```

El código de `mundo.html` está dividido en secciones. Al principio del `<script>` hay un **índice** y cada sección empieza con un comentario `/* ---------- nombre ---------- */`. La explicación completa de cada parte está en [CLAUDE.md](CLAUDE.md).

## Cómo probarlo en tu ordenador

El juego usa módulos de JavaScript, así que hay que abrirlo con un servidor local, no haciendo doble clic en el archivo.

**Windows (PowerShell):**
```powershell
powershell -ExecutionPolicy Bypass -File .\serve.ps1
```
Después abre http://127.0.0.1:8080/mundo.html

**Con Python (cualquier sistema):**
```bash
cd site
python -m http.server 8080
```

## Cómo publicar cambios

Cada cambio que llega a la rama `main` de GitHub lo publica Vercel automáticamente en menos de un minuto.

1. Antes de empezar, actualiza tu copia: `git pull`.
2. Haz el cambio y pruébalo en local.
3. Sube el cambio: `git add -A`, `git commit -m "qué has cambiado"` y `git push`.

También puedes editar desde la web de GitHub con el lápiz ✏️ del archivo y luego **Commit changes**.

## Cómo trabajamos en equipo

- **Avisa en Discord** de qué parte vas a tocar (por ejemplo «hago los orcos»), para no editar lo mismo a la vez.
- **Haz `git pull` siempre antes de empezar.** Todo el juego está en un archivo, así que es fácil pisarse.
- Haz **cambios pequeños y frecuentes**, con mensajes de commit claros en español.
- Si algo se rompe, GitHub guarda todas las versiones: en *History* se puede ver y recuperar cualquier versión anterior.
- Las reglas técnicas, como no cambiar el orden de `KINDS` o mantener los textos en español, están en [CLAUDE.md](CLAUDE.md).

## Ideas pendientes

- Misiones y reputación con cada raza.
- Más piezas de construcción: escaleras, rejas y techos inclinados.
- Mercaderes que cambian lo que venden con el tiempo.
