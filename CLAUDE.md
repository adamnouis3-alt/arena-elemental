# CLAUDE.md · Guía técnica de Arena Elemental

Esta guía es para cualquier persona o IA (Claude Code, Codex, Cursor…) que vaya a tocar el código. Léela entera antes de editar. Las explicaciones para jugadores están en el [README](README.md).

## Lo esencial

- **Versión principal: Godot.** El juego se desarrolla ahora en `godot/` (Godot 4.7.2, GDScript, renderizador Compatibility). Su guía está en [godot/README.md](godot/README.md) y el estado sistema por sistema en [godot/MIGRATION.md](godot/MIGRATION.md). Pruebas: `cd godot && ./godot-check --script res://tests/run_all.gd`. El resto de esta guía describe `site/mundo.html`, la versión de navegador de la que se hizo la migración; sirve de referencia, pero los cambios nuevos van a `godot/`.
- **Juego principal:** `site/mundo.html`. Es un solo archivo de unas 2.250 líneas con todo dentro: CSS, el HTML del HUD y los paneles, y un `<script type="module">` con toda la lógica.
- **Juego antiguo:** `site/index.html` y `site/arena3d.js` son la arena 1 contra 1. No se tocan al trabajar en el mundo abierto. Lo único que los une es el botón «Mundo abierto» del menú de la arena.
- **Sin compilación ni npm.** Three.js 0.164.1 y PeerJS 1.5.4 se cargan desde unpkg con un `importmap`. No añadas herramientas de build.
- **Publicación:** Vercel publica la carpeta `site/` en cada push a `main` (ver `vercel.json`). URL: https://arena-elemental-five.vercel.app/mundo.html
- **Idioma:** todo lo que ve el jugador está en **español**, con tildes y ñ. Los comentarios del código también van en español.

## Cómo orientarse en `mundo.html`

Al principio del `<script>` hay un **índice**. Cada sección empieza con un comentario de cabecera:

```js
/* ---------- nombre de la sección ---------- */
```

Busca `---------- ` para saltar de una sección a otra. El orden del archivo:

| Sección | Qué contiene | Nombres clave |
|---|---|---|
| CSS (`<style>`) | Estilos del HUD, inventario, consola, pantalla de inicio y táctil | `#inv`, `#adm`, `.cell`, `.panel` |
| HTML | HUD (barras, brújula, reloj), paneles (`#inv`, `#quest`, `#adm`), controles táctiles, pantalla `#start` | |
| Datos | Elementos, objetos, armas, báculos, equipo | `EL`, `KEYS`, `ITEMS`, `WPN`, `STF`, `EQUIP` |
| Terreno | Ruido, biomas, altura | `biome(x,z)`, `H(x,z)`, `ground(x,z)` |
| Motor | Renderer, cámara, bloom, cielo, hierba, agua | `renderer`, `scene`, `cam`, `composer` |
| Colisiones | Círculos en rejilla, cajas y superficies | `addCol`, `pushOut`, `groundAt` |
| Decorado | Santuario, ruinas, árboles, rocas, arbustos | `trees`, `rockData`, `bushes` |
| Partículas y luces | | `emit`, `burst`, `flash` |
| Personajes | Modelo del jugador y animaciones por arma | `mkHero`, `animHero`, `P` |
| Criaturas | Tabla de criaturas, modelos y creación | `MOB`, `KINDS`, `mobMesh`, `mkMob` |
| Niveles y rarezas | | `RARS`, `rollRar`, `TIERS`, `zoneLvl`, `mobName`, `mobLabel` |
| Jefes, aldea y cofres | | `LAIRS`, `VILLAGE`, `npc`, `CHESTS` |
| Hechizos y fusión | | `ESS`, `FUSE`, `FEL`, `fuse`, `fusProc`, `statusTick` |
| Goblins | Campamentos, alarma, túneles, trampas e IA | `CAMPS`, `raiseAlarm`, `populateCamp`, `updateCamps`, `campVis`, `gobAI` |
| Consola admin | Comandos `/…` | `runCmd`, `ADM_HELP`, `openAdm` |
| Combate | Daño, muerte, botín, magia, armas | `hurt`, `kill`, `SPELL`, `cast`, `ATK`, `meleeHit` |
| Progreso | Mascotas, monturas, construcción, fabricar, misiones | `tameEnt`, `PIECES`, `RECIPES`, `craft`, `QUESTS` |
| Interfaz | Inventario, entrada, HUD, cámara | `refreshInv`, `keys`, `hud`, `updateCam` |
| Simulación | Jugador y criaturas cada frame | `updatePlayer`, `updateMobs`, `updateBoss`, `spawnTick` |
| Red | Cooperativo con PeerJS | `net`, `onMsg`, `entsMsg`, `applyEnts` |
| Ciclo | Día y noche, clima, guardado, bucle | `updateSky`, `save`, `sim`, `frame` |

