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

### Criaturas más listas

- En Godot, la IA de araña y escorpión está en `godot/scripts/sim/creature_roles.gd`; la del Dragón Negro, en `flyers.gd` y `mobs.gd`.
- Las arañas heridas se retiran a cobertura; las de grupo flanquean y lanzan telaraña con aviso, enfriamiento y ralentización temporal.
- El escorpión busca la espalda y aguarda una apertura para picar; luego retrocede. El Dragón Negro prioriza daño reciente, pasa en vuelo y aterriza solo en suelo llano.
- La autoridad sigue siendo del anfitrión; los avisos y la telaraña se replican por los mensajes de efectos existentes.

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

### Ejércitos y tribus dispersas (Godot)

- El Salón de la Colina es la base humana: `race_wars.gd` envía sus huestes contra campamentos hostiles; `men_kinds.gd` añade soldados y arqueros al final de `KINDS`, con el caballero como capitán.
- Las campañas reúnen la columna durante 18 s, luego marchan en formación; los asedios limitan cada bando a 24 combatientes y solo materializan tropas cerca del jugador.
- Si una raza pierde su fortaleza, `rw.tribes` guarda una banda móvil: crece por caza y saqueo abstractos y, tras 600 s y fuerza suficiente, marcha a reconquistarla.
- El anfitrión simula las guerras; entidades visibles viajan por `ents` y el estado de las tribus se guarda junto a `rw`.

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

### Órdenes a las mascotas (solo en Godot)

- `godot/scripts/sim/pet_orders.gd`: órdenes `seg` (seguir, la de siempre), `esp` (esperar aquí), `atq` (atacar tu objetivo), `def` (defenderte), `pas` (pasivo) y `ven` (volver). En la mascota (anfitrión) van en `o.pord`; en el dueño, en `P.pets[i]` (`nm`, `ord`, `hx`, `hz`, `bag`), que se guarda. La IA está en la rama de mascotas de `mobs.gd` (`plan`, `wants`).
- Alforjas: `BAG_CAP` (kg, con el peso de `attributes.gd`) para caballo, jabalí acorazado, corcel, oso, jabalí y ciervo. El contenido vive en `P.pets[i].bag` y cae al suelo si la mascota muere.
- Tecla P: pestaña «Mascotas» del inventario con la mascota a la que apuntas elegida; 1-6 dan la orden a esa mascota o a todas. Mensaje de red: `{t:'pord', ids, ord, tid, x, z}` (cliente → anfitrión).

### Doma universal y patrullas montadas (solo en Godot)
- `animal_taming.gd` añade doma para la fauna no jefa: lobo, jabalí, ciervo, oso, araña, escorpión, caballos y monturas de facción; no cambia `KINDS`.
- La probabilidad combina dificultad, nivel relativo, clase Domador y la habilidad «Doma» (`P.sk.dom`); el anfitrión decide el resultado.
- Los animales grandes se pueden montar; `horse_riders.gd` genera patrullas humanas y élficas con caballo y patrullas oscuras con corcel sombrío.
- Las cargas muestran el arma en preparación, esperan antes de golpear y respetan enfriamiento; si muere el caballo, el jinete cae.
### Cuerno del jugador (solo en Godot)

- Tecla 9: `godot/scripts/sim/player_horn.gd`. Suena el cuerno de plata de los elfos (`horn_elfo`) si juegas con el elfo y el de los hombres de la colina (`horn_colina`) con el héroe. Llama a tus mascotas («ven») y a tus hombres («seg»), hace huir a los enemigos armados que pelean a menos de 25 m y tienen 2 niveles menos que tú (no a jefes ni reyes) y sube la alarma de los campamentos cercanos. Enfriamiento de 20 s.
- Lo aplica el anfitrión; un invitado manda `{t:'phorn', x, y, z, lvl, fac}` (validado en `apply`).

### Enano guerrero: modelo y voz (solo en Godot)

- `enano_gue` usa `godot/scripts/game/dwarf_rig.gd` (`assets/dwarf_rig/dwarf.glb`: 14 clips, barba con física en `dwarf_beard.gd`, hacha en la mano). El resto de enanos, incluido el jinete, siguen con el cuerpo procedural. El casco va en el GLB (`dwarf_helm`): lo lleva más o menos la mitad, según el id (`helm_for`).
- Su voz son los clips de `assets/audio/sfx/enano/` (`samples.gd`; `sfx.gd` `creature` los usa en lugar de la voz sintetizada).

### Voces de orco y frases habladas (solo en Godot)

- Orcos: `assets/audio/sfx/orco/` (gritos, golpes, dolor y muerte en `samples.gd`). Las viñetas de orcos, enanos, hombres, elfos y elfos oscuros (`race_wars.gd` `say`) se oyen: `scripts/data/voice_lines.gd` liga el texto exacto con su clip (voces de ElevenLabs) y `sfx.gd` `_watch_says` lo toca. Los enanos tienen tres voces (`VARIANTS`: carpetas `enano`, `enano2`, `enano3`; cada individuo conserva la suya). Si añades o cambias una frase de esas razas, genera su clip en todas sus voces (`tests/test_voices.gd` falla si falta).
- Los jinetes de lobo gritan al entrar en combate y charlan en la patrulla (`wolf_riders.gd` `_voice`).

### Cuernos de guerra (solo en Godot)

- Cada raza tiene el suyo (goblin, orco, elfo, elfo oscuro, enano y hombres de la colina): `scripts/game/war_horn.gd` genera la malla (tabla `LOOKS`). El jinete espectral no lleva.
- Se ve mientras `o.af & 8` (`npc_ai.gd` `blow_horn`, `recruits.gd`). `war_horn_pose.gd` lo mete en la boca (por rig en `MOUTH`), sube el brazo izquierdo con un IK de dos huesos (la hombrera y el refuerzo del codo lo siguen, las mangas colgantes caen) y cierra la mano: los dedos con huesos se doblan hasta tocar el cuerno; en los goblins, sin huesos de dedos, se dobla la malla de la mano (`_curl_hand`). Si el brazo no llega, la mano sube por el cuerno hacia la boca. En los cuerpos procedurales se mueven el brazo y la mano. Mientras toca se ocultan escudo y arco.
- Consola: `/cuerno [goblin|orco|elfo|elfo_oscuro|enano|colina]` los muestra tocando. Prueba: `tests/run_cuernos_only.gd`.

### Jinete espectral y aspecto de elfo (solo en Godot)

- `jinete_espectral` a pie y montado, y `caballero_espectral` (sigue en `KINDS` por el índice de red, pero ya no aparece), usan `godot/scripts/game/shadow_rig.gd` (`assets/shadow_rider/`: 18 clips, capa con muelles, aura negra, sin brillos). El Heraldo sigue con el cuerpo anterior. `LIFT` y `TINT` ajustan su color a la luz del juego.
- Voz: el jinete y el Heraldo usan las grabaciones `assets/audio/sfx/rec/nazgul_voz_*.ogg` (frases en inglés) al descubrirte y de vez en cuando (`sfx.gd` `creature`).
- El `wyvern_gris` se doma con 3 carnes sin herirlo y se monta con H (`MOUNT`/`TAME` en `wyvern_kinds.gd`): en el suelo corre; con Espacio despega, Z baja y sin tocar nada se queda en el aire (`scripts/sim/wyvern_ride.gd`, llamado desde `horses.gd` tick). Montado se dibuja a `mount_sc` 0,55 y `main.gd` le pasa la altura (`o.y`) a su rig.
- Hay tres colores de wyvern gris (original, `negro`, `blanco`; `assets/wyvern_gris/capas/`, generadas con `tools/wyvern_coats.py`), según su identificador (`StormRig.coat_of`, meta `coat_id` que pone `main.gd`). El jinete espectral se sienta en el nodo `Seat` del hueso `chest`. El grito del wyvern es `wyvern_screech_0` (ElevenLabs Sound Effects). `scripts/sim/wyvern_scream.gd` (anfitrión) lo lanza cada 11-22 s si vuela o está enfadado: a menos de 45 m el jugador va lento y pega un 40 % menos, y las criaturas huyen y pegan menos (no jefes, espectros, mascotas ni vecinos; el de una mascota no asusta a jugadores). Evento y `bfx`: `wyvern_scream`. Prueba: `tests/test_wyvern_scream.gd`.
- `wyvern_gris` (al final de `KINDS`, `wyvern_kinds.gd`) usa `storm_wyvern_rig.gd` (`assets/wyvern_gris/`, con silla de guerra); no aparece sola. F8 (`scripts/sim/showcase.gd`) pone delante las criaturas nuevas, quietas.
- Opciones → Controles → «Los enemigos no me ven» (`World.unseen`): `plist()` te marca como no objetivo; no vale para un invitado del cooperativo.
- El jugador puede verse como el elfo guerrero: `godot/scripts/game/elf_skin.gd` (`assets/elf_hero/`). F6 cambia de aspecto (héroe y tres armaduras), F7 el yelmo; se guarda en `user://aspecto.cfg`. Solo es visual y local: en primera persona y para los compañeros del cooperativo se ve el héroe. Vida y gestos: parpadea (dos párpados de piel que bajan), la cabeza mira a un lado y vuelve, respira y cabecea al golpear o recibir (la malla no tiene mandíbula ni formas, así que no abre la boca). Sacar y envainar la espada (M) reproduce el clip `draw` entero (más deprisa), quieto, y un golpe lo corta; los tajos compensan el avance de la cadera del clip para que el cuerpo no se aleje de su sitio. Su espada es la elfica de hoja curva y empuñadura de cisne (`assets/elf_hero/espada_cisne.glb`, `_make_swan`, en el hueso `Sword`; la `elf_sword` y su vaina originales quedan ocultas; la vaina curva `vaina_cisne.glb` y la espada envainada van en el hueso `Hips`, y la espada del puño en `Sword`). Agacharse (`_pose("sneak")`) deja solo la mitad del vaivén del clip de andar en piernas y brazos y pone encima una sentadilla baja con el tronco inclinado y la mirada al frente. La armadura es la del primer modelo generado (`armor_elven` hy2), de acero con una textura horneada (sombra en los huecos, filo gastado, brillo irregular; sin venas ni ribetes) y cantos con grosor (`a35_polish.py`). El yelmo lleva `elf_helmsteel`. Cada color solo tiñe el material (`TINTS`: `negro` oscurece `elf_armor`, `elf_helmsteel` y `elf_gorget`). El tronco va de una pieza (`ChestPlate`/`Hips`) y hombrera, brazal, quijote, greba y bota van cada una a un hueso; se genera con `v2/scripts/a34_pure.py` (fuera del repo, en `~/models/pipeline/night1/items/elf_warrior/`). la rodillera pesa en parte al muslo (`_fix_knees`) para quedarse sobre la rodilla al agacharse. En primera persona (`set_first_person`, `_fp_arms`) se ve el brazo de la espada del elfo, estirado y llevado delante del ojo con un IK de dos huesos; el cuerpo no sigue el clip del golpe y el tajo lo traza la mano (`_fp_slash`). Sin yelmo, pelo, párpados ni vaina.

- Elegir personaje: selector «Personaje» (Héroe / elfo y sus armaduras) en el inicio y en Opciones → Controles (`main_menu.gd` `sync_char`); usa `ElfSkin.set_choice`, así que F6 y el menú van a la par. Por red aún no se envía: los compañeros ven el héroe.

