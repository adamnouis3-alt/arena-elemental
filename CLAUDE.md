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

### Enano guerrero: modelo y voz (solo en Godot)

- `enano_gue` usa `godot/scripts/game/dwarf_rig.gd` (`assets/dwarf_rig/dwarf.glb`: 14 clips, barba con física en `dwarf_beard.gd`, hacha en la mano). El resto de enanos, incluido el jinete, siguen con el cuerpo procedural. El casco va en el GLB (`dwarf_helm`): lo lleva más o menos la mitad, según el id (`helm_for`).
- Su voz son los clips de `assets/audio/sfx/enano/` (`samples.gd`; `sfx.gd` `creature` los usa en lugar de la voz sintetizada).

### Voces de orco y frases habladas (solo en Godot)

- Orcos: `assets/audio/sfx/orco/` (gritos, golpes, dolor y muerte en `samples.gd`). Las viñetas de orcos y enanos (`race_wars.gd` `say`) se oyen: `scripts/data/voice_lines.gd` liga el texto exacto con su clip y `sfx.gd` `_watch_says` lo toca. Si añades o cambias una frase de esas razas, genera su clip (`tests/test_voices.gd` falla si falta).
- Los jinetes de lobo gritan al entrar en combate y charlan en la patrulla (`wolf_riders.gd` `_voice`).

### Jinete espectral y aspecto de elfo (solo en Godot)

- `jinete_espectral` a pie y montado, y los guardianes de la Torre Oscura (`caballero_espectral`), usan `godot/scripts/game/shadow_rig.gd` (`assets/shadow_rider/`: 18 clips, capa con muelles, aura negra, sin brillos). El Heraldo sigue con el cuerpo anterior. `LIFT` y `TINT` ajustan su color a la luz del juego.
- El `wyvern_gris` se doma con 3 carnes sin herirlo y se monta con H (`MOUNT`/`TAME` en `wyvern_kinds.gd`): en el suelo corre; con Espacio despega, Z baja y sin tocar nada se queda en el aire (`scripts/sim/wyvern_ride.gd`, llamado desde `horses.gd` tick). Montado se dibuja a `mount_sc` 0,55 y `main.gd` le pasa la altura (`o.y`) a su rig.
- `wyvern_gris` (al final de `KINDS`, `wyvern_kinds.gd`) usa `storm_wyvern_rig.gd` (`assets/wyvern_gris/`, con silla de guerra); no aparece sola. F8 (`scripts/sim/showcase.gd`) pone delante las criaturas nuevas, quietas.
- Opciones → Controles → «Los enemigos no me ven» (`World.unseen`): `plist()` te marca como no objetivo; no vale para un invitado del cooperativo.
- El jugador puede verse como el elfo guerrero: `godot/scripts/game/elf_skin.gd` (`assets/elf_hero/`). F6 cambia de aspecto (héroe y tres armaduras), F7 el yelmo; se guarda en `user://aspecto.cfg`. Solo es visual y local: en primera persona y para los compañeros del cooperativo se ve el héroe. Vida y gestos: parpadea (dos párpados de piel que bajan), la cabeza mira a un lado y vuelve, respira y cabecea al golpear o recibir (la malla no tiene mandíbula ni formas, así que no abre la boca). Sacar y envainar la espada (M) reproduce el clip `draw` entero (más deprisa), quieto, y un golpe lo corta; los tajos compensan el avance de la cadera del clip para que el cuerpo no se aleje de su sitio. El modelo solo trae tela entre las placas de la cadera y la rodillera: `_make_cuisses` añade dos láminas de placa por muslo (con el material de la espinillera y el ribete de la rodillera, `CUISSE`) sujetas al hueso del muslo. Su espada es la elfica de hoja curva y empuñadura de cisne (`assets/elf_hero/espada_cisne.glb`, `_make_swan`, en el hueso `Sword`; la `elf_sword` y su vaina originales quedan ocultas; la vaina curva `vaina_cisne.glb` y la espada envainada van en el hueso `Hips`, y la espada del puño en `Sword`). Agacharse (`_pose("sneak")`) deja solo la mitad del vaivén del clip de andar en piernas y brazos y pone encima una sentadilla baja con el tronco inclinado y la mirada al frente. Las venas grabadas de la armadura van pintadas en las texturas `oro_elf_armor.jpg` (oro) y `negro_elf_armor.jpg` (negro), sacadas de las líneas claras de la plata original; la rodillera pesa en parte al muslo (`_fix_knees`) para quedarse sobre la rodilla al agacharse. En primera persona (`set_first_person`, `_fp_arms`) se ve el brazo de la espada del elfo, estirado y llevado delante del ojo con un IK de dos huesos; el cuerpo no sigue el clip del golpe y el tajo lo traza la mano (`_fp_slash`). Sin yelmo, pelo, párpados ni vaina.

- Elegir personaje: selector «Personaje» (Héroe / elfo y sus armaduras) en el inicio y en Opciones → Controles (`main_menu.gd` `sync_char`); usa `ElfSkin.set_choice`, así que F6 y el menú van a la par. Por red aún no se envía: los compañeros ven el héroe.

### Jinetes de lobo (solo en Godot)