### Estilo del código

El código es **compacto**, con muchas sentencias por línea y nombres cortos (`P` = jugador, `o` = entidad, `c` = campamento). Al editar, **mantén ese estilo**: no reformatees secciones enteras ni lo pases por Prettier. Un diff gigante hace imposible que los compañeros vean qué cambió y provoca conflictos. Escribe código nuevo en el mismo estilo y añade un comentario corto en español cuando algo no sea obvio.

## Conceptos importantes

### Mundo con semilla (determinista)

El mundo se genera con `rnd = mulberry(20261204)`. Árboles, rocas, cofres, guaridas y campamentos se colocan **en orden**, consumiendo números de `rnd`, y todos los jugadores del cooperativo generan el mismo mundo porque usan la misma semilla.

**Regla:** si añades algo nuevo que use `rnd()` durante la generación, ponlo **después** de lo que ya existe, al final del bloque de generación. Si lo pones antes, se mueve todo lo demás de sitio.

### Criaturas

- `MOB` define cada tipo: `n` (nombre), `hp`, `dmg`, `spd`, `cd` (enfriamiento del ataque), `xp`, `loot` y `drops: [[objeto, min, max, probabilidad]]`. Los goblins además tienen `gob: 'gue'|'exp'|'arq'|'cha'|'esc'|'rey'`.
- `mobMesh(kind, opt)` construye las criaturas con primitivas de Three.js. El lobo y el jabalí cargan `site/models/open-world-wildlife.glb` y recurren a las primitivas si falla la carga. El archivo editable está en `artwork/open-world-wildlife.blend`. Conserva los nombres de las raíces y de los pivotes de cabeza, torso, patas, cola y mandíbula al exportar.
- `mkMob(kind, x, z, id, {lvl, rar})` crea la entidad y la añade a `ents`. Si no se pasa un nivel, lo calcula `zoneLvl(x,z)` según la distancia al centro, el bioma y la altura.
- **Nivel y rareza** multiplican la vida (`hp`), el daño (`o.dm`) y la experiencia (`o.xpv`). Los jefes (`o.boss`) conservan sus estadísticas base.
- La posición de una entidad está en `o.g.position`. `o.g` es el `THREE.Group` del modelo.

### ⚠️ `KINDS` es el índice de red

`KINDS` es una lista ordenada de tipos de criatura. El cooperativo envía el **índice** de esa lista, no el nombre. **Añade los tipos nuevos siempre al final** y nunca cambies el orden ni borres ninguno. Si lo haces, el anfitrión y los invitados verán criaturas distintas.

### Goblins y campamentos

- Cada campamento de `CAMPS` tiene `x, z, R`, `alarm` (0–100), `gate`, `door`, torres con `perch` y una lista de habitantes.
- Los goblins aparecen al acercarse a menos de 130 m (`populateCamp`) y desaparecen al alejarse a más de 175 m (`depopCamp`).
- **Alarma:**
  - `gobAI` marca `c.spot` cuando un goblin ve al jugador y `updateCamps` sube la alarma a unos 8 puntos por segundo;
  - golpear a un goblin suma 8;
  - en 40 se cierra la puerta, en 60 llegan refuerzos y en 100 sale el rey;
  - baja sola cuando dejan de verte.
- `visOf` reduce la visibilidad de noche, entre árboles o al moverse despacio.

### Hechizos y fusión

- Las esencias (`chispa`, `veneno`, `fhielo`, `nrayo`, `oscura`) caen de las criaturas.
- Los hechizos (`h_fuego`, `h_rayo`, `h_veneno`, `h_hielo`, `h_oscuro`) se fabrican en la mesa arcana: son recetas con `st: 'arcana'`.
- `fuse(k, 'arma'|'baculo')` guarda la fusión en `P.fus[arma] = {e, r, lv}`. Su efecto se aplica en `fusProc` al golpear, y `statusTick` se encarga de la quemadura, el veneno y la lentitud.

### Red cooperativa (PeerJS)

- **El anfitrión manda** (`auth()` es verdadero en el anfitrión y cuando se juega solo). Solo el anfitrión simula criaturas, campamentos y aparición de enemigos, y cada 0,1 s envía `entsMsg()` a todos.
- Los invitados solo muestran copias de las entidades (`applyEnts`, `updateProxies`) y envían sus acciones.
- Todos los tipos de mensaje están en el `switch` de `onMsg`: `hello`, `welcome`, `st`, `cast`, `mel`, `mh`, `ents`, `dmg`, `orb`, `arw`, `loot`, `build`…
- **Cualquier dato que llegue por red se valida** (comprueba que el arma existe, limita valores con `clamp`, etc.). Sigue haciéndolo en los mensajes nuevos.
- Si añades un estado nuevo a las criaturas que los invitados tengan que ver, añádelo tanto en `entsMsg` como en `applyEnts`.