### Carreras de guerrero del héroe y del elfo (solo en Godot)

- Sustituyen a la carrera ninja y a la de espadachín (estilo Skyrim + SAO: tronco algo adelantado, brazos doblados que van contra las piernas, cabeza al frente). `tools/blender/hero_moves.py` hace tres estilos, cada uno con carrera (5,5 m/s) y esprint (12,5 m/s) con los apoyos en los mismos instantes (`RUN_PAIR_T`, `RUN_PAIR_V`, `warrior_arms`): `run_warrior` (sin arma en la mano), `run_katana` (katana y daga: hoja atrás y abajo) y `run_sword` (resto de hojas y armas de asta: hoja baja hacia delante). Se hornean con `tools/bake_hero_clips.gd`.
- `hero_clips.gd`: `run_clip` elige el estilo (`KATANA_STYLE`), `run_mix(hs)` mezcla carrera y esprint (`RUN_PAIRS`) en la misma fase y `run_rate(hs, clip, k)` avanza la fase por distancia con `RUN_D` (metros por ciclo medidos en el VRM con `tests/probe_stride.gd`; si cambias los clips, vuelve a medir RUN_D y `STEP_PHASE`). Por debajo de `RUN_FROM` se usa `jog`. No es un AnimationTree: el mezclador propio hace lo mismo que un BlendSpace 1D sincronizado, con las capas de combate encima.
- El elfo del jugador (`elf_skin.gd`) usa las mismas carreras por `shared_anim` desde `SH_RUN_FROM` (4,5 m/s): `sh/run_warrior`, o `sh/run_sword` con la espada en la mano (`_carry` con `RUN_BLADE`); `_run_mix` mezcla el esprint (peso suavizado, `RUN_MIX_RATE`) y `SH_RUN_K` (1,1) escala los metros por ciclo a su cuerpo. Los elfos PNJ siguen con `elf_run.gd`.
- Vídeo y resbalón en el juego: `tools/shot_carrera.gd` (`-- elfo` para el elfo); solo fiable con `--fixed-fps 60` y en terreno llano.

### Animación compartida de los humanoides jugables (solo en Godot)

- `scripts/game/shared_anim.gd`: un solo juego de clips (los del héroe, `assets/anim/hero_clips.res`, esqueleto humanoide del VRM) llevado por retargeting a otro esqueleto humanoide en tiempo de carga (`ensure(ap, skel, clip)` → `"sh/<clip>"`). Giro global respecto al reposo, reposos alineados hueso a hueso (`ELF`, `AIM`), cadera escalada por altura; capa y pelo, sin pareja en el héroe, cuelgan (`HANG`, `HANG_MAX`). Revisión del rig del elfo: sus clips giran `ElbowHelp`/`KneeHelp` la mitad que antebrazo y espinilla (sostienen el volumen de codo y rodilla) y `ForearmTwist` lleva parte del giro de la muñeca; el retargeting lo reproduce (`HELP`). Cada clip se convierte una vez (~60 ms) y queda en caché para todos los cuerpos del mismo esqueleto: no se copia nada en los GLB.
- El elfo del jugador (`elf_skin.gd`, `_sh`) salta (`jump_start`/`jump_loop`/`leap_air`), aterriza quieto (`jump_land`, reloj `_landing` como el del héroe), rueda (`roll`) y vuela (`HeroClips.fly_clip`: despegue, flotar, crucero, rápido, frenada, aterrizaje y acrobacias, con alabeo y cabeceo) con esos clips; antes usaba `run`/`jog`. `SHARED_WARM` se convierte al construir; la vista de Personajes pone `shared = false`. Un rig humanoide nuevo = su tabla de huesos como `ELF`.
- Prueba: `tests/test_shared_anim.gd`. Vídeo: `tools/shot_elfo_aire.gd`.
- Transiciones de marcha sin piernas cruzadas: al cambiar de ciclo se conserva el pie adelantado, no la fracción del ciclo (`HeroClips.STEP_PHASE`/`step_phase` y `ElfSkin.STEP_PHASE` en `_play`; la fase se mide con `tests/probe_stride.gd` FASE). Andar y trotar del héroe avanzan a la zancada medida (`WALK_V` 1,15 y `JOG_V` 5,27 m/s; antes 1,5 y 4,2 y el pie resbalaba).

### Pantalla «Personajes» y datos del creador (solo en Godot)

