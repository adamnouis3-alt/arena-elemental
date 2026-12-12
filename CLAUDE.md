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

### Razas y territorios (orcos, elfos, elfos oscuros, enanos)

- `CIV[raza]` define cada raza: nombres por rol (`n`), multiplicadores (`hp`, `dmg`, `spd`, `xp`), colores (`oc` para proyectiles, `mc` para marcadores) y `k`, que traduce rol → tipo (`CIV.orco.k.gue === 'orco_gue'`). Las claves son `gob`, `orco`, `elfo`, `delfo` (elfo oscuro) y `enano`.
- Los tipos `raza_rol` se generan copiando las estadísticas de los goblins y se añaden **al final de `KINDS`**. Usan la misma IA (`gobAI`): los elfos ven un 25 % más lejos y los elfos oscuros ven igual de noche. Los chamanes solo curan a los de su raza.
- `civBody` construye su modelo con los colores de `RLOOK` (`mkMob` lo usa cuando `MOB[k].civ` existe). El rol `mer` es el mercader.
- Cada territorio está en `CAMPS` con `c.civ`, `c.art`, `c.tc` y `c.fc`, así que alarma, puerta, refuerzos, túneles y trampas funcionan igual que en los goblins. Se generan con su propio generador `rr = mulberry(31337)`, para no mover el resto del mundo.
- Hay patrullas de cada raza cerca de su territorio (`spawnTick`).

### Mercados neutrales y comercio

- `MARKETS` contiene 2 mercados con un mercader de cada raza en `m.mer`. `inSafe(x, z)` devuelve verdadero dentro de un mercado. Ahí:
  - el jugador no recibe daño;
  - no aparecen criaturas;
  - las criaturas no persiguen y se las empuja hacia fuera;
  - no se puede construir.
- La moneda es el objeto `moneda`: la sueltan las criaturas y está en los cofres de las ruinas.
- Se compra al precio `price(k)` (tabla `VAL`) y se vende al 40 %. La pestaña «Comercio» del inventario aparece al pulsar `E` junto a un mercader.

### Magia elemental (solo en Godot)

- Normas en `godot/scripts/data/magic_data.gd`: 8 elementos (`ELEMS`: fuego, rayo, hielo, veneno, oscuridad, viento, tierra, luz; teclas 1-8) y, para cada uno, bola (clic, 10 de maná), ataque poderoso (clic derecho, carga 3 s, 33), ulti (R, carga 10 s, necesita 100 y gasta todo) y escudo (F, carga 2 s, 20). Comer va en Y.
- `spells.gd`: `cast(w, tipo)` (0 bola, 1 poderoso, 2 ulti, 3 escudo), la carga en `P.chan` (media velocidad; un golpe la corta y devuelve la mitad del maná) y el escudo en `P.shield`.
- Los golpes de área pasan por `_blast`, que aplica el estado del elemento y los apunta en `f._bl` para el daño entre jugadores (`pvp.gd`). No uses `w.rnd` en los hechizos: el anfitrión repite los que le llegan por red.
- `Ref.t("KEYS")` (los 6 elementos de la referencia) no se toca: lo usan los gólems al generar el mundo.

### Atributos y clases (solo en Godot)

- `godot/scripts/sim/attributes.gd`: 3 puntos por nivel en `P.at` (vida, res, mana, vel, peso, dano), aparte de `P.sk`. Peso es la carga máxima: `load_of`/`carry_mul` frenan al jugador si lleva demasiado.
- `P.cls` es la clase (mago, guerrero, espadachin, domador, asesino; `""` = sin elegir). Se elige una vez con `choose_class` y es definitiva. Bonus del 25 % (`class_mul`); el espadachín reparte la mitad a magia y a cuerpo a cuerpo.
- Se leen en `mhp`, `mmp`, `mst` (estamina máxima), `spd_mul` y `max_pets` de `player_state.gd`, en el daño de `combat.gd` y `spells.gd` y en la doma de `pets.gd`. Tecla L, pestaña «Atributos». Se guardan en `s.at` y `s.cls`.

### Física (solo en Godot)

- `collision.gd`: `stand_at(x, z, y)` = suelo más la cima de rocas y postes (`top_at`). Solo la usan el jugador y los objetos; `ground_at` no cambia (criaturas, hechizos y red siguen igual).
- `player_sim.gd`: escalón de 0,35 m (`STEP`), daño por caída (`fall_damage`, desde 15 m/s de impacto) y vadeo (`wade_mul`).
- `physics_props.gd`: botín que rebota, rueda y flota. El impulso sale de `l.id`: **no uses `w.rnd` aquí**.
- Solo visual (no tocan la simulación): `game/ragdoll.gd` (vuelo del cadáver desde `o.dk`), `game/spring_chain.gd` (borlas de las armas) y `hero_vrm.gd` `tune_springs` (pelo y faldones del VRM). Pruebas en `test_physics.gd`.