- `lobo_corrupto` (`wolf_kinds.gd`, en `KINDS`) es la montura de los orcos (`orco`); los goblins no montan. IA, parejas y patrullas junto a las fortalezas orcas: `godot/scripts/sim/wolf_riders.gd` (campos `wrider` en el lobo y `wrides` en el jinete).
- En combate alterna una pasada (deja al enemigo a su derecha y el jinete da el tajo) y un salto con mordisco. Ataca a jugadores, mascotas y razas enemigas; a estas el tajo les corta la cabeza al rematar (`cleave`, respeta Opciones → Desmembramiento). Los jugadores nunca pierden miembros.
- Modelo: `corrupted_wolf_rig.gd` (`assets/lobo_corrupto/`, reutiliza la marcha y la muerte de `wolf_rig.gd`); asiento: `wolf_rider_visual.gd`; pose de montar y tajo: `rider_legs.gd` (montado, el rig del orco no ve `atk` ni `af`).
- La cabeza cortada (de cualquier decapitación) se dibuja con `godot/scripts/game/gib_head.gd`.
- Consola: `/spawn jinete_orco 3`.

### Zorro de nueve colas (solo en Godot)

- `zorro_nueve_colas` (`fox_kinds.gd`, añadido a `KINDS`) es el guardián del centro del mapa: `scripts/sim/fox_guardian.gd` lo coloca (anfitrión o en solitario), está en calma hasta que lo hieren, muerde, da zarpazos y lanza fuego espiritual, vuelve a su sitio y reaparece a los 10 minutos.
- Modelo: `scripts/game/fox_rig.gd` (`assets/zorro/zorro.glb`). Consola: `/spawn boss zorro`.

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
- `godot/scripts/sim/flyer_roam.gd`: el wyvern y el Dragón Negro no tienen correa. Patrullan todo el mapa con rumbo de giro limitado y altura que sube antes de las crestas, cazan a PNJ armados además de jugadores y mascotas (`is_prey`, `pick`; el blanco PNJ es `{id,pos,alive,npc}` y se hiere con `Roam.hit`), y vuelven a posarse y descansar en su guarida. La dinámica de vuelo está en `flyer_roam.gd` (`fly_vel`, `fly_y`): el rumbo gira a un máximo de rad/s que baja con la velocidad, la velocidad sube y baja con aceleraciones finitas (`ACC`, `DEC`; más en picados) y la altura cambia a velocidad vertical limitada. La altura se integra en el mundo (`o.wy`, suelo suavizado y vista adelantada), no sobre el suelo de debajo, y su objetivo cambia como mucho `FH_RATE` m/s. En el aire el cuerpo mira hacia donde vuela (avisos, picados y pasadas incluidos). `scripts/game/flight_pose.gd` es común a los dos rigs (salvajes y montado): aleteo pesado (0,8×–1,2×) que bate para subir o acelerar y planea entre tandas, cambiando de clip solo en la fase en que las alas coinciden y con fundido; subida medida en el mundo; cabeceo y alabeo con muelles y giro alrededor de la cadera (el jinete no se despega de la silla). La compensación de la altura horneada se funde con el mismo peso que el clip y en despegue y aterrizaje se lee de la cadera del clip (`baked_lift`); las acciones aéreas llevan la cadera a la altura del vuelo. Prueba: `tests/test_flight_feel.gd` (`tests/run_vuelo_only.gd` corre solo las del vuelo). `flight_layer.gd` (SkeletonModifier3D en ambos rigs) añade movimiento secundario encima de los clips: ola y muelle de la cola contra el giro, cuello y cabeza que compensan cabeceo y alabeo, y flexión de las alas con la subida. Mientras dura una acción aérea (aliento, mordisco, golpe de cola) alas, patas y cola siguen el ciclo `fly` (el clip de acción las congelaba). Además hace inercialización: un salto de pose de un hueso entre dos fotogramas (más de `POP` rad o `POP_POS` de posición) se convierte en una transición que decae en ~0,15 s. El radio de giro mínimo es `R_MIN` (30 m wyvern, 70 m dragón) y los giros tienen aceleración angular (`TURN_ACC`). Picados, pasadas, aliento y orbes (`fl`) hieren a PNJ. `w.set_meta("flyers_off", true)` apaga la caza en las pruebas.
- Guaridas: `dragon_lair.gd` `place_wyvern` lleva el wyvern a la repisa llana más alta de la montaña (tras `generate`, sin tiradas; worldgen sigue igual por la prueba de paridad) y el dragón duerme detrás de la Torre Oscura (lado opuesto a la plaza).

### Lobo y caballo (solo en Godot)

- El pelo son mechones de geometría que ondean en el shader: el lobo en la malla `wolf_fur` de `assets/lobo/lobo.glb` (`wolf_rig.gd` `_ripple`, con el vaivén de `fox_rig.gd` `SWAY`) y el caballo en `scripts/game/horse_hair.gd` (crin, tupé, cola, cernejas, ollares y boca; se montan en `horse_mesh.gd` `coat_mesh`, que también marca los músculos). El corcel sombrío (`sombra`) no los lleva.
- Las capas del caballo se repintan con `tools/blender/horse_paint.py` (pasos en su cabecera).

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