- Botón «Personajes» del menú (`main_menu.gd` `open_chars`) → `scripts/game/character_select.gd` (tarjetas, ficha, Seleccionar/Volver; teclas por `menu_key` desde `ui_root.gd handle_input`) con la vista 3D `character_preview.gd` (SubViewport propio, solo mientras está abierta; sus mallas llevan `no_toon`).
- Datos en `scripts/data/character_data.gd`: `roster()` sale de `ElfSkin.SKINS`/`NAMES` (+ `PRESETS`: raza, título, texto, color, rig) y `select` llama a `ElfSkin.set_choice`: no hay otra elección que guardar. Para el creador futuro: `RACES`, `OPTIONS`, `blank`, `validate` y ranuras `load_slots`/`save_slot` (user://personajes.cfg). Un personaje nuevo del plantel = una clave más en `ElfSkin.SKINS` (o su equivalente) y su entrada en `PRESETS`.
- Retratos: `assets/ui/menu/avatar_<aspecto>.png` (el héroe es `avatar_.png`), generados con `tools/shot_personajes.gd -- retratos`. Prueba: `tests/test_characters.gd`.

### Andar noble del elfo (solo en Godot)

- `godot/scripts/game/elf_walk.gd` rehace el clip `walk` del guerrero elfo (NPC y jugador) al cargarlo: brazos y zancada más cortos, tronco erguido. Avanza sin patinar a `SPEED` 0,75 m/s (`walk` en `ElfRig.MODELS` y `WALK` en `elf_skin.gd`).
- Los elfos de la luz pasean a `ELF_STROLL` (0,9 m/s) en `npc_life.gd` `_go`; huir, patrullar en alerta y combatir no cambian.

### Postura de guardián del elfo (solo en Godot)

- `godot/scripts/game/elf_stance.gd` crea al cargar un clip con las dos manos planas sobre el pomo de la espada clavada delante (quien coloca la espada cada fotograma llama a `Stance.plant`) (`stance_guard` con la espada de los PNJ, `stance_guard_swan` con la de cisne): brazos y piernas por IK, sin tocar el GLB.
- En reposo, la mitad de los guerreros elfos (`ElfRig.traits(id).post`) la adoptan tras 1,2–3,5 s en calma; el resto sigue como siempre. Los mercaderes no. El elfo del jugador la adopta tras `REST_AFTER` (4 s) quieto con la espada desenvainada.

### Trote y carrera del elfo (solo en Godot)

- Cuerpo de captura de movimiento: `tools/bake_elf_gait.gd` pasa `Walk`, `Walk_Formal`, `Jog_Fwd` y `Sprint` de la Universal Animation Library de Quaternius (CC0, `assets/anim/ual/`) al esqueleto del elfo y los guarda en `assets/anim/elf_gait.res` (metas `speed`, `touch`). `elf_run.gd` toma de ahí cadera, piernas, cabeza y brazo libre de trote, carreras y andar del jugador (`mc`, `mlean` en `STYLE`; `mocap_walk` para `stride`); brazo de la espada, capa, faldón, vaina y coraza de una pieza siguen igual. `ElfRun.mocap_on = false` vuelve a la zancada procedural. Comparación: `tools/gait_compare.gd` (antes a la izquierda, captura a la derecha).
- `godot/scripts/game/elf_run.gd` sustituye al cargar los clips `jog` (trote «cazador») y `run` (carrera «carga») del guerrero elfo, NPC y jugador: pies separados, torso echado y la hoja atrás (empuñadura invertida). Avanzan sin patinar a `JOG` 5,4, `RUN` 8 y `SPRINT` 12,5 m/s (los del jugador: así su zancada no va acelerada; `sprint` es un clip aparte que usa a partir de 10,5).
- Los PNJ andan hasta 1,8 (`walk_to`), trotan hasta 6 (`run_from`) y a partir de ahí cargan. El elfo del jugador usa `elf_joints.gd`: sobre el andar original del GLB (`walk_glb`, lo guarda `elf_walk.noble`) y sobre la carga hornea `stride`, `sprint_all` (espada en mano, la derecha quieta) y `sprint_free_all` (sin ella, los dos brazos bracean) con más cadera, hombros, brazos y cabeza, sin cambiar por dónde pisa. Al girar, la cabeza y los hombros van por delante de la cadera (`lead_h`, `lead_c` en `hero_visual.gd`) y `elf_feet.gd` clava el pie apoyado y da pasos al girar (por eso `TURN_RATE` es lento a pie). `tools/anim_viewer.gd` enseña las variantes. La hechicera no cambia.
- Mecánica del cuerpo en el clip: se inclina desde la cadera y el tronco va de una pieza (doblando o torciendo la espalda, la coraza se plegaba y se descoordinaba con el faldar); las clavículas acompañan, el antebrazo llega con retraso y los dedos del pie se quedan en el suelo al despegar. Poca cadera a propósito (sin contoneo).
- Capa (`_cape`): en trote y carreras vuela hacia atrás con onda (`cape` en `STYLE`) y rodea espalda, piernas y vaina; se hornea, sin muelles. Andar, quieto y golpes conservan la del GLB.
- Faldón delantero (`_tabard`, y `drape` para andar, giros y golpes): se apoya en el muslo que se adelanta y la punta cae entre las piernas (`TAB_HANG`, `TAB_MAX`).
- De la gola a medio muslo es una sola coraza: en trote y carreras cadera, espalda y pecho giran juntos (`_torso`) y las placas del faldar (`Tas.*`) quedan fijas al tronco, también al andar y girar (`_fix_faulds`); no van con los muslos. Los quijotes del modelo sí van con el muslo.
- El brazo de la espada va quieto respecto a la cadera (IK), codo atrás y mano junto a la cadera (`armR`, `BLADE`, `WRIST`: la muñeca dobla algo, nunca gira); solo el brazo libre bracea.
- Manos: la mano nunca gira sola, gira el antebrazo entero (`_arm`). Al trotar y correr la espada se lleva con la empuñadura invertida (elegido por el usuario): `Stance.flip` la voltea en el puño según `turnw`, y la hoja queda atrás. La izquierda es el puño de la guardia reflejado por direcciones (`Stance._mirror_fingers`).
- `ElfRun.lean` inclina el cuerpo entero al girar y al arrancar o frenar (solo por encima de 1,5 m/s; no en primera persona, montado, nadando ni atacando).
- Hombreras: en trote, carrera y guardia van con el brazo (`ElfStance._pauldron`: giran con él, `PAULDRON`; se corren un poco hacia donde apunta, `PAULDRON_SLIDE`; casi no siguen lo que se abre o cruza, `PAULDRON_SIDE`, o se ponen de ala). Guardan giro y posición. Los clips del GLB (andar, atacar…) conservan su animación propia.
- La espada va envainada dentro del clip; quien la lleve en la mano la coloca cada fotograma sin girar la muñeca (`turnw` en `elf_rig.gd`, `_turnw` en `elf_skin.gd`). Los mercaderes corren con ella envainada.

### Jinetes de lobo (solo en Godot)

- `lobo_corrupto` (`wolf_kinds.gd`, en `KINDS`) es la montura de los orcos (`orco`); los goblins no montan. IA, parejas y patrullas junto a las fortalezas orcas: `godot/scripts/sim/wolf_riders.gd` (campos `wrider` en el lobo y `wrides` en el jinete).
- En combate alterna una pasada (deja al enemigo a su derecha y el jinete da el tajo) y un salto con mordisco. Ataca a jugadores, mascotas y razas enemigas; a estas el tajo les corta la cabeza al rematar (`cleave`, respeta Opciones → Desmembramiento). Los jugadores nunca pierden miembros.
- Modelo: `corrupted_wolf_rig.gd` (`assets/lobo_corrupto/`, reutiliza la marcha y la muerte de `wolf_rig.gd`); asiento: `wolf_rider_visual.gd`; pose de montar y tajo: `rider_legs.gd` (montado, el rig del orco no ve `atk` ni `af`).
- La cabeza cortada (de cualquier decapitación) se dibuja con `godot/scripts/game/gib_head.gd`.
- Consola: `/spawn jinete_orco 3`.

### Orcos: un solo cuerpo, color, cabeza y arco (solo en Godot)

- **Todos** los orcos (guerrero, explorador, arquero, chamán, escudero, caudillo, mercader y el del puesto del mercado) usan `scripts/game/orc_rig.gd`; los glTF viejos quedan solo de reserva si falta el GLB.
- Según el id: 9 tonos de piel (`TONES`), y en `orc_head.gd` la mitad sin yelmo, casi todos calvos; el resto con pocos pelos largos, pelo corto, pelusa o cresta.
- `orc_bow.gd`: arco empuñado en la izquierda; al apuntar (`o.aim`) lo sube, tensa la cuerda y pone la flecha (IK sobre el clip).

### Un solo cuerpo por raza y criaturas retiradas (solo en Godot)

- **Todos** los enanos (también mercader y jinete) usan `dwarf_rig.gd`; barba, casco y color de ropa según id y oficio (`style`).
- **Todos** los hombres de la colina usan `knight_rig.gd`: capitán de rojo; guardias, soldados y arqueros de verde; vecinos sin armadura. No hay mujer con cuerpo nuevo: `town_folk.gd` ya no genera `aldeana_colina` (sigue en `KINDS` por el índice de red).
- Los arqueros orcos, enanos y hombres comparten `orc_bow.gd`.
- `espectro` y `heraldo_sombra` usan el cuerpo de `shadow_rig.gd`. El `escorpion` ya no aparece (ni suelto ni en mazmorras); sigue en `KINDS`.

### La hueste humana (solo en Godot)

- `godot/scripts/sim/human_army.gd`: batallas de un ejército de hombres de la colina (el caballero como capitán y 7 `soldado_colina`, al final de `KINDS`, con el aspecto del guardia) contra orcos, goblins, elfos oscuros, enanos y elfos, por turnos. La primera empieza a los 20 s, a unos 80 m del jugador, y luego una cada 100 s tras la anterior; se anuncia con rumbo y distancia. Si te alejas se disuelve y no se guarda.
- Los soldados llevan `o.army` y `race_wars.gd` `fac_of` los pone en la facción `hueste`, hostil a las cinco razas y a nadie más. No atacan al jugador salvo que les pegue. Los dos bandos llevan `o.warb`: sin enemigo a mano obedecen a la marcha, no a la vida suelta de `npc_ai.gd`.
- Tras cada batalla un soldado superviviente murmura «Volverán.» (`SOMBRIAS`; texto en español, voz en inglés en `assets/audio/sfx/susurro/`).
- Caballería en los flancos (`MOUNTED`, `_cavalry`): hombres y elfos a caballo, elfos oscuros en corcel sombrío, orcos en lobo, enanos en jabalí; los goblins van a pie. Jinete y montura llevan `bm` (compañía) y la montura `goto`; `horse_riders.gd` `_battle`, `wolf_riders.gd` y `boar_riders.gd` cargan contra el enemigo.
- Solo anfitrión y solo con `world.armies` (lo activa `main.gd`; las pruebas no reciben batallas). Consola: `/batalla [orco|goblin|elfo|elfo_oscuro|enano]` y `/spawn soldado 5`. Prueba: `tests/test_human_army.gd`.
- El caballero y los guardias del Salón de la Colina son de la facción `colina` (enemiga de goblins, orcos y elfos oscuros), pero hacen guardia en la ciudad: en la práctica solo luchan si les atacan o si una patrulla enemiga llega hasta ellos.

### Zorro de nueve colas (solo en Godot)

- `zorro_nueve_colas` (`fox_kinds.gd`, añadido a `KINDS`) es el guardián del centro del mapa: `scripts/sim/fox_guardian.gd` lo coloca (anfitrión o en solitario), está en calma hasta que lo hieren, muerde, da zarpazos y lanza fuego espiritual, vuelve a su sitio y reaparece a los 10 minutos.
- Modelo: `scripts/game/fox_rig.gd` (`assets/zorro/zorro.glb`). Consola: `/spawn boss zorro`.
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

- `hero_vrm.gd` `CHARS`: cada personaje tiene su VRM, su ropa recoloreada (`tex`) y, si las tiene, sus animaciones (`clips`). Ajuste `modelo` (`settings.gd` `CHARACTERS`), desplegable «Modelo del héroe» en Opciones → Gráficos (el elfo se elige aparte, en «Personaje»). Se cambia al momento: `main.gd` pone `hero.model.vrm_char` y `hero_model.gd` vuelve a montar el VRM.
  - `heroe` (héroe del abrigo, `assets/heroe/heroe.vrm`): la pose de los pivotes de siempre, sin clips.
  - `catana` (joven de la catana, `assets/heroe_nuevo/heroe_nuevo_v2.vrm`): animaciones de `assets/heroe_catana/clips.json` y vaina `assets/heroe_catana/vaina.glb` en la cadera.
- `game/catana_clips.gd` pone los clips encima de la pose de `hero_vrm.gd` (con fundido):
  - propias (Blender): reposo, andar y correr (al ritmo de la velocidad, sin patinar), agacharse quieto, guardia, desenvainar y envainar (Z), con la espada en la mano o sin ella;
  - de Quaternius UAL 2 (CC0): tajos A/B (según el lado), tajo C (por arriba), embestida (golpe potente y estocada) con espada, katana u hoja élfica; salto (solo al saltar), caída al aterrizar y deslizarse.
  - La espada sigue a la mano; envainada va dentro de la vaina.
- Con el joven de la catana, `hero_visual.gd` no pasa los clips de `hero_clips.gd` (los del héroe del abrigo y el elfo): manda `catana_clips.gd`. Es solo vista: no toca la simulación, la red ni las colisiones. En cooperativo los demás jugadores se ven siempre con el héroe del abrigo. Con `-- clips=off` no hay clips.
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
- **Teletransporte** (`game/teleport_portal.gd`, antes un gólem; solo vista): arco con disco de luz y haz en el centro de cada planta, azul si sube y ámbar si baja. En la planta 2 no se dibuja la ciudad europea de inicio.
- **Gólem del portal (posición y [E]):** en el centro de cada planta (`plantas.gd golem_at`; en la planta 1, a 24 m al norte del monumento de la plaza de inicio), visual en `game/portal_golem.gd`.
  - No se mueve.
  - Con **E** lleva a la planta siguiente; desde la última, a la 1.
  - `/planta N` en la consola hace lo mismo.
- **Viajar** (`main.gd _travel`):
  1. guarda la partida de la planta de salida;
  2. copia lo del jugador (`plantas.gd CARRY`: inventario, nivel, equipo, misiones…) a la partida de la planta de llegada;
  3. recarga la escena. Construcciones, cofres y cama se quedan en su planta.
- **Planta 2 · Ciudades de los clanes** (`planta2.gd`): mapa básico de 640 m como la planta 1 (mismos colores de suelo, hierba y árboles), sin mar, ríos, montes ni territorios de colores.
  - Se quitó el mapa grande de 1280 m (isla, costa, ríos, clanes de colores, Tierra Maldita); solo quedan los edificios japoneses.
  - Tres ciudades amuralladas en `CITIES`: norte (0, -170), este (180, 70) y oeste (-180, 70), sobre suelo llano; el resto es pradera de colinas suaves con el borde subido como en la planta 1.
  - `tint` solo pinta las calles y plazas de las ciudades y `region_name` da «Ciudad del Clan del …» dentro de las murallas.
  - Árboles al estilo japonés (`world_props.gd _trees`, solo planta 2): cerezos en flor rosas y arces rojos en lugar de robles y olivos; los pinos se quedan.
  - Aún sin capital, habitantes (mercaderes, guardias) ni criaturas propias.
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

### Elfos con modelo propio y jefes alados libres (solo en Godot)

- `godot/scripts/game/elf_rig.gd`: **todos** los elfos de la luz llevan el elfo guerrero (`assets/elf_hero/elfo.glb`, el mismo de F6) y todos los elfos oscuros la hechicera (`assets/elf_sorc/sorceress.glb`, con báculo y pelo con física), en cualquier rol. Los modelos viejos (`assets/elf_ai`, `assets/elf`, `elf_vrm.gd`, `elf_look.gd`) se borraron. No hay arco en `assets/`: los arqueros llevan espada o báculo y apuntan en guardia. Los mercaderes (`role` `mer`) solo hacen idle, con la espada envainada. El jugador por defecto sigue siendo el héroe.
- Cada elfo y cada enano pelea distinto: `ElfRig.traits(id)` da ritmo del tajo, retardo al reaccionar, orden de tajos, cómo encaja un golpe y su paso. Es puro (mismo id, mismos rasgos). Los elfos también varían de pelo: `hcol` elige el color (`HAIR_WARRIOR`: plata, rubio, negro, castaño, cobre; `HAIR_SORC`: blanco, azul oscuro, violeta, ceniza) y `hlen` el largo (uniform `cut` de los shaders de pelo, recorta por `UV.y`); cerca del 40 % lleva yelmo y no se les ve el pelo.
- `godot/scripts/sim/flyer_roam.gd`: el wyvern y el Dragón Negro se mantienen en el territorio de su guarida y patrullan dentro de su radio con rumbo de giro limitado y altura que sube antes de las crestas, cazan a PNJ armados además de jugadores y mascotas (`is_prey`, `pick`; el blanco PNJ es `{id,pos,alive,npc}` y se hiere con `Roam.hit`), y vuelven a posarse y descansar en su guarida. La dinámica de vuelo está en `flyer_roam.gd` (`fly_vel`, `fly_y`): el rumbo gira a un máximo de rad/s que baja con la velocidad, la velocidad sube y baja con aceleraciones finitas (`ACC`, `DEC`; más en picados) y la altura cambia a velocidad vertical limitada. La altura se integra en el mundo (`o.wy`, suelo suavizado y vista adelantada), no sobre el suelo de debajo, y su objetivo cambia como mucho `FH_RATE` m/s. En el aire el cuerpo mira hacia donde vuela (avisos, picados y pasadas incluidos). `scripts/game/flight_pose.gd` es común a los dos rigs (salvajes y montado): aleteo pesado (0,8×–1,2×) que bate para subir o acelerar y planea entre tandas, cambiando de clip solo en la fase en que las alas coinciden y con fundido; subida medida en el mundo; cabeceo y alabeo con muelles y giro alrededor de la cadera (el jinete no se despega de la silla). La compensación de la altura horneada se funde con el mismo peso que el clip y en despegue y aterrizaje se lee de la cadera del clip (`baked_lift`); las acciones aéreas llevan la cadera a la altura del vuelo. Prueba: `tests/test_flight_feel.gd` (`tests/run_vuelo_only.gd` corre solo las del vuelo). `flight_layer.gd` (SkeletonModifier3D en ambos rigs) añade movimiento secundario encima de los clips: ola y muelle de la cola contra el giro, cuello y cabeza que compensan cabeceo y alabeo, y flexión de las alas con la subida. Mientras dura una acción aérea (aliento, mordisco, golpe de cola) alas, patas y cola siguen el ciclo `fly` (el clip de acción las congelaba). Además hace inercialización: un salto de pose de un hueso entre dos fotogramas (más de `POP` rad o `POP_POS` de posición) se convierte en una transición que decae en ~0,15 s. El radio de giro mínimo es `R_MIN` (30 m wyvern, 70 m dragón) y los giros tienen aceleración angular (`TURN_ACC`). Picados, pasadas, aliento y orbes (`fl`) hieren a PNJ. `w.set_meta("flyers_off", true)` apaga la caza en las pruebas.
- Guaridas: `dragon_lair.gd` `place_wyvern` lleva el wyvern a la repisa llana más alta de la montaña (tras `generate`, sin tiradas; worldgen sigue igual por la prueba de paridad) y el dragón duerme detrás de la Torre Oscura (lado opuesto a la plaza).
- `godot/scripts/sim/flyer_roam.gd`: el wyvern y el Dragón Negro no tienen correa. Patrullan todo el mapa con rumbo de giro limitado y altura que sube antes de las crestas, cazan a PNJ armados además de jugadores y mascotas (`is_prey`, `pick`; el blanco PNJ es `{id,pos,alive,npc}` y se hiere con `Roam.hit`), y vuelven a posarse y descansar en su guarida. La dinámica de vuelo está en `flyer_roam.gd` (`fly_vel`, `fly_y`): el rumbo gira a un máximo de rad/s que baja con la velocidad, la velocidad sube y baja con aceleraciones finitas (`ACC`, `DEC`; más en picados) y la altura cambia a velocidad vertical limitada. La altura se integra en el mundo (`o.wy`, suelo suavizado y vista adelantada), no sobre el suelo de debajo, y su objetivo cambia como mucho `FH_RATE` m/s. En el aire el cuerpo mira hacia donde vuela (avisos, picados y pasadas incluidos). `scripts/game/flight_pose.gd` es común a los dos rigs (salvajes y montado): aleteo pesado (0,8×–1,2×) que bate para subir o acelerar y planea entre tandas, cambiando de clip solo en la fase en que las alas coinciden y con fundido; subida medida en el mundo; cabeceo y alabeo con muelles y giro alrededor de la cadera (el jinete no se despega de la silla). La compensación de la altura horneada se funde con el mismo peso que el clip y en despegue y aterrizaje se lee de la cadera del clip (`baked_lift`); las acciones aéreas llevan la cadera a la altura del vuelo. Prueba: `tests/test_flight_feel.gd` (`tests/run_vuelo_only.gd` corre solo las del vuelo). `flight_layer.gd` (SkeletonModifier3D en ambos rigs) añade movimiento secundario encima de los clips: ola y muelle de la cola contra el giro, cuello y cabeza que compensan cabeceo y alabeo, y flexión de las alas con la subida. Mientras dura una acción aérea (aliento, mordisco, golpe de cola) alas, patas y cola siguen el ciclo `fly` (el clip de acción las congelaba). Además hace inercialización: un salto de pose de un hueso entre dos fotogramas (más de `POP` rad o `POP_POS` de posición) se convierte en una transición que decae en ~0,15 s. El radio de giro mínimo es `R_MIN` (30 m wyvern, 70 m dragón) y los giros tienen aceleración angular (`TURN_ACC`). Picados, pasadas, aliento y orbes (`fl`) hieren a PNJ. `w.set_meta("flyers_off", true)` apaga la caza en las pruebas.
- Guaridas: `dragon_lair.gd` `place_wyvern` lleva el wyvern a la repisa llana más alta de la montaña (tras `generate`, sin tiradas; worldgen sigue igual por la prueba de paridad) y el dragón duerme en `Landmarks.DRAGON_SITE` (la Torre Oscura se eliminó).

### Montaña del Salón de la Colina y noche (solo en Godot)

- `godot/scripts/world/landmarks.gd`: la ciudad enana (`salon`) es el único gran edificio. `make_skirt` le añade una ladera transitable (cae `SKIRT_SLOPE` m por metro hasta el terreno, sin enterrar ruinas, cofres ni guaridas); `floor_h` da el suelo de ciudad y ladera, y `landmark_visual.gd` `_skirt` la dibuja. No toca `Terrain.height` ni las tiradas de worldgen.
- `terrain_mesh.gd` `_refine` subdivide solo donde la malla dibujada se aparta del suelo físico (crestas); los primeros `n*n` vértices son los de siempre.
- La luz de noche es solo visual: `NIGHT_FILL` y `NIGHT_EXPOSURE` (`main.gd`), `MOON_BOOST` (`fx_sky.gd`).

### Primera persona y zancada del jugador (solo en Godot)

- En primera persona, `hero_model.gd` mantiene la cabeza del héroe como geometría de solo sombra; `elf_skin.gd` también oculta la cara (`elf_body_armored`), la cabeza con yelmo (`elf_body_helm`), el pelo y el yelmo.
- El héroe usa fase de zancada según la distancia y mezcla la inclinación entre andar y correr; el elfo funde los clips de marcha y ajusta su ritmo a la velocidad en el suelo.
- El aspecto de elfo suma inclinación suave al acelerar y girar, manteniendo el vaivén de brazos de los clips. Pruebas: `test_player_gait.gd`, `test_elf_skin.gd`; captura: `review/player-gait.png`.
### Diplomacia, corrupción y jinetes de la Torre (solo en Godot)

- `diplomacy.gd` mantiene relaciones por pareja, emisarios con estandarte y viñetas, treguas, paz y alianzas con duración; `/diplomacia` las consulta. `race_wars.gd` aplica pactos al combate y ofrece `dip_slaves`, `dip_freed`, `dip_help`, `dip_gift` y `dip_break` como ganchos para ejércitos, asedios y cautivos.
- `corruption.gd` permite que enviados de la Torre tienten a humanos y elfos; la desesperación aumenta la probabilidad. Los grupos que aceptan cambian de lealtad, reciben tinte oscuro, ojos rojos y marca violeta; derrotar capitanes los debilita y `/purgar <elfo|colina>` los libera.
- `shadow_wyverns.gd` enlaza jinetes espectrales con el wyvern gris existente: patrullan a gran altura, anuncian y ejecutan incursiones con enfriamiento; al morir o quedar muy herido el wyvern, el jinete cae. No cambia el rig ni la dinámica de vuelo.
- Pruebas: `test_diplomacy.gd` y `test_shadow_wyverns.gd` (runner corto `tests/run_diplomacy_only.gd`); cooperación lleva relaciones y pactos en el snapshot de guerras.

### Lobo y caballo (solo en Godot)

- El pelo son mechones de geometría que ondean en el shader: el lobo en la malla `wolf_fur` de `assets/lobo/lobo.glb` (`wolf_rig.gd` `_ripple`, con el vaivén de `fox_rig.gd` `SWAY`) y el caballo en `scripts/game/horse_hair.gd` (crin, tupé, cola, cernejas, ollares y boca; se montan en `horse_mesh.gd` `coat_mesh`, que también marca los músculos). El corcel sombrío (`sombra`) no los lleva.
- Las capas del caballo se repintan con `tools/blender/horse_paint.py` (pasos en su cabecera).
- **Caballo nuevo** (cuerpo de IA, `assets/caballo/caballo_body.res`): su fuente y los scripts de ajuste están fuera del repo en `~/models/pipeline/horse2/` (`NOTES.md`, `fit_new.py`). Tras cambiar el ajuste: `fit_new.py` → `tools/bake_horse_mesh.gd` → `tools/blender/horse_maps.py` → `tools/dump_horse_paint.gd` → `horse_paint.py` → `--import`. Los puntos de referencia (`NECK_BASE`, `POLL`, `DOCK`…) de `horse_mesh.gd` están ajustados a este cuerpo; la cola es solo pelo (`horse_hair.gd` la ata a `TAIL1..3` con `TAIL_JOINTS`).
- Marcha del caballo: `oath_horse.gd` `GAITS` (duración del apoyo, `span` = recorrido del casco en el apoyo, `mid`, `hz` máximo, elevación, flexión de rodilla/corvejón) y `step_target`. El casco recorre solo lo que avanza el cuerpo mientras está apoyado (`sp * duty / freq`), con tope por el alcance de la pata; antes recorría la zancada entera y la pata se descoyuntaba.

### Montar a caballo (solo en Godot)

- El jinete se mueve con el lomo: `oath_horse.gd` Gait guarda `seat_xf`, `nod_now` y `rear`; `scripts/game/ride_motion.gd` lo traduce a un desplazamiento del asiento (con trote levantado y medio de pie al galope) que `main.gd` suma al héroe y deja en el meta `ride_m`. El elfo usa `rider_legs.gd` (`motion`, `reins`, `_seat_body`): piernas por el costado, tronco inclinado según el aire, cabeza estable y manos en las riendas. El héroe por defecto solo recibe el vaivén.
- Caballo más lento: `MOUNT.caballo` 6 (W, trote) / 15 (Mayús, galope); ya no es la montura más rápida. Si corre más que su cadencia, el casco pisa menos rato (`DUTY_MIN`) en vez de resbalar. La mano no se curva en C: a media zancada sube alta con la rodilla muy doblada (forma una L, `FRONT_RISE`, `fold`) y al estirarse hacia delante la rodilla va recta (`step_target`); `horse_mesh.gd` `_sharpen_legs` deja cada tramo de la pata rígido.
- R a caballo (`main.gd` `_rear_horse`): se encabrita y relincha unos 2 s sin avanzar, y el jinete elfo saca la espada y la alza (`rider_legs.gd` `sword_follow`, `grip_axis`); la otra mano agarra la perilla de la silla (`horse_mesh.gd` `horn`, `rider_legs.gd` `_reach`, `grip_l`), inclinándose si no llega. Solo aspecto local: aún no se envía por red. Sin caballo, R sigue siendo la ulti.
- Silla del caballo nuevo: `horse_mesh.gd` `saddle_parts`, cortada del pelaje como la barda (manta con ribete, asiento con perilla y borrén, faldones con rodillera, cincha, aciones y estribos a la anchura del barril).

### Modelos nuevos integrados (solo en Godot)

- **Gólem v2** (`assets/golem/golem.glb`, `scripts/game/golem_rig.gd`): lo llevan el gólem de práctica (`golem`) y el jefe Titán (`titan`). Mira a -Z: el rig lo gira. El color del elemento va en la emisión (`o.col`). El Titán sincroniza `slam` con el aviso (`o.st_t`), lanza la volea con `punch` y ruge a media vida. `GolemRig.off` vuelve a las cajas.
- **Oso nuevo** (`assets/oso_nuevo/oso.glb`, `bear_rig.gd`): pose 1 zarpazo o mordisco, pose 3 se yergue y ruge. Montado usa `BearRig.RIDE`. `BearRig.off` vuelve al oso de pivotes (`test_bear.gd`).
- **Caballero de la colina** (`caballero_colina`, `knight_kinds.gd`, al final de `KINDS`; `knight_rig.gd`, `assets/caballero/` con `knight_hair.gd` para pelo, barba y capa): capitán de la guardia en el puesto `KNIGHT_POST` de `town_folk.gd`. Va a cara descubierta (sin yelmo). Consola: `/spawn caballero`.
- **Dragón Negro** = dragón v5 (`dragon_rig.gd`, `assets/dragon_anim/`). Su chorro es `flame_thrower.gd` (solo aspecto; el daño sigue en `dragon_fire.gd`) y `wild_fx.gd` ya no pinta el cono (`glb_flame`). El **Wyvern de Tormenta** (`wyvern`) usa el wyvern gris sin silla y ×1,3 (`creature_visual.gd` `_wild_wyvern`).
- Todos usan el meta `dragon_glb` con `rig` (como el zorro), así `main.gd` trata igual destello, muerte y cadáver. F8 los muestra todos.

## Reparto actual del trabajo

- **Compañero A:** modelos del lobo y del jabalí (ramas `lobo`/`jabali` de `mobMesh`).
- **Compañero B:** personajes (`mkHero`, `animHero`).
- **Claude, en la sesión del dueño del repositorio:** razas y territorios, comercio, habilidades y construcción (las secciones de arriba).

## Ideas pendientes (próximas fases)

- Misiones propias de cada raza y reputación con cada una (ahora todas son hostiles).
- Más piezas de construcción: escaleras, rejas y techos inclinados.

### Territorio, represalia y hambre de los jefes alados

- `HOME_R` limita la patrulla a la zona de la guarida; `CHASE_LEASH` solo se usa tras recibir daño y la persecución caduca a los 45 s.
- Si hiere un PNJ de una raza, el jefe alado puede perseguir a miembros de esa misma raza.
- Con hambre caza fauna cercana, muestra un aviso, mata una presa y aterriza para comer durante 18 s; el estado no da invulnerabilidad.
- La pose de mordisco y el aviso viajan por el `ents` existente. Pruebas: `test_flyer_brains.gd`, `test_flyer_roam.gd` y `test_mob_brains.gd`.
### Reacciones de razas y criaturas (2026-12-09)

- Las patrullas hostiles se detectan en cada tick cuando están a 60 m del jugador; la detección lejana conserva su LOD. Al recibir daño, criaturas y PNJ fijan al atacante y su grupo se suma; presas como el ciervo huyen y las mascotas pasivas obedecen su orden.
- Hostilidad de `race_wars.gd`: goblin → orco, elfo, enano, colina; orco → goblin, elfo, enano, colina; elfo → goblin, orco, elfo oscuro; elfo oscuro → elfo, enano, colina; enano → goblin, orco, elfo oscuro; colina → goblin, orco, elfo oscuro. La tabla es simétrica; las parejas no listadas no son hostiles.
- `retaliation.gd` gestiona la respuesta; los cazadores de jefes de `npc_life.gd` mantienen su control especializado. Pruebas: `test_reactions.gd`, `test_race_wars.gd`, `test_npc_life.gd` y `test_wildlife.gd`.
### Brechas y esclavos (solo en Godot)

- `siege.gd` da vida a los muros y puertas; los golpes pueden agrietarlos y abrir una brecha transitable con escombros y aviso visual.
- Los asedios usan arietes y rampas según la raza; el combate del jugador también daña las estructuras.
- Las derrotas cercanas pueden acabar en cautiverio: `capture.gd` lleva a los cautivos a la base, donde `captive_econ.gd` los pone a trabajar.
- Los esclavos conquistados muestran grilletes y piden ayuda; el jugador puede liberarlos con E y regresan a una fortaleza de su raza.
- Las incursiones que recuperan una fortaleza liberan a sus supervivientes. Pruebas: `test_breach_slaves.gd`, `test_siege.gd`, `test_captive_econ.gd`.

### Razas neutrales con el jugador (solo en Godot)

- Colina, elfos y enanos no te atacan sin motivo (goblins, orcos, elfos oscuros, Torre y fieras siguen igual). `scripts/sim/neutrals.gd`: mientras `mobs.gd update_mobs` mueve a una criatura de esas razas (o su montura), `Neutrals.ctx` hace que `w.plist()`/`targets()` te oculten (`hostile_to`); `plist_all()` es la lista sin filtro. Sin objetivo no hay marcador rojo ni alarma de campamento.
- Se enfadan por grupo y por jugador (`o.nang[id]`, `s.ang` por campamento, `ANGER_T` 150 s, se acorta si te alejas) cuando golpeas a uno o a su mascota (`retaliation.gd mark` → `offend`), matas a uno (`Diplomacy.on_kill` → `on_kill`), te quedas tras el aviso «¡Fuera de nuestras murallas!» (`WARN_T` 6 s; Salón y campamentos elfos/enanos) o hay corrupción de la raza.
- Reputación = `Diplomacy.rel("jugador", raza)`: baja con cada ofensa, se recupera sola sin enfado; con ≤ -40 te gritan y a los 3 s atacan a la vista. Saludan con una frase corta al pasar. Tus mascotas no cazan a los tranquilos (`_is_pet_prey`). Prueba: `test_neutrals.gd`.

### Sin textos sobre las cabezas (solo en Godot)

- Opciones → Gráficos → «Mostrar nombres, diálogos y textos de combate» (`show_texts`, apagada por defecto; `Settings.show_texts`, fijada en `ui_root.gd apply_settings`). Apagada se ocultan: nombre/nivel/rareza y etiqueta de mascota (`mob_overlay.gd`), bocadillos de `say` (también saludos, diplomacia, corrupción, aldeanos, mercaderes, guardias) y «¡Ayuda!» de esclavos (`race_wars_visual.gd`) y el nombre de Maestra Ilia (`world_props.gd`).
- Los datos siguen: `RW.say` guarda en `rw.says`, `sfx.gd _watch_says` toca la voz y el registro/noticias del HUD no cambian. Se quedan los marcadores («!», «?», «Zzz», barras de vida/jefe). Textos de combate: todo pasa por `fx_root.gd _floater` (daño, curación, Crítico, Bloqueo, Esquiva, Inmune, estados, botín, doma, captura); apagada no se dibuja ninguno, pero el evento `floater` y `stats.floaters` siguen (destello, sonido y partículas no cambian). Prueba: `test_hide_texts.gd`.

### Neutrales: arma envainada, más ofensas y reputación por jugador (solo en Godot)

- `neutrals.gd flags()` pone en `o.af` los bits `AF_CALM` (1<<20, neutral y sin enfado) y `AF_NOD` (1<<21, pasas a menos de 9 m); viajan con `ents`. `calm_pose.gd` (llamado desde `creature_visual.gd anim`) cabecea con el hueso `Head` (o el nodo `head`) y pasa el arma del enano y de los cuerpos de primitivas a la cadera; `elf_rig.gd` deja la espada en la vaina y, al enfadarse, reproduce el clip `draw`. El caballero solo cabecea (su arma va en la malla).
- Ofensas con aviso primero (`offence`): abrir un cofre dentro de un asentamiento neutral (`interact.open_chest` → `chest_opened`) y liberar un esclavo (`captive_econ.free_slave` → `on_free`; la raza liberada +8 por `dip_freed`, la captora pierde fama). Con testigos a 28 m, la 1.ª vez gritan el aviso; la 2.ª en 90 s enfada al grupo. No hay cultivos ni «aliado del enemigo» como pacto del jugador, así que no cuentan.
- Reputación por jugador: el local usa `Diplomacy.rel("jugador", raza)`; los compañeros, `s.prep[id][raza]` (se guarda en `Diplomacy.save_data` → `neut`). El anfitrión manda a cada invitado solo lo suyo (`nrep`, 3 enteros, cada 2 s si cambia) y el invitado envía `nthf` (x, z) al abrir un cofre; ambos se validan (`neutrals.gd on_msg`). El snapshot de diplomacia ya no lleva las claves «jugador». Pruebas: `test_neutrals2.gd`.
### Movimiento: andar, correr y saltar (solo en Godot)

- `godot/scripts/game/move_feel.gd` es la capa de sensación (no toca `player_sim.gd`): `gait` elige clip y cadencia del elfo por velocidad real con histéresis (pie sobre el suelo ≈ 1,0 hasta 10 m/s), `MoveFeel.update` da inclinación adelante/atrás (acelerar, frenar), ladeo en curva, cabeza que se adelanta a la curva y suavizado de escalones (`step_dy`). `hero_visual.gd` lo aplica al nodo entero (héroe y elfo) y `elf_skin.gd` reparte la parte de la columna y añade el hundimiento al aterrizar.
- Teclas y giro (`player_sim.gd`, `freerun.gd`): se anda a `WALK_SPD` 1,15 y se corre con Mayús (`RUN_SPD` 10,3); Espacio salta al pulsar; Z agacha (y baja en vuelo). El rumbo gira a `TURN_RATE`→`TURN_RATE_RUN` rad/s, en los giros cerrados se frena (`TURN_SLOW`) y el cuerpo sigue con un muelle (`BODY_SPRING`, `_turn_body`).
- `main.gd`: salto con memoria (`buffer_jump` / `tick_buffer`: Espacio pulsado a ≤ 0,12 s del suelo salta al aterrizar), empujón de FOV al arrancar el esprint (`fov_burst`) y cámara que se aleja 0,45 m al esprintar (por velocidad, no por suelo).
- Medición: `tests/probe_movimiento.gd` (sin ventana), `tests/test_movimiento.gd` (pies, continuidad, escalón, coyote, salto guardado, cámara) y `tools/shot_movimiento.gd` (vídeo con `--write-movie`). Lo que solo se arregla en `player_sim.gd` (arranque, frenada, caída del salto) está en `PROPUESTA_movimiento.patch`.

### HUD nuevo y menú radial (solo en Godot)

- Opciones → Gráficos → «Estilo de HUD: Nuevo / Clásico» (`hud_style`, por defecto «nuevo»; `Settings.hud_style`; `hud.gd set_style`). «Clásico» deja el HUD de siempre; «Nuevo» enciende `hud_skin.gd` (minimapa redondo con ticks N/E/S/O, flecha y puntos de interés; barras de vida, maná y EXP con «Lv.» y %; armas 1-3; barra de habilidades con letras, barrido de enfriamiento y adornos; brújula superior; lugar y hora; tarjeta «Misiones») y esconde las piezas clásicas que reemplaza. Aviso, jefe, alarma, noticias, indicaciones, construcción y el parpadeo de daño siguen siendo los de `hud.gd`.
- Tab (solo en «Nuevo») abre el anillo `radial_menu.gd` (8 segmentos; Esc, Tab o clic derecho cierran). Cada segmento abre el panel que ya existía: Inventario/Equipo (mochila, Equipo filtra), Habilidades, Fabricación y Personaje (pestañas de `ui_inv.gd`), Misiones (`Interact.open_quest`), Mapa (meta `ui = "map"`, lo dibuja `hud_skin.gd` con el mismo mapa en caché) y Ajustes (pausa + Opciones). I, K, L y P siguen abriendo sus pestañas; en «Clásico» Tab abre el inventario.
- Con un panel abierto el skin no se dibuja (`_panel`). En el valle el mapa usa casillas de 4 m (`N` = 400) pintadas por `valley_color` (color por altura `V_RAMP`, relieve con luz del noroeste, curvas de nivel cada 20 m, orilla de arena, agua más honda más oscura, sendas en tinta, orilla del agua fundida y grano de papel; cinco lecturas de altura por casilla; bordes envejecidos con `_map_age`; casillas de 2,5 m, `N` = 640). Encima, bosques como pinos dibujados (`_map_forest`: troncos de `w.cols` con etiqueta `arbol*`/`pino*`, una celda de 22 m con 3 o más árboles; se recuentan cada 4 s porque el valle los registra poco a poco) y las cuatro cumbres más altas con su altura (`_map_peaks`). El mapa grande enseña solo la zona jugable con los parajes de `place_labels` (cada uno con su dibujo pintado dentro de un medallón de pergamino y bronce, `_medallion`, carmesí con estrellas el legendario; cuarto campo: `assets/ui/mapa/` oso legendario, manada, mirador, barranco, puerta, lago y playa; `_lab_ic` da el tamaño, los que se pisan se separan con un hilo a su sitio, salen también en el minimapa; los nombres buscan un hueco libre en cartelas), el jugador con halo, rosa de los vientos (`_map_rose`), escala de 200 m (`_map_scale`) y leyenda (`_map_legend`).
- Pestaña Inventario (`ui_inv.gd _bag_tab`): arma y báculo grandes y 8 casillas de armadura (`_eq_slot`; «Quitar» va en la ficha), rejilla de `BAG_COLS` con su propio desplazamiento y la carga (`_load_box`). Capturas: `tools/shot_inv.gd -- out=/ruta --valle`.
- Paleta «bosque élfico» (2026-12-17): pino oscuro, jade y oro viejo en lugar del violeta, en `hud_theme.gd` (`VIO*` son ya jade; se conservó el nombre), `hud_style.gd`, `ui_kit.gd` (`_tint` lleva los neutros oscuros a pino) y los literales de `ui_inv.gd`, `hud_skin.gd`, `hud.gd` y `radial_menu.gd`. Las rarezas (`Kit.RT`/`RB`), el maná y los elementos no cambian. Iconos de menú: familia SVG `m_*` de `hud_style.gd ICO` (pestañas del inventario, `TAB_ICO`, y anillo radial vía `HudTheme.icon`). Barras con puntas en cuña (`HudTheme.bar`); casillas de objetos con fondo oscuro y la rareza en el filete y la franja de abajo (`_tile_box`).
- Estilo «crónica» (2026-12-17, sustituye al «bosque élfico»): cuero, pergamino, oro viejo y luz de luna (`hud_style.gd`: `GOLD`, `BRONZE`, `VIOLET` es ya luz de luna; serifa con `font()` y `title_font()`; marco `frame`/`ornate_rect` con filigrana en las esquinas y cresta con estrella élfica si mide más de 600 px; `star`, `rule`, `diamond`). `hud_theme.gd` añade `bar` (cuña con remaches), `gem`, `roundel`, `socket` y `title`. Iconos de objetos: `ui_kit.gd ICO` (43 formas con volumen: luz y sombra por degradado, hojas de acero teñidas por el color del objeto, remaches con brillo y sombra proyectada; se regeneran con `python3 tools/iconos_svg.py scripts/game/ui_kit.gd`; `ISH`/`ISH2` asignan objeto → dibujo; cada ranura de armadura tiene el suyo en `inventory_ops.gd SLOTS`).
- HUD «Nuevo» simplificado: el lugar y la hora van centrados bajo la brújula (ya no compiten con ella); vida y maná más altas; aguante, comida y agua en una fila con su icono; la barra de habilidades sin filetes a los lados; la tarjeta de misiones arriba a la derecha y la del jefe debajo de la brújula.
- Inventario: pestañas en tres grupos (`TAB_GROUPS`: Personaje, Viaje, Oficios) separados por una estrella. Mochila con la figura del personaje (`_doll`, `DOLL`: las 8 piezas alrededor, unidas por un hilo dorado a su sitio del cuerpo), arma y báculo debajo y botón «Ordenar» (`sort_by`: llegada, rareza, nombre; solo vista). Habilidades como árbol (`_skills_tab`: una columna por rama, medallones unidos, 5 rombos de rango, total actual, tarjeta «Puntos de habilidad» con `sk_free`). Misiones como crónica (hitos unidos y la misión actual con progreso y recompensa). Fabricar empieza con las estaciones cerca. El diálogo de la Maestra Ilia y la consola usan el mismo marco (`ui_root.gd _panel`). Capturas: `tools/shot_inv.gd` (`vistas=…,mis,…` para la pestaña de misiones).
- Iconos pintados (IA): `assets/ui/items/<forma>.png` (láminas de Codex recortadas con `python3 tools/iconos_ia.py LÁMINA COLS FILAS forma1,forma2,…`: quita el fondo negro y los huecos cerrados) y `assets/ui/items/<objeto>.png` para un objeto concreto (armadura zafiro de la Guardiana y espadas élficas). `ui_kit.gd ico()` usa primero el del objeto, luego el de la forma (`painted`; en las formas de `TINT` el magenta se cambia por el color del objeto) y, si no hay, el vectorial. Emblemas pintados de los 8 elementos en la barra de habilidades (`assets/ui/magia/<elemento>.png`) y marcas del mapa y del minimapa (`assets/ui/mapa/`: guarida, campamento, fortaleza, aldea, mercado, paraje; `hud_skin.gd pic`, quinto campo de `_poi_list`); sin imagen, el dibujo vectorial. Construcción y mascotas: piezas en `assets/ui/construccion/<pieza>.png` (con una línea de qué hace, `BD`), retratos en `assets/ui/pets/<animal>.png` (`pet_pic`) e iconos de las órdenes en `ord_<orden>.png` (`_ord_icon`); sin mascotas, `_pets_empty` enseña los animales domables con la comida de la tabla `TAME`. La mochila enseña el atuendo de la elfa del vestido (`_outfit`, `OUTFIT`; iconos en `assets/ui/items/elfa/`) cuando está elegida.
- `hud_theme.gd` guarda la paleta, los iconos vectoriales y las ayudas de dibujo. Todo se dibuja en un lienzo virtual de 1080 de alto escalado a la pantalla. Pruebas: `test_hud_new.gd` (`tests/run_hud_only.gd`); capturas y vídeo: `tools/shot_hud.gd` (`review/hud_*.png`, `review/hud.mp4`).

### Plaza de inicio (solo en Godot)

- Fase 1 de la ciudad de inicio (estilo SAO): plaza circular de `Town.R` 34 m en el centro, al nivel de `Terrain.PLAZA_Y`. `scripts/world/town.gd` tiene la disposición (radios, ángulos de los 4 caminos `PATHS`, farolas, bancos, jardineras, árboles) y `place(w)` añade el suelo llano (`surfs`, `floor_h`) y los choques; lo llama `main._build_world` tras `CivsGen.generate`, sin tiradas de `w.rnd` ni cambios en `Terrain.height`.
- `scripts/game/town_plaza.gd` (lo crea `world_props.gd build`, `animate` cada fotograma): pavimento por shader (losas en hiladas concéntricas, juntas, desgaste, anillos de bronce y estrella de ocho brazos), bordillo, caminos empedrados, monumento (estrado octogonal, fuente, dos arcos dorados apuntados y cristal azul flotante), farolas con luz solo de noche (una de cada dos), bancos, jardineras con flores, robles en arriates y estandartes azules. MultiMesh y mallas propias; las flores usan su propio RNG.
- La hierba se aparta de la plaza y de los caminos (`ground_cover.gd town_clear`); el terreno se empiedra hasta `Town.R - 3`. Los pilares y cristales del santuario siguen (los pide `test_menu`). El zorro de nueve colas vive junto a la fuente (`fox_guardian.gd SPOT`).
- Casas (fase 2): `Town.houses(w)` pone dos filas (`ROWS` 43 y 54,6 m) mirando a la plaza, con una calle en anillo entre ellas (`LANE_R`, `lane_arcs`), y 8 puestos de mercado a la entrada de los caminos (`stalls`). Se salta el agua, las laderas fuertes, los cofres y la aldea (`VILLAGE`, a 72 m). Variantes con su propio RNG (`HOUSE_SEED`). `place` añade choques (círculos a lo largo del frente) y quita los arbustos de dentro. `scripts/game/town_houses.gd` las dibuja: entramado, planta baja de piedra o revoque, voladizo, tejado a dos aguas con pizarras/tejas por shader, chimenea, ventanas que se encienden de noche (`set_night`), jardineras, tiendas con toldo y letrero; todo unido en pocas mallas por cuadrante.
- Capturas: `tools/shot_plaza.gd` (también calle, tiendas, vista aérea y de noche).

### Dash, césped, árboles y ambiente (solo en Godot)

- Dash: solo presentación (la mecánica de `player_sim.gd` no se toca). `move_feel.gd` da `dash_lean` (entrada y salida suaves) y el asentamiento al terminar (`settle_dy`, `settle_lean`); `hero_visual.gd` lo aplica al nodo (al elfo entero, al héroe en parte porque `hero_model.gd` ya se lanza). `dash_fx.gd` (lo crea `anime_move_fx.gd`): partículas con mezcla normal según el suelo (`ground_kind`: hierba, tierra/arena, nieve, roca). En `anime_move_fx.gd` el dash deja dos residuales tenues y un desenfoque radial en los bordes (`dash_blur`), sin líneas de velocidad.
- Césped: `ground_cover.gd` (capas `LAYERS`: hierba a 40 m, hierba densa a 15 m, flores, piedrecitas, plantas). MultiMesh que se envuelven alrededor del jugador y leen la textura del terreno y el mapa de bosque (`forest_image`). El ruido GLSL `NOISE` (`gc_cover`, `gc_tall`, `gc_tone`, `gc_flowers`, `gc_gust`, `gc_grass_col`) lo comparte `terrain_mesh.gd` (`anime_material`, uniform `forest_map`) para que claros y tonos coincidan. Nada usa el `rnd` del mundo.
- Árboles: el `TREE_SHADER` de `world_props.gd` varía cada árbol por su posición (`ih`, `ih2`: tamaño y forma de copa, tono, corteza; abedules con el uniform `birch` en `round_mat`), deforma el contorno de la copa en dirección radial (`lump`; por la normal de cada cara se abrían grietas) y hace temblar las hojas. La luz toon de las copas (`TOON_LEAFY`) añade contraluz. Raíces cercanas en las teselas (`root_mesh`, `ROOTS_FAR`; se ocultan con el árbol talado vía `tree_chunk`). Arbustos con el mismo shader (`bush_mesh`, `bush_mat`). `trees_mm` sigue con 5 tipos (lo exige `test_scene.gd`).
- Ambiente: `main.gd _anime_mood` pone niebla ligera entre árboles (`props.forest_at`, `_forest_k`) y ambiente de día casi neutro.
- Capturas y vídeo antes/después: `tools/shot_paisaje.gd` (`modo=fotos` / `modo=dash`), en `review/paisaje/`.

### Banda sonora y efectos de ElevenLabs (solo en Godot)

- Audio original generado con ElevenLabs (licencia comercial solo con plan de pago; ver `godot/CREDITS_AUDIO.md`). Lista y prompts: `tools/audio/manifest_full.py`; generar: `python -I tools/audio/elevenlabs_gen.py LISTA.json CRUDO` (lee `ELEVENLABS_API_KEY`, nunca la imprime; no repite lo ya generado); convertir: `tools/audio/process_audio.py CRUDO godot` → `assets/audio/{music,sfx,ambience}` y el registro generado `scripts/audio/elevenlabs_files.gd`.
- `samples.gd` antepone esos archivos al sintético de `recipes.gd` con el mismo nombre. Para un sonido nuevo: nombre en el manifiesto, nivel en `sfx.gd LEVELS` (y `BUS_OF` si es de interfaz) y una llamada `Sfx.play`/`Sfx.ui` en la mecánica.
- `music.gd`: menú (`sfx.menu`, lo pone `main.gd`), exploración rotando con silencios y combate con margen (`ENTER_T`, `MIN_COMBAT`, `HOLD`), siempre con fundido cruzado. Pistas en `TRACKS`. Prueba: `tests/test_audio_files.gd`.

### Barda del jabalí y talla de los enanos (solo en Godot)

- `godot/scripts/game/boar_armor.gd`: la barda del jabalí de guerra son láminas curvas generadas sobre el contorno del GLB (`_grid`), con ribete, remaches, silla, gualdrapa y testera. `boar_visual.gd` la monta; `tests/test_boar_riders.gd` exige los nombres de las piezas y la altura del asiento.
- Enanos: `dwarf_rig.gd` `MODEL_SCALE` 1,28; si cambia, ajusta `DWARF_HIP` en `boar_visual.gd` para que sigan sentados en la silla.

### Sin montaña ni mazmorras, hombres errantes, solo sonidos nuevos (solo en Godot, 2026-12-09)

- `main.gd` `OLD_BUILDINGS := false`: no se colocan el Salón de la Colina ni las mazmorras (fallaban). Sin ciudad no hay aldeanos, guardias, reclutas ni huestes que salgan de ella.
- `main.gd` `FLORA := false` (`clear_flora`): sin árboles, cactus ni rocas, de momento (rendimiento); no hay madera ni piedra que recoger.
- `scripts/sim/wander_men.gd`: dos cuadrillas de hombres (caballero y cuatro soldados) vagan cerca del jugador y pelean con las razas enemigas.
- `scripts/audio/sfx.gd` `only_recorded`: ahora `false` (decisión del responsable de audio): suenan la banda sonora, el ambiente y los efectos de ElevenLabs, que sustituyen a los sintéticos del mismo nombre. Con `true`, solo grabaciones nuevas, sin música ni ambiente; `CUT` calla las grabaciones antiguas.
- Luz y color: pase más cálido y con más contraste (`main.gd` `_anime_mood`, `fx_sky.gd`, `toon_kit.gd`).
### Repaso de luz y color (solo en Godot)

- Base: el parche gráfico de DeepSeek (cielo, ambiente, bandas toon, niebla); encima, este repaso. Notas y comparación en `review/NOTAS.md` y `review/comparacion.png` (antes · DeepSeek · final); capturas con `godot/tools/shot_gfx.gd` (aspecto de elfo fijo, sin HUD).
- `main.gd _anime_mood(sk)`: ambiente azul de noche (`NIGHT_FILL` 1,1), malva cálido en el ocaso (curva `4·día·(1-día)`), sombras del sol suaves (`shadow_blur`, `shadow_opacity`) y niebla por bioma (`FOG_DESERT`, `FOG_SNOW` según `Terrain.des_w`/`sno_w`).
- `fx_sky.gd`: cielo diurno más azul, luna plateada, gradación con medios tonos (sombras frías, luces cálidas), agua con fresnel, aureola de espuma y apagado nocturno (uniforms `lum`, `sky_col`).
- `world_props.gd`: el follaje y la hierba conservan color en sombra (`dk` en `TOON_LIGHT`), tono por árbol (`tv`) y manchas de pradera (`vGV`). `weather.gd FOG_SNOW` vuelve al valor de referencia (lo exige `test_weather.gd`). Prueba: `test_gfx_pass.gd`.

### Planta 1: rendimiento, matas, ganado y aves (solo en Godot, 2026-12-16)

- `landscape/terrain.gdshader`: las lecturas que solo pesan en algunas zonas (triplanar de roca, grava, normales de orilla y sendero, ARM) se saltan donde su peso es 0, con `textureGrad` dentro de las ramas. Mismo aspecto, ~1–2 ms menos de GPU. Medición: `tests/bench_valley_perf.gd` (fuerza VSync off cada fotograma: `ui_root` lo vuelve a activar tras empezar y medía a 60 Hz; `tests/bench_valley_walk.gd` tenía el mismo fallo).
- Matas con bayas (`berry_bushes.gd`): tarjetas con recorte alfa (`bush_cards.gd`, atlas `assets/flora/arbusto_hojas.png` de `tools/gen_bush_leaf_atlas.py`, shader `bush_foliage.gdshader` con viento). MultiMesh por sector de 48 m, dos LOD (cerca con sombra hasta 42 m, lejos hasta 165 m). `tick(dt)` abre y sacude la mata cuando la atraviesan el jugador, las criaturas o el ganado (`INSTANCE_CUSTOM`); recogida, sigue en pie sin bayas. Escondite: `scripts/sim/bush_cover.gd` (lo usan `npc_ai.animal_sense` y `goblin_ai.vis_of`); agachado dentro, aviso «Oculto entre los arbustos».
- Ganado (`landscape/valley_livestock.gd`): vacas, ovejas con carnero (Pradera de la Loma) y cabras montesas (íbice, ladera de levante). Rigs de `tools/bake_livestock_rigs.gd` → `assets/fauna_valle/rig/*.scn` (esqueleto, pesos y clips idle/graze/walk/run/alert, LOD). IA de rebaño: pastar, deambular, alerta y huida del jugador o de lobos/osos; se calma. No son criaturas de la simulación. `--ganado-base` vuelve a la fauna estática.
- Aves (`landscape/valley_birds.gd`): águilas que ciclan en térmicas y un bando de cornejas que pica y salta en el prado, despega al acercarse el jugador, vuela en bando y se posa en otro sitio. Usa `avian_flight_model.gd`. `--aves-valle-base` lo quita.
- Capturas: `tests/capture_claude_review.gd`, `tests/capture_livestock_rigs.gd` (en `_claude_review/`).

### Rasgos del elfo en el visor de la cara (aún no en el juego)

- `godot/scripts/game/elf_traits.gd`: color de pelo, largo, tono de piel y color de ojos (tablas `HAIR`, `LENGTH`, `SKIN`, `EYES`), guardados en `user://aspecto.cfg`, sección `rasgos`. De momento solo los usa `tools/face_viewer.gd` (teclas H, J, K, O); el elfo del juego no cambia.
- Los aplican los uniforms `skin_tint` (`elf_face_skin.gdshader`), `iris_col` (`elf_eye.gdshader`) y `tint`/`cut` del pelo (`elf_hair.gdshader`, `elf_strand.gdshader`).
- Objetivo de pelo y piel: `codex-face/pic2/goal_front.png` (fuera del repo). Las hebras se agrupan en mechones (`CLUMP` en `elf_strands.gd`), la coronilla tiene volumen (`CROWN`) y parte de las tiras de delante bajan por la sien por delante de la oreja (`FRAME`, sin atravesar la piel: `_off_skin`), el cuero cabelludo se tiñe con el pelo y el nacimiento se difumina en la piel (`hairline`, uniform `hair_col`).

### El Valle de la Puerta es la planta 1; planta 2 limpia; elfa del vestido (solo en Godot)

- **Planta 1 = Valle de la Puerta** (`godot/landscape/`, mapa de 1600×1400 m con barranco, cueva del oso, fauna propia): `main.gd _valley_default()` lo activa al jugar con ventana. Sin ventana (las pruebas) vale el mapa antiguo de la referencia, salvo `-- --valle`/`--entrar-valle`; `-- --sin-valle` lo apaga siempre. El valle no tiene portal: se sube con `/planta 2`.
- **Planta 2** sin criaturas ni estructuras de la planta 1: `planta2.gd strip(w)` (tras `generate()`) quita criaturas, ruinas, guaridas, cofres, aldea, campamentos y sus choques sin etiqueta; `world.gd sim` no ejecuta ni PNJ ni razas ni apariciones en la planta 2; `world_props.gd` no dibuja plaza, ruinas ni aldea y `terrain_mesh.gd` no pinta la plaza empedrada. Quedan paisaje, árboles, ciudades japonesas y el portal (`teleport_portal.gd`, sin bola ni chispas). Prueba: `test_plantas.gd`.
- **Personajes: solo el héroe y la elfa del vestido y las joyas** (`godot/elf_preview/avatar.gd`, se elige con F10; F3/F4 poder de la naturaleza). `ElfSkin.SKINS` solo tiene el héroe: se quitaron el elfo guerrero (negro/oro/plata) y la elfa de armadura (`assets/elfa`). Los modelos de `elf_hero`/`elf_sorc` siguen en `assets/` solo para los PNJ elfos del mapa antiguo.
- **La Puerta** (`landscape/valley_portal.gd`, al sur de la Casa de la Loma, `SITE` 7,5 / 380, de cara al inicio): portal del valle a la planta 2. Estrado de losas, el gólem (`assets/golem/golem.glb`, pose fija `atlas_pose`: IK de dos huesos que sube los puños sobre la cabeza) sosteniendo un mundo en miniatura (`valley_portal_world.gdshader`), trilito detrás con runas en la cara interior de los pilares y velo que refracta (`valley_portal_veil.gdshader`), corro de 7 menhires y tierra pisada. Piedra: `valley_portal_stone.gdshader` (cliff.jpg triplanar, musgo, ruido relativo a `origin` por precisión; sin bump por derivadas, que en Compatibility sale en bloques). `plantas.gd` lo usa como portal de la planta 1 cuando hay valle (`golem_at`, `valley_on`, `place` → `VALLEY_GATE.place`: suelo del estrado con `"puerta": true` en `cols.surfs`, choques de pilares, gólem y menhires) y al volver de la planta 2 se llega delante del estrado. `main.gd` lo instala junto a la ventisca y llama a `Plantas.place` también en el valle. Sin hierba en el estrado (`valley_grassland.gd tread_open`); nombre en el mapa y en el HUD. Sin `w.rnd` (RNG con semilla `SEED`). `--sin-puerta` lo quita. Prueba: `tests/test_valley_portal.gd -- --valle`; capturas: `tests/capture_valley_portal.gd -- --valle [noche]` (`sitio` = vistas del inicio).
- **Montañas de lejos** (`terrain.gdshader`, `far_mountains`; `--montes-base` lo quita): a más de ~55–230 m y por encima del fondo del valle, las laderas pasan de la tierra mineral (que de lejos parecía dunas) a prado alpino verde oliva abajo y roca gris en lo empinado y alto, con cárcavas en vertical sobre los ejes del mundo (con la dirección de la pendiente salían remolinos) y valores oscuros porque el sol y el tonemap fílmico las quemaban a beige. La neblina del valle (`valley_sky.gd`) es más fría y fina (densidad 0,00015/0,0002): era lo que más lavaba las cumbres. Capturas antes y después: `tests/capture_valley_montes.gd -- --valle <etiqueta>` (pruebas: `sin-niebla`, `niebla=`, `aerea=`, `sol=`).
- **Rendimiento del valle** (`tests/perf_valle.gd -- --valle [etiqueta]`, sin vsync, 6 sitios; `barrido`, `base`, `luces` y `grupos=<ruta>` miden qué cuesta cada parte): en la GPU integrada (Ryzen 5 9600X, Compatibility) pasó de 13 a 22 fps. **Mide con el lanzador real** (`--rendering-method forward_plus --rendering-driver vulkan`, que usa la RTX) y `px=3686400` (los píxeles de 2560×1440); la línea `REAL` da scripts (marcas al principio y al final de los `_process`, `perf_marca.gd`), CPU de render y GPU, y el fps que saldría. Las ventanas de prueba no se ven y el compositor las frena a 60 fps: el tiempo por fotograma de ellas no vale. En la RTX 5060 Ti a 1440p: ~87–105 fps tras cargar (scripts ~6 ms, render ~3, GPU 8,5–11,5). Con TAA (el valle) ya no se suma el MSAA 2x de «alta» (`settings.gd apply_graphics`, ~1,5 ms de GPU). En el valle `world.gd sim` se salta los sistemas de razas, Torre, ciudades y mazmorras (`Terrain.valley`): solo corren fauna, caballos, constructores y miembros caídos. VSync viene apagado por defecto (`settings.gd`). El fondo 3D del menú (`menu_stage.gd`, SubViewport con MSAA 2x) se seguía dibujando toda la partida: ahora solo con el menú a la vista (~15 ms). Las lámparas de la casa siguen la noche y la distancia (`valley_loma.gd _process`; ~36 ms junto a la casa: en Compatibility cada luz vuelve a dibujar cada malla que toca). El relieve de las montañas lejanas usa derivadas de pantalla en vez de 3 lecturas más de ruido. Lo que más pesa ahora: el shader del terreno (~20 ms), las sombras del sol (~13 ms; 2 cortes en vez de 4 ahorran ~5) y las copas lejanas de `LaderasVivas` (~8 ms).
- **Casa de la Loma** (`landscape/valley_loma.gd`, sitio en `loma_layout.gd`, modelo y muebles en `loma_v13/`): casa amueblada junto al inicio del valle. Se entra con W por la puerta, E sube la escalera al altillo, se sienta en el banco o se tumba en la cama; cámara corta dentro (`main.gd _update_cam`), techo en `player_sim.gd` (`ceiling_y`), reaparición en el porche (`loma_spawn`) y cofre propio (`loma_v13/chest/store_loma.gd`, guardado en `s.loma_store`, máximo 8 objetos validados). `foliage_placement.gd plantable` no planta en el solar. Prueba: `-- --valle --loma-qa` (sin partida guardada: empieza en el porche).
- **Noche del valle** (`landscape/valley_night.gd`; `--sin-noche` la quita): antes el valle solo tenía los presets fijos de `valley_sky.gd` y el reloj del juego no lo oscurecía. Ahora `tick` (desde `main.gd _update_sky`, fuera de la mina) funde el preset con la noche según `Weather.sky(world).day`: luz de luna plateada desde donde estaba la del preset, naranja en el paso, ambiente y niebla azules, algo más de exposición; en cuanto empieza el ocaso (`SWAP` 0,02) entra `valley_night_sky.gdshader`, que reproduce el cielo del preset (dorado o de día, sin salto) y le añade un ocaso naranja y rosa en el horizonte del lado de la luz (`dusk`), y luego estrellas que titilan, Vía Láctea y luna con halo. `capture` (tras cada `ValleySky.apply`) guarda los valores del preset, de los que siempre parte. De día no toca nada. Capturas: `tests/capture_valley_montes.gd -- --valle <etiqueta> noche` (o `hora=0.74` para el ocaso y `preset=0` para el cielo de día).
- Las montañas de lejos también tuercen la normal por crestas y cárcavas (`mtn_h` en `terrain.gdshader`): la malla de lejos es lisa. `fog_sun_scatter` bajó (0,05/0,04) porque velaba las cumbres al mirar hacia el sol.
- Los arbustos de bayas (`berry_bushes.gd _ok`) no se ponen en los caminos (canal 1 del terreno, con 2,5 m de margen) ni en el anillo de La Puerta.
- **El titán que sostiene el valle** (`landscape/valley_atlas.gd`, como Atlas; la torre de plantas descansa sobre él): bajo el terreno cuelga una panza de roca (rejilla de `CELL` 20 m cosida al borde del terreno y colgada del suelo más bajo de alrededor, `low_y`, para que el fondo del valle no asome; `belly`: poco en los bordes y ~230 m en el centro, con crestas; el mar de levante tiene la suya, `sea_belly`, por debajo del talud de la costa; las dos miran hacia abajo. `valley_atlas_rock.gdshader` es `unshaded` con luz propia del cielo de abajo, porque con la luz del juego salían manchas de sol sueltas: estratos, tierra y raíces bajo el borde, vetas que brillan junto a los puños) y debajo el gólem del GLB a `SCALE` 340 (~900 m) con la nuca contra la roca y los puños bajo poniente y levante (`Gate.atlas_pose` con manos, codos, espalda y cabeza propios; se posa ya dentro del árbol porque al entrar el esqueleto vuelve al reposo). Solo vista: sin choques, sin sombras, sin `w.rnd`. Se ve volando o desde lejos (desde el suelo los bordes lo tapan y `cam.far` es 900). `--sin-titan` lo quita. Capturas: `tests/capture_valley_atlas.gd -- --valle` (`abajo`: solo vistas desde debajo).
- `elf_preview/motion.glb` (106 MB) no cabe en GitHub: está en `.gitignore` y hay que copiarlo a mano (o repartirlo aparte). Sin él, la elfa del vestido no carga y se juega con el héroe.
- **Relieve, arboledas y fauna extra del valle** (se apagan con `--relieve-base`, `--arboleda-base` y `--fauna-mas-base`): `landscape/valley_relief.gd` suma cordilleras y lomas a la altura (oeste, sur y este; hasta ~140 m) respetando los caminos, los lugares (`KEEP_R`) y el agua con una distancia chamfer. `valley_extra_groves.gd` añade ~1.300 árboles en arboledas fuera de las originales con su propio RNG. `valley_fauna.gd add_more` pone 43 animales más (ciervos, caballos, lobos, osos; metadato `adicionales`). `terrain.gdshader` tiñe las alturas de verde alpino y pone nieve por encima de ~118 m (no en el paso norte). Captura: `tests/capture_valley_relief.gd`.
- **Ganadería** (`landscape/valley_livestock.gd`, `scripts/data/husbandry_data.gd`): vacas, ovejas, carneros y cabras se doman dándoles bayas (E; vaca 3, oveja 2, resto 3), agachado (Z) y despacio con bayas para que no huyan. Una vez domados salen del rebaño (`_own`), ya no huyen y se ordeñan con un cubo (E → `cubo_leche`, que se bebe y devuelve el cubo; la leche se recupera con el tiempo) y se atan con una cuerda (H): te siguen con una cuerda visible y se sueltan con H o a más de 24 m. Recetas: cubo = 4 madera, cuerda = 2 cuero. `main.gd` solo pasa E/H y el aviso. La cuerda termina en un lazo de cuerda alrededor del cuello y sale de la mano derecha de la elfa (hueso `Hand.R`; con el héroe, de la cintura). **Lobos pastores y guardianes:** un lobo domado (carne) defiende al ganado domado de lobos, osos, arañas y escorpiones a menos de 32 m (órdenes de mascota `atq`) y con `,` reúne a los animales rezagados y los empuja hacia ti (orden `esp` detrás del animal; `_guard_tick`); los animales rodean obstáculos (`_avoid`). De momento no se guardan los domados: al recargar vuelven al rebaño. Prueba: `tests/test_ganaderia.gd`; captura: `tests/capture_ganaderia.gd`.
- **Bajo el agua, cielo y árboles** (`landscape/valley_underwater.gd` + `valley_underwater.gdshader`, `valley_sky.gd`, `valley_ecology.gd`): con la cámara por debajo de la superficie (`WaterMotion.surface_at`) la niebla se vuelve verde azulada y corta, se ve el techo del agua desde abajo (ventana de Snell, cáusticas) y flotan motas; se apaga con `--sin-subacuatico` y no actúa en pruebas sin ventana. El cielo suma brillo suave (glow), contraste, perspectiva aérea y sombras a 175 m con 4 divisiones. Los robles tienen una ligera inclinación y algunos son ancianos (+28 %), calculados con `hash(p)` para no mover el resto del bosque. Capturas: `tests/capture_valley_underwater.gd`, `tests/capture_valley_relief.gd`.

### Clima realista del valle (solo en Godot)

- `scripts/sim/weather.gd` decide el tiempo (anfitrión) y `weather_effects.gd` sus efectos en jugadores, criaturas y estructuras; el dibujo es aparte y solo visual: `landscape/valley_weather.gd` (`install`, `apply` tras la noche del valle en `main.gd _update_sky`). No usa `w.rnd`. `--sin-clima` lo quita.
- Cielo: nubes de volumen, bruma, aurora y arcoíris en `weather_clouds.gdshaderinc` (dentro de `valley_night_sky.gdshader`). Lo que cae: `weather_fall.gdshader` (mallas de tarjetas sin partículas). Además `weather_bolt`, `weather_tornado`, `weather_mist` (niebla con volumen, solo Forward+) y `weather_lens`.
- Suelo y objetos: valores globales `wx_*` (`project.godot`) y `weather_surface.gdshaderinc`. Un shader nuevo del valle se moja y se nieva con `WX_COVER` (piedra, madera), `WX_LEAF` (hojas) o `WX_ICE` (agua) al final de `fragment()`. Un global `wx_*` nuevo va en `project.godot` y en `scripts/boot/wx_globals.gd` (la actualización automática no vuelve a leer `project.godot`). Los StandardMaterial3D quietos los convierte `weather_materials.gd` al empezar.
- Un clima cada vez: `force` llama a `_clean`, que quita el anterior (tornado, niebla, arena, nieve del suelo…). En la partida, `_hourly` entra con sol y cada `TURN` (5 min reales) alterna un clima al azar según la zona del jugador (`zone`, `ANYWHERE` en todo el mapa y `BY_ZONE` con sus pesos; `LEAVE` = en qué queda al salir de su zona; `HOURLY` = lista: el índice va por red, lo nuevo al final) y sol. Meta `wx_fixed` lo para (capturas y medidas). El tornado te suelta a los `TORNADO_HOLD` s y deja de seguirte.
- Tirones: `main.gd _warm_fauna` monta cada animal al cargar y `valley_weather.gd _warm` compila sus shaders con el menú delante; el mapa se rellena con tiempo máximo por fotograma (`hud_skin.gd _fill`). Se miden con `tests/tirones_clima.gd` y `tests/perfil_nodos.gd`.
- Viento: `foliage_wind.gd gale` y el global `wx_wind` mueven hierba, matas, pinos y robles (`wx_sway`; un StandardMaterial3D se mece si lleva la meta `wx_sway`), y `valley_leaf_fall.gd` arranca hojas de los robles (hasta `GALE_LIMIT`). El balanceo grande y las hojas solo van con el clima «viento fuerte» (`valley_weather.gd` `blow`, `BLOW`).
- Hielo: `collision.gd ice_at` deja andar por ríos y lagos helados.
- Capturas: `tests/capture_valley_clima.gd`; coste por clima: `tests/perf_clima.gd` (los dos con el lanzador real y `-- --valle`).