### Vuelo, grimorio, envainar y cinemáticas (solo en Godot)

- `flight.gd`: solo se vuela con `botas_lev` equipadas o con `h_vuelo` leído (`P` meta `fly_t`). `set_fly` y el triple salto lo comprueban.
- `grimoire.gd`: `P.spl` (hechizos sabidos por elemento) y `P.nuc` (núcleos por báculo). `spells.gd cast` llama a `why_not`. Tomos `tomo_<elem>_<bola|poderoso|ulti|escudo>`, núcleos `nuc_<elem>`. Botín con generador propio: **no uses `w.rnd`**. En pruebas, `Grimoire.unlock_all(P)`.
- `sheath.gd`: tecla Z (volando baja). `P.armed` = espada en la mano, `P.sheath` = báculo a la espalda.
- `game/combat_cine.gd`: cámara lenta y cámara de cine a partir de los eventos `kill_cam`, `hstop` y `cast`. Solo visual; sin cámara lenta en cooperativo.

### Personajes a elegir y sus animaciones (solo en Godot, estilo anime)

- `hero_vrm.gd` `CHARS`: cada personaje tiene su VRM, su ropa recoloreada (`tex`) y, si las tiene, sus animaciones (`clips`). Ajuste `personaje` (`settings.gd` `CHARACTERS`), desplegable «Personaje» bajo el nombre en el menú principal. Se cambia al momento: `main.gd` pone `hero.model.vrm_char` y `hero_model.gd` vuelve a montar el VRM.
  - `heroe` (héroe del abrigo, `assets/heroe/heroe.vrm`): la pose de los pivotes de siempre, sin clips.
  - `catana` (joven de la catana, `assets/heroe_nuevo/heroe_nuevo_v2.vrm`): animaciones de `assets/heroe_catana/clips.json` y vaina `assets/heroe_catana/vaina.glb` en la cadera.
- `game/hero_clips.gd` pone los clips encima de la pose de `hero_vrm.gd` (con fundido):
  - propias (Blender): reposo, andar y correr (al ritmo de la velocidad, sin patinar), agacharse quieto, guardia, desenvainar y envainar (Z), con la espada en la mano o sin ella;
  - de Quaternius UAL 2 (CC0): tajos A/B (según el lado), tajo C (por arriba), embestida (golpe potente y estocada) con espada, katana u hoja élfica; salto (solo al saltar), caída al aterrizar y deslizarse.
  - La espada sigue a la mano; envainada va dentro de la vaina.
- Es solo vista: no toca la simulación, la red ni las colisiones. En cooperativo los demás jugadores se ven siempre con el héroe del abrigo. Con `-- clips=off` no hay clips.
- Se regenera desde Blender:
  1. `artwork/personajes/scripts/retarget_ual2.py`;
  2. `exportar_clips_godot.py -- godot/assets/heroe_catana/clips.json catana` (también escribe `vaina.glb`).
- Para revisarlas a ojo: `tools/clip_shot.gd` (`pj=catana`).

### Plantas del mundo y gólem del portal (solo en Godot)

- El mundo es una torre de **plantas** (pisos) apiladas. Cada planta es un mapa entero, con su semilla, su terreno y su propia partida guardada.
- `scripts/world/plantas.gd` `LIST`: nombre, semilla y niveles extra de las criaturas de cada planta (`zone_lvl` los suma). `TOP` es la última planta.
- `Terrain.planta` (static) dice qué planta se juega. La fija `main.gd` antes de generar nada:
  - la de llegada tras usar el gólem;
  - si no, la guardada en `user://planta-actual.txt`;
  - o el argumento `-- planta=2`.
- **La planta 1 no cambia**: mismo terreno, misma generación, misma partida (`mundo-save-v2.json`), y las pruebas de paridad siguen igual.
- **Cada planta nueva tiene su archivo** `scripts/world/plantas/plantaN.gd`:
  - `height` y `temp`, a las que llama `terrain.gd`;
  - `place(w)`, el contenido propio, después de `worldgen.gd`. Usa su propio generador, **nunca `w.rnd`**.
  - Civilizaciones, hitos, guarida del dragón y mazmorras son solo de la planta 1.
- **Gólem del portal:** en el centro de cada planta, sobre el círculo de runas (`plantas.gd place`, visual en `game/portal_golem.gd`).
  - No se mueve.
  - Con **E** lleva a la planta siguiente; desde la última, a la 1.
  - `/planta N` en la consola hace lo mismo.