### Guardado

Se guarda en `localStorage` con la clave `mundo-save-v2`, cada 5 segundos y al salir (`save()`, y la lectura está justo encima del bucle). Si añades un campo al jugador que deba guardarse, añádelo en `save()` y en la lectura, y comprueba su tipo al leerlo.

### Bucle

`frame()` llama a `sim(dt)` y después dibuja. `sim` actualiza al jugador, las criaturas (solo si `auth()`), los efectos, la red, el cielo y el clima.

## Cómo probar

1. Arranca un servidor local: `powershell -ExecutionPolicy Bypass -File .\serve.ps1` (o `python -m http.server 8080` dentro de `site/`).
2. Abre http://127.0.0.1:8080/mundo.html y comprueba que la consola del navegador (F12) no muestra errores.
3. Usa la **consola de admin** del juego (`º` o `F2`) para llegar rápido a lo que quieres probar:
   - `/god`, `/level 50`, `/giveall`, `/spell unlockall`;
   - `/spawn goblin 20`, `/spawn boss dragon`, `/moblevel 150`, `/setrarity mythical`;
   - `/teleport goblin_camp` (también `aldea`, `santuario`, `alfa`, `titan`, `wyvern` o unas coordenadas `x z`);
   - `/time day|night`, `/weather rain|storm|clear`, `/ai off|on`, `/clear mobs`, `/testarena`, `/fusion test`.
4. Desde la consola del navegador, `window.MUNDO` da acceso a casi todo, por ejemplo:
   ```js
   MUNDO.runCmd('/spawn goblin 10');
   MUNDO.P.pos;                       // posición del jugador
   MUNDO.ents.length;                 // entidades vivas
   window.__freeze = true;            // pausa el bucle
   MUNDO.sim(1/60);                   // avanza un frame a mano
   MUNDO.render();
   ```
5. Si tocas la red, prueba con dos pestañas: una con «Crear sala cooperativa» y otra con «Unirse a una sala» usando el código.

## Trabajo en equipo (varias personas y varias IA)

Somos varias personas, cada una con su propio Claude Code, editando **el mismo archivo**. Para no pisarnos:

1. **`git pull` antes de empezar** cualquier tarea y otra vez justo antes de hacer push.
2. **Una tarea por persona y por zona del archivo.** Por ejemplo, una persona hace los orcos (`MOB`, `mobMesh`, IA nueva) y otra la construcción (`PIECES`). Avisad en Discord.
3. **Cambios pequeños.** Mejor varios commits cortos que uno enorme, y siempre con un mensaje en español que explique qué y por qué: `Orcos: modelo y tabla MOB`.
4. **No reformatees** el código existente, no renombres variables globales sin necesidad y no muevas secciones de sitio.
5. **Añade al final:** tipos nuevos al final de `KINDS`, generación nueva al final del bloque con `rnd`, y comandos nuevos en `runCmd` y en `ADM_HELP`.
6. Si al hacer `git pull` hay un **conflicto**, resuélvelo conservando los cambios de los dos. No borres el trabajo del otro, y si dudas, pregunta.
7. Prueba en local antes de subir. Un error de JavaScript deja el juego en blanco para todos.

### Para las IA en concreto

- Lee esta guía y el índice de `mundo.html` antes de proponer cambios. Busca con grep los nombres de la tabla de arriba en lugar de leer el archivo entero.
- Edita con reemplazos precisos y pequeños. No reescribas el archivo completo.
- No añadas dependencias, frameworks ni pasos de build sin que lo pida el equipo.
- No metas claves, tokens ni datos personales en el repositorio: es **público**.
- Si cambias algo que afecta a esta guía (una sección nueva, un mensaje de red nuevo, una regla nueva), **actualiza este CLAUDE.md** en el mismo commit.

## Ideas pendientes (próximas fases)

- **Nuevas civilizaciones** con territorio propio: elfos, elfos oscuros, orcos y enanos. Pueden seguir el patrón de los goblins: entradas en `MOB` con un campo de rol, una rama en `mobMesh`, asentamientos generados con `rnd` al final y una IA propia.
- **Construcción avanzada** estilo ARK: ampliar `PIECES`.
- **Árbol de habilidades.**
- **Zonas neutrales de comercio.**