- **Viajar** (`main.gd _travel`):
  1. guarda la partida de la planta de salida;
  2. copia lo del jugador (`plantas.gd CARRY`: inventario, nivel, equipo, misiones…) a la partida de la planta de llegada;
  3. recarga la escena. Construcciones, cofres y cama se quedan en su planta.
- **Planta 2 · Isla de los Cuatro Clanes** (`planta2.gd`), sacada del mapa dibujado (norte = -Z):
  - isla con islotes (`COAST`, `ISLETS`, en píxeles del dibujo) y mar alrededor;
  - norte nevado y montañoso (Clan del Norte), oeste dorado y llano (Clan del Oeste), este rosado (Clan del Este) y sur de ceniza morada con vetas rojas (Tierra Maldita); `clans(x, z)` da el peso de cada uno;
  - ríos (`RIVERS`) que bajan del norte y se juntan cerca de la capital (el centro);
  - el color de cada clan lo pone `tint`, que llama `terrain_mesh.gd`, y el HUD nombra el territorio con `region_name`;
  - ya están las ciudades de los clanes del norte, el este y el oeste (ver más abajo); la capital, sus habitantes (mercaderes, guardias) y las criaturas propias aún no existen.
- **Cooperativo:** de momento solo en la planta 1. `coop.gd` no deja crear ni unirse a una sala en otra planta, y el gólem no funciona dentro de una sala.
- Pruebas en `tests/test_plantas.gd`. Para verlo: `tools/planta_shot.gd -- planta=2`.
- **Kit de edificios japoneses de los clanes** (Blender, aún no está en el juego): `artwork/edificios/scripts/japones.py`.
  - Lo construye todo por código: castillo con murallas, puerta y torreones, casa, santuario, torre de vigía, torii, puesto, pozo, carro, tablón, farol, tōrō, estandarte, valla, muralla y puente.
  - Paletas en `PAL`, sacadas de las banderas de los clanes: `norte` azul con copo de nieve, `oeste` negro con tomoe y `este` rojo con hoja sobre luna. Cambian madera, lacas, tejas y telas; el yeso y la piedra son iguales. El estandarte (`estandarte_poste`) copia el dibujo: travesaño tipo torii, disco con el emblema, tela rasgada (`tela_rasgada`, con su propio generador) y borlas.
  - Texturas de foto CC0 2K en `artwork/edificios/texturas` (ver su `LEEME.txt`). `mat_foto` las tiñe con el color de la paleta y `uv_metros` les da UV a escala real.
  - Para llevarlas a Godot hará falta hornear el tinte o rehacerlo en el material de Godot: el exportador glTF no se lleva los nodos de mezcla.
  - La casa, el santuario, la torre, los torreones y los dos primeros pisos del castillo tienen interior (puertas de 2,2 m y escaleras).
  - Uso: `blender -b --python artwork/edificios/scripts/japones.py -- todo todos artwork/edificios/capturas`. Escribe `artwork/edificios/kit_<clan>.blend` (un objeto por edificio) y las capturas.
- **Ciudades de los clanes** (en marcha): `artwork/edificios/scripts/ciudad.py` monta en Blender una ciudad por clan (`ciudad_<clan>.blend`, solo para verla). Para el juego:
  - `casas.py`: casas con interior y su colisión (machiya `tienda`, `casa`, `kura`; pasillo de tierra, tarima, escalera, muebles). Devuelve exterior, interior y `Col` (cajas, suelos, rampas, puntos).
  - `exportar_godot.py -- <clan|todos> [variante]` escribe `godot/assets/ciudades/<clan>_<variante>.gltf`, las texturas de 1K en `tex/` (fotos en gris; el color del clan va en `baseColorFactor`; sin Exif ni ICC, que Godot no lee) y `casas.json` (colisión en coordenadas de Godot, frente de la casa hacia +Z). Variantes en `VARIANTES`.
  - `exportar_godot.py -- <clan|todos> piezas` exporta también las piezas de la ciudad con su colisión hecha a mano (`_col_pieza`): muralla (tramo `LM` de 12 m), puerta, torre, castillo (macizo; a la base se sube por la escalera), puesto, pozo, farol, toro, estandarte, torii, tablón y carro. Van al mismo `casas.json`.
  - Godot: `scripts/world/plantas/ciudades.gd` (`place_house`, `point`; giros de 90°) mete la colisión en la rejilla de ciudad de `collision.gd` (`add_city_box`, `add_city_surf`; las construcciones siguen en `boxes`/`surfs`). `game/ciudad_visual.gd` pone los glTF y los puentes; el interior solo se dibuja de cerca y las casas, a menos de 240 m. Pruebas en `tests/test_ciudades.gd`; capturas con `tools/ciudad_shot.gd` (`casa=-1`: las tres ciudades desde el aire y a pie de calle).
  - **Las tres ciudades** están en `planta2.gd CITIES` (centro, semilado `A` = 68,5, altura del suelo, eje de las calles, semilla). `ciudades.gd layout` las traza con su propio generador: avenidas en cruz, castillo en el centro, plaza del mercado (puestos, pozo, tablón, torii), hileras de casas mirando a la calle, callejones, faroles, muralla con 4 puertas y 4 torreones. Donde pasa un río queda un canal con puentes (`bridges`).
  - `planta2.gd height` aplana el terreno en cada ciudad. `Terrain.reserved` hace que `worldgen.gd` (y `fx_replay.gd`) no pongan árboles, rocas, ruinas, campamentos ni guaridas dentro; en la planta 1 siempre es falso.
- **Tamaño del mapa por planta:** `Terrain.S`/`HALF` ya no son constantes: cambian al fijar `Terrain.planta`. La planta 1 sigue midiendo 640 m; la 2 mide 1280 (`planta2.gd S_MAP`, el dibujo estirado `SC` = 2). `worldgen.gd` reparte con `T.map_k()` (más árboles y rocas y más lejos en un mapa grande) y `terrain_mesh.gd seg_n()` da las divisiones del terreno. En la planta 1, `map_k()` es 1 y nada cambia.
- `Terrain.hash_ij` y `planta2.gd _hash` usan enteros de 64 bits en módulo 2^32: dan los mismos números que con `JS.imul`, pero varias veces más rápido.
- Idea de fondo: abajo del todo, un gólem titán sostiene la torre entera. El gólem del portal lo recuerda, porque sostiene sobre la cabeza la esfera de la planta a la que lleva.

### Árbol de habilidades

- `SK` tiene 3 ramas (Guerrero, Arcano y Explorador) de 5 habilidades, con 5 rangos cada una. Se gana 1 punto por nivel y para subir una habilidad hace falta tener 1 rango en la anterior de su rama. Reiniciar es gratis.
- Los rangos se guardan en `P.sk` y se leen con `sk('clave')` donde se aplica cada efecto: `MHP`, `MMP`, `armorK`, `spdMul`, `pMul`, `fusBonus`, `visOf`, `hurt`, el coste de `cast` y de `melee`, la regeneración en `updatePlayer` y la recolección en `interact`.
- Se abre con la tecla `K` (pestaña «Habilidades») y se guarda en `s.sk`.

### Construcción estilo ARK

- `PIECES` tiene una cuadrícula de 3 m. **No cambies el orden de las 6 primeras piezas**, porque lo usan las partidas guardadas. Los tipos se agrupan así:
  - `FLOORT`: suelos y tejado. Se apilan y, en ladera, llevan un cimiento hasta el terreno.
  - `WALLT`: paredes, puerta, ventana y valla, colocadas en el borde de la celda. Su colisión está en `q.boxes`.
  - `OBJT`: hoguera, forja, cofre, cama, antorcha, torreta y pilar.
- **Puerta:** `setDoor(q, abierta)` gira la hoja y quita o pone su caja de colisión. Mensaje de red: `{t:'door', id, o}`.
- **Cofre:** guarda objetos en `q.s`. La pestaña «Cofre» se gestiona con `storeMove` y `renderStore`. Mensaje de red: `{t:'store', id, s}`. Si quitas el cofre, recuperas lo que tenía dentro.
- **Cama:** marca el punto de reaparición. Si juegas solo y es de noche, duermes hasta el amanecer.
- **Torreta:** en `buildTick`, que se llama desde `updateFires`, dispara cada 1,1 s a la criatura más cercana a menos de 24 m. Solo el anfitrión hace el daño.
- `pieceData` guarda también `o` (puerta abierta) y `s` (contenido del cofre).

### Consola de admin (nuevos)

`/spawn orco|elfo|elfo_oscuro|enano 5`, `/spawn boss caudillo|reina|matriarca|rey_enano`, `/tp orcos|elfos|elfos_oscuros|enanos|mercado|mercado2`, `/skills max|reset` y `/coins 500`.

## Reparto actual del trabajo

- **Compañero A:** modelos del lobo y del jabalí (ramas `lobo`/`jabali` de `mobMesh`).
- **Compañero B:** personajes (`mkHero`, `animHero`).
- **Claude, en la sesión del dueño del repositorio:** razas y territorios, comercio, habilidades y construcción (las secciones de arriba).

## Ideas pendientes (próximas fases)

- Misiones propias de cada raza y reputación con cada una (ahora todas son hostiles).
- Más piezas de construcción: escaleras, rejas y techos inclinados.
- Que los mercaderes cambien sus existencias con el tiempo.
