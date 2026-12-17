# Arena Elemental Open World → Godot 4.7.2 (GDScript, Compatibility renderer)

Native port of `reference/mundo.html` (commit in `reference/commit.txt`). The browser game is not wrapped
or embedded. One implementer (Claude) integrates in this folder; helper agents (Claude subagents) each wrote
their own files, which were reviewed against the reference and wired in by the implementer (see change log).

## How to run

Agents here only use `./godot-check` (headless):

```
./godot-check --editor --import --quit              # import assets (GLB) / refresh caches
./godot-check --quit-after 120                      # boot scenes/main.tscn headless for 120 frames
./godot-check --script res://tests/compile_all.gd   # compile every script (exit 0 = all compile)
./godot-check --script res://tests/run_all.gd       # all deterministic tests (exit 0 = all pass), ~2 min
ONLY_TEST=tame ./godot-check --script res://tests/run_all.gd   # one test file by name substring
node tools/extract_reference.mjs                    # regenerate data/reference_tables.json + parity_fixtures.json
node tools/extract_world.mjs                        # regenerate data/world_fixture.json (runs the reference's world generation)
```

To play (GUI, run by the user):

```
/home/yss/Documents/Codex/2026-12-05/h/outputs/Godot_v4.7.2-stable_linux.x86_64 --path /home/yss/Documents/Codex/2026-12-05/h/work/arena-elemental-godot
```

Start card: name, "Jugar solo", "Crear sala cooperativa", room code (`IP:puerto`, default port 24680) +
"Unirse a una sala". "Cargando el mundo…" lasts ~6 s (terrain mesh and seeded world built on worker threads).
Controls: WASD/flechas mover · ratón mirar · clic atacar · con espada clic derecho/F golpe potente · con báculo
clic bola · clic derecho poderoso (3 s) · R ulti (10 s) · F escudo (2 s) ·
Espacio saltar (tres veces: volar) · Mayús correr · C esquivar · E usar/recoger/domar/hablar · H montar/bajar ·
G volar · Z bajar en vuelo · 1-8 elemento · Q siguiente elemento · X arma/báculo · Y comer · T poción ·
V primera/tercera persona · B construir (1-6/rueda pieza, R girar, clic colocar, X/clic derecho quitar) ·
I/Tab inventario · º/F2 consola admin · Esc pausa (guarda) / cerrar panel.
Saves: `user://mundo-save-v2.json` (autosave every 5 s, on pause and on window close); camera mode in
`user://mundo-cam.txt`. Saves are disabled in headless runs so tests never touch the player's save.

## Layout

| Path | What |
|---|---|
| `reference/` | read-only source of truth (`mundo.html`, `browser-architecture.md`) |
| `tools/extract_reference.mjs` | node: evaluates the reference's own table literals/functions (verbatim slices) → `data/reference_tables.json`, `data/parity_fixtures.json` |
| `tools/extract_world.mjs` | node: runs the reference's top-level script (THREE/DOM stubbed), instruments `rnd` → `data/world_fixture.json` (179,189 draws, 2665 collision circles, every generated object) |
| `scripts/core/jsmath.gd` | JS-exact helpers: clamp/lerp/smooth/wrapA, `Math.imul`, `Math.round`, mulberry32 |
| `scripts/data/ref_data.gd` | loads `data/reference_tables.json` (MOB, TAME, MOUNT, WPN, STF, ITEMS, EQUIP, RARS, ATK, FB, QUESTS, RECIPES, PIECES, USE…) |
| `scripts/world/` | `terrain.gd` (H/ground/biome), `terrain_mesh.gd`, `collision.gd` (circles/boxes/surfaces), `worldgen.gd` (seeded world) |
| `scripts/sim/world.gd` | headless sim root: state, `sim(dt)` in reference order, actions |
| `scripts/sim/player_state.gd`, `player_sim.gd` | `P`, updatePlayer, jump/fly/dash/climb/swim, survival, damage/death/respawn |
| `scripts/sim/mobs.gd`, `combat.gd`, `pets.gd` | creatures/bosses/golems/spawning; hurt/kill/melee/orbs/loot/XP/quests; taming/pets/mounts |
| `scripts/sim/spells.gd` | SPELL/cast for the 6 elements, aiming, setEl |
| `scripts/sim/camps.gd`, `goblin_ai.gd` | goblin camps, alarm, gates, traps, tunnels, arrows; gobAI by role |
| `scripts/sim/interact.gd`, `crafting.gd`, `inventory_ops.gd` | findTarget/interact/gathering/resTick/chests/fires/NPC; RECIPES/craft/fuse; items/equipment/eat |
| `scripts/sim/building.gd` | PIECES, build mode, placement/removal, collision, serialize |
| `scripts/sim/save_game.gd`, `weather.gd`, `admin.gd` | save/load (mundo-save-v2 fields), day/night + weather, runCmd console |
| `scripts/net/net.gd`, `protocol.gd`, `coop.gd` | co-op: ENet transport, every reference message type, host-authoritative glue |
| `scripts/game/main.gd` + `scenes/main.tscn` | scene glue: input, camera (3p/1p), sky, sync of sim → nodes, saves, co-op |
| `scripts/game/creature_visual.gd`, `mob_models.gd` | GLB wolf/boar/alfa (reference pivots, animLegs); mobMesh port for every other kind |
| `scripts/game/wolf_look.gd`, `assets/shaders/wolf_fur*` | "Arctic Blood Wolf" look (not in the reference, user request): white fur shader, blood, scars, fur shells |
| `scripts/game/hero_visual.gd`, `hero_model.gd` | mkHero/animHero port (body, coat, cape, hair, every weapon/staff, all poses) |
| `scripts/game/world_props.gd`, `camp_visual.gd`, `build_visual.gd` | static world (trees/rocks/bushes/cacti/plaza/ruins/village/lairs/flowers/grass/ore sparkles), camps, built pieces + ghost |
| `scripts/game/fx_root.gd`, `fx_*.gd` | particles, spell visuals, combat effects, orbs/arrows, sky shader, stars, clouds, water |
| `scripts/game/ui_root.gd`, `hud.gd`, `ui_inv.gd`, `ui_kit.gd` | HUD, inventory/crafting/pets/building tabs, quest dialog, admin console, start/pause card, co-op room line |
| `tests/` | `run_all.gd` runner, `harness.gd`, `compile_all.gd`, `bench_terrain.gd`, and one `test_*.gd` per system (listed in `run_all.gd`) |

## Status per system

Column (c): **headless-verified** = a headless test drove the logic and asserted results against values or
strings from the reference. Headless runs cannot verify rendering, shaders, input feel or visuals. On screen,
the user has opened the game once (before the models/UI/effects landed): it boots on an RTX 5060 Ti
(Compatibility), the world, wolf and boar render; at that time the other models were placeholders. Nothing
after that has been seen on screen, and no full play session has been done.

Last full run (2026-12-05): `timeout 900 ./godot-check --script res://tests/run_all.gd` → exit 0,
`TOTAL passed 4317 failed 0`, `RESULT: PASS` (parity 1968, tame_ride 51, scene 50, worldgen 148, spells 262,
wolf_look 65, camps 181, interact 146, crafting 52, building 126, inventory 127, save 108, weather 66,
admin 160, models 268, ui 132, net 200, fx 207). `./godot-check --script res://tests/compile_all.gd` →
`compiled 66 scripts, 0 failed`. `./godot-check --quit-after 600` → exit 0, no errors, no leaks.
`./godot-check --editor --import --quit` → exit 0.

| System | (a) Files | (b) Tests that passed | (c) Gameplay verified / how | Remaining |
|---|---|---|---|---|
| Project boot | `project.godot`, `scenes/main.tscn`, `main.gd` | import + `--quit-after` clean; `test_scene.gd` instantiates the scene | User launched it once on a GPU: boots, renders (early build) | Look at the current build |
| Terrain height / biomes | `terrain.gd`, `jsmath.gd` | `test_parity.gd`: 73 samples + noise, max \|ΔH\| 1e-14 | Values exact; seen once on screen (early build) | — |
| Terrain mesh / colours | `terrain_mesh.gd` | `test_scene.gd`: 257² vertices, vertex y = H | Seen once. Central-difference normals; detail-noise shader not ported; culling disabled | Detail shader |
| World generation | `worldgen.gd`, `extract_world.mjs` | `test_worldgen.gd` (148) vs the reference's own output incl. the `rnd` stream position after generation | Data exact | — |
| Player movement / survival | `player_state.gd`, `player_sim.gd` | `test_movement.gd` (152): walk/run/stamina, jump/coyote/double jump, fly + mana, swim, climb, dash, food/water/regen, death/respawn, armour; `test_tame_ride.gd` mounted | Headless-verified. First-person facing fixed (face = yaw, mundo.html 1990) | Touch controls not ported |
| Camera | `main.gd` (updateCam 3p + 1p, V) | `test_scene.gd` plus `test_player_gait.gd` / `test_elf_skin.gd`: 1p states, head culled during movement | 1p appearance not captured | Visual check |
| Melee combat | `combat.gd` | `test_parity.gd` melee params (60 rows); `test_tame_ride.gd` kills | Hit logic verified; slash visuals in `fx_root` (not seen) | — |
| Spells / magic / fusion (**new rules, not the reference**: 8 elements × bola/poderoso/ulti + shields) | `magic_data.gd`, `spells.gd`, `crafting.gd` (fuse), `fx_spells.gd`; hooks in `player_state.gd` (`chan`, `shield`, `cd` per tier), `player_sim.gd` (half speed while charging, shield absorb, hit interrupts), `world.gd` (plist: shadow shield hides), `combat.gd` (melee reveals), `pvp.gd` (generic `_bl` blasts), `coop.gd`/`protocol.gd` (`tr` in `cast`), `hud.gd` (8 slots), `inventory_ops.gd` (spell line), `main.gd` (R ulti, F shield, Y eat, 1-8) | `test_spells.gd` (224): costs (10 bolas / 3 poderosos / ulti takes all, needs 100), charge 3/10/2 s, half speed, interrupt + half refund, every bola status, the 8 poderosos, the 8 ultis, the 8 shields (absorb, break, 15 s, each effect), net `tr`; `test_fx.gd` visuals of 8×3 spells + shield bubble + charge circle; `test_pvp.gd`; `test_crafting.gd` fusion | Not seen. Fusion aura (`fx_root.gd`, `test_fx2.gd`) | Balance by play; remote players' shields and charge circles are not drawn (not sent) |
| Creature stats / AI | `mobs.gd` | `test_parity.gd` 378 stat rows; `test_ai.gd` (360): sight ranges, chase, melee, deer flee, espectro orbs/fade, wander draw by draw, pushes, despawn/cap, ~1,800 spawn rolls | Headless-verified | Pet follow/fight not asserted |
| Bosses / golems | `mobs.gd`, `worldgen.gd` | `test_worldgen.gd` lairs/golems; admin `/spawn` boss in `test_admin.gd` | `test_ai.gd`: Alfa charge/howls, Titán slam/volley, Wyvern volley/dive, leash/regen/reset, golem knockback/respawn | Co-op boss HP scaling not asserted |
| Goblins / camps | `camps.gd`, `goblin_ai.gd`, `camp_visual.gd` | `test_camps.gd` (181); `test_fx.gd` stakes/door/torches/traps | Not seen. Not asserted: perched archers, shaman orbs, hurt → alarm +8 | — |
| Taming / pets / mounts | `pets.gd` | `test_parity.gd` thresholds; `test_tame_ride.gd` full loop lobo + jabalí; `test_net.gd` co-op taming/riding | Loop verified; riding feel not seen | — |
| Doma universal / caballería | `data/animal_taming.gd`, `pets.gd`, `horse_riders.gd`; hooks in `world.gd`, `mobs.gd` | `test_animal_taming.gd` (72): fauna, forced tame roll, mount, three patrol races, attack warning/cooldown and horse death | Headless verified; visual captures in `review/` | Review rider poses in game |
| Wolf/boar models | `creature_visual.gd`, `wolf_look.gd`, `assets/shaders/wolf_fur*.gdshader*`, `assets/open-world-wildlife.glb` | `test_scene.gd`: both kinds bind GLB pivots (4 legs in reference order RearL/FrontL/RearR/FrontR, head, jaw child of head, torso, tail); bite opens jaw; legs swing. `test_wolf_look.gd` (65): wolf reskinned (8 parts + 8 fur shells), eyes/teeth/nose/tongue ids, wolf-space UVs, wounds = 1 − hp/max, hit flash, shared meshes / per-wolf materials | Wolf rendered offscreen on the GPU (Compatibility, RTX 5060 Ti) from 6 angles and checked by eye: white fur, blood on chest/muzzle/paws, X scars on shoulders, claw rakes on haunches, snout gash. Not played | **Deviation by request**: the reference paints the wolf with the GLB vertex colours; here it is the Arctic Blood Wolf (user's reference card). Euler order of head (x+y) may differ slightly from three.js XYZ |
| Lobo Alfa model | `creature_visual.gd` (`_alfa_extras`) | `test_wolf_look.gd`: 2.6× body group, 5 ice spines, glow, glowing eyes, body tilts to .22 on attack, jaw/legs animate | Rendered offscreen once | Reference builds the alfa from primitives; here it is the GLB wolf at the same 2.6× with icy fur (deviation) |
| Other creature models | `mob_models.gd`, `creature_visual.gd` | `test_models.gd` (268): every KINDS entry builds with its pivots/parts/sizes, animations move pivots | Not seen (headless) | Visual check |
| Hero model / animation | `hero_model.gd`, `hero_visual.gd` | `test_models.gd`: every weapon/staff, all poses move limbs; `test_player_gait.gd`: gait cadence / head culling | Side render `review/player-gait.png`: walk, run, sprint and turn. Cape back-face lighting unverified | Gameplay check |
| Gathering / eating / chests / fires | `interact.gd`, `inventory_ops.gd` | `test_interact.gd` (146): trees/rocks/ores/bushes/cacti/water/chests/fires/tunnels, respawn 180/240/120 s | Not played | — |
| Crafting / forge / arcane table | `crafting.gd` | `test_crafting.gd` (52) | Not played | — |
| Building | `building.gd`, `build_visual.gd` | `test_building.gd` (126); `test_scene.gd` piece node + ghost | Not seen. Wood/stone canvas textures → flat colours | — |
| Inventory / gear | `inventory_ops.gd`, `ui_inv.gd` | `test_inventory.gd` (127); `test_ui.gd` equip through the panel | Not seen | — |
| Quests / NPC | `combat.gd` (quests), `interact.gd` (NPC), `ui_root.gd` (dialog) | `test_interact.gd` accept/progress/turn-in; `test_ui.gd` dialog | Maestra Ilia has her own model (`mage_model.gd`, `test_fx2.gd`); not seen | — |
| Saves | `save_game.gd`, `main.gd` | `test_save.gd` (108): round trip of every field + load clamps | Not tried with a real save on disk | — |
| Day / night / weather / sky | `weather.gd`, `fx_sky.gd`, `main.gd` | `test_weather.gd` (66); `test_fx.gd` sky/water installed | Not seen; shaders never compiled by a GPU here | Visual check |
| HUD / menus | `ui_root.gd`, `hud.gd`, `ui_inv.gd`, `ui_kit.gd` | `test_ui.gd` (132) | Not seen; layout unverified | Touch UI |
| Admin console | `admin.gd`, `ui_root.gd` | `test_admin.gd` (160) | Not seen | — |
| Skill tree (not in the original reference; mundo.html SK) | `skills.gd`; hooks in `player_state.gd`, `player_sim.gd`, `combat.gd`, `spells.gd`, `goblin_ai.gd`, `interact.gd`, `save_game.gd`, `admin.gd`, `ui_inv.gd`, `ui_root.gd` (K) | `test_skills.gd` (49): points, branch requirement, rank cap, every formula, regen, save clamps, `/skills`, K + tab buttons | Not seen | — |
| Atributos y clases (diseño del dueño, no está en la referencia) | `attributes.gd`; ganchos en `player_state.gd` (mhp, mmp, mst, spd_mul, max_pets), `player_sim.gd` (estamina), `combat.gd`, `spells.gd`, `pets.gd`, `save_game.gd`, `hud.gd`, `admin.gd`, `ui_inv.gd` (pestaña «Atributos»), `ui_root.gd` (L) | `test_attributes.gd` (78): puntos, clase definitiva, cada fórmula, carga, doma, guardado, L + botones | No visto | La clase del domador no viaja por red: las mascotas que doma un invitado no reciben el +25 % de vida |
| Volar solo con Botas de levitación o Hechizo de vuelo; salto guardado (petición del dueño, no está en la referencia) | `flight.gd` (nuevo: objetos, recetas en la mesa arcana, hechizo de 90 s sin maná, caída lenta al perder el vuelo en el aire); `player_sim.gd` (`set_fly` y el triple salto lo piden; `JUMP_BUF` 0,15 s); textos de ayuda en `ui_root.gd` y `main_menu.gd` | `test_physics.gd` (`_flight_rules`, `_jump_buffer`); `test_movement.gd` y `test_freerun.gd` equipan las botas | Pruebas sin ventana | `P.fly` puesto a mano (admin, red) no se corta; el tiempo del hechizo no se guarda |
| Grimorio: hechizos con tomos, báculos por rareza con núcleos de elemento (petición del dueño, no está en la referencia) | `grimoire.gd` (nuevo: 32 tomos, 8 núcleos, esencias de viento, tierra y luz, Báculo de glicinia épico y del abismo mítico, huecos 1-4 por rareza, botín con generador propio); `spells.gd` (`why_not` al lanzar, `cycle_el`); `inventory_ops.gd` (Aprender / Engarzar); `save_game.gd` (`spl`, `nuc`); `/unlockall` lo desbloquea todo; gemas de los núcleos en `hero_model.gd` | `test_grimoire.gd`; `test_spells.gd` desbloquea todo | Pruebas sin ventana | La barra de los 8 elementos del HUD aún no marca los que faltan; los invitados ven el báculo sin gemas |
| Envainar con Z y cinemáticas de combate (petición del dueño, no está en la referencia) | `sheath.gd` (nuevo: `P.armed` arma en la mano, `P.sheath` báculo a la espalda, gesto del brazo); `game/combat_cine.gd` (nuevo: remate a cámara lenta, jefe con giro de cámara y bandas de cine, golpe de zoom, cámara de ulti; sin cámara lenta en cooperativo); ganchos en `main.gd` y `combat.gd` (`kill_cam`) | `test_grimoire.gd` (`_sheath`, `_cine`) | Pruebas sin ventana; falta verlo jugando | Sin sonido propio de envainar (sfx.gd es de Flinton) |
| Física de todo (petición del dueño, no está en la referencia): cimas de rocas y postes donde ponerse de pie, escalón de 0,35 m, daño por caída, vadeo, botín con física, muerte ragdoll, borlas con muelle, pelo y ropa del VRM | `collision.gd` (`top_at`, `stand_at`: solo jugador y objetos; `ground_at` no cambia), `player_sim.gd` (`STEP`, `fall_damage`, `wade_mul`), `physics_props.gd` (nuevo: botín salta, rebota, choca, rueda y flota; impulso por id, sin `w.rnd`), `combat.gd` (`drop_loot`/`update_loot`, `o.dk` = golpe mortal), `game/ragdoll.gd` (nuevo, solo visual; ganchos en `main.gd` `_to_corpse`/`_sync_corpses`), `game/spring_chain.gd` (nuevo: péndulo con muelle), `weapon_look.gd` (`_hang_tassel`), `hero_vrm.gd` (`tune_springs`: pelo menos frenado, faldones con freno y cápsulas en caderas y piernas) | `test_physics.gd` (58); `test_movement.gd`: la caída de 60 m ahora mata | Pruebas sin ventana; falta verlo jugando (ragdoll, borlas, pelo) y en cooperativo | Los invitados ven el botín ya posado (el anfitrión no envía el vuelo); el ragdoll del invitado sale lejos del jugador, no del golpe |
| Armas por rareza (diseño del dueño, no está en la referencia): 6 rarezas (Normal, Poco común, Raro, Épico, Legendario, Mítico) × 6 armas básicas | `weapon_tiers.gd` (ref_data.gd instala ITEMS/WPN/EQUIP/RECIPES `<base>_r1..r5`), `weapon_look.gd` (modelos `assets/armas/*.glb` hechos con `tools/blender/armas.py`, partículas); ganchos en `inventory_ops.gd` (rar 0..5), `combat.gd` (botín con generador propio), `civs.gd` (precio), `ui_inv.gd` (pestaña «Mejorar armas»), `ui_kit.gd` (colores e iconos), `hero_model.gd` (`w_mesh` carga el .glb) | `test_weapon_tiers.gd` (600): tablas, daño creciente, 24 recetas de mejora, botín (jefes ≥ épica, comunes ≤ rara, no mueve `w.r()`), precios, modelos | Visto en capturas (`tools/shot.gd` vistas `armas_<base>`, `arma_mano_<id>`); no probado en cooperativo con dos jugadores | Las armas en mano con el VRM se ven pequeñas |
| Neutral markets + trade (not in the original reference; mundo.html MARKETS/VAL/trade) | `civs.gd`, `civ_data.gd` (ref_data.gd installs `moneda`), `market_visual.gd`; hooks in `player_sim.gd` (no damage), `mobs.gd` (no target / no spawn / pushed out), `orcs.gd`, `building.gd`, `interact.gd` (E → trade, chest coins), `combat.gd` (coin drops), `admin.gd` (`/coins`, `/teleport mercado`), `hud.gd` (place name), `ui_inv.gd` (tab «Comercio»), `main.gd` | `test_civ_markets.gd`: markets, safe zone, buy/sell/prices, deterministic daily stock rotation, panel labels, coin drops, admin | Not seen. Market visual is primitives; merchants are simple figures | Race settlements: sites are reserved (`civ_terr`), not built or populated yet |
| Effects / particles | `fx_*.gd` | `test_fx.gd` (207), incl. "no `w.rnd` draws"; `test_fx2.gd` (95): hit bursts, fusion burst/chain, aura, tree wind, ACES + glow + grade | Not seen; wind shader not yet compiled on a GPU | Env map, grade vignette |
| Multiplayer / co-op | `net.gd`, `protocol.gd`, `coop.gd`, hooks in sim + `main.gd`/`ui_root.gd` | `test_net.gd` (200) over real ENet on 127.0.0.1: handshake, world state, ents snapshot, client hits, pets, builds, bfx, disconnects, room full | Never run between two machines; no latency/loss test | LAN/Internet test by the user; NAT traversal not provided |

## Ejércitos humanos y tribus dispersas

- El Salón de la Colina sirve de base humana; sus huestes usan soldados, arqueros y al caballero como capitán.
- Cada campaña reúne su columna 18 s, marcha en formación y limita a 24 tropas físicas por bando; lejos del jugador sigue en modo abstracto.
- Al perder la fortaleza, la raza forma una banda móvil que gana fuerza con caza y saqueo abstractos y prepara la reconquista tras 600 s.
- La guerra sigue siendo anfitrión-autoritativa; las tribus se guardan en `rw` y las tropas cercanas usan el sync normal de entidades.
## Diplomacia, corrupción y jinetes de la Torre (2026-12-09)

- `diplomacy.gd` ofrece relaciones, emisarios visibles, tregua, paz, alianza y purga; `/diplomacia` muestra el estado y los pactos se guardan y sincronizan.
- `race_wars.gd` consulta los pactos antes de combatir y expone `dip_slaves`, `dip_freed`, `dip_help`, `dip_gift` y `dip_break` para los sistemas de guerra y cautivos.
- `corruption.gd` hace que la Torre intente tratos con humanos y elfos; los grupos convertidos llevan tinte oscuro, ojos rojos y una marca, y pueden ser purificados.
- `shadow_wyverns.gd` monta jinetes espectrales en wyverns grises, los hace patrullar y asaltar con aviso y enfriamiento; los jinetes caen si la montura muere o queda muy herida. Pruebas específicas: `run_diplomacy_only.gd`.

## Repaso de luz y color (2026-12-10)

- Sobre el parche gráfico de DeepSeek: noche azul legible (ambiente, luna, niebla), ocaso con relleno malva, niebla por bioma, sombras suaves, gradación suave y agua con fresnel/espuma/apagado nocturno.
- Follaje y hierba con color en sombra, tono por árbol y manchas de pradera (`world_props.gd`); `toon_kit.gd` no se toca (su `light()` está copiada también en `wolf_look`, `world_props` y `terrain_mesh`: propuesta de unificarla).
- Prueba: `test_gfx_pass.gd`. Capturas: `tools/shot_gfx.gd` → `review/{antes,deepseek,final}_*.png`, `review/comparacion.png`.

## Decisions

- **Determinism / RNG**: one `World.rnd` stream (seed 20261204), as in the reference. World generation replays
  all 179,189 top-level draws (including visual-only ones), so after generation the stream is at the browser's
  position (asserted). During play the reference also spends `rnd` on particles, which the port does not, so
  gameplay sequences cannot match the browser; tests assert rules and values. The visual layer never draws
  from `w.rnd` (asserted in `test_fx.gd`); weather uses its own RNG (the reference uses `Math.random`).
- **Entities** are Dictionaries mirroring the JS objects; ids are counters (`e1`…) for deterministic tests.
- **Threading**: terrain mesh and world generation run on `WorkerThreadPool`; scripts and the `World` object are
  created on the main thread (a GDScript loaded from a worker leaked one object at exit in 4.7.2 headless).
- **Co-op transport**: PeerJS/WebRTC is replaced by Godot `ENetMultiplayerPeer`, host-authoritative, with the
  reference's message set and payloads (`var_to_bytes` Dictionaries; `st`/`ents` unreliable-ordered on channel 1,
  the rest reliable on channel 0). Room code = host `IP:puerto` (default 24680), max 4 players. No relay/NAT
  traversal: Internet play needs port forwarding or a VPN/LAN. Proposed by Claude; the user asked to keep
  migrating without objecting, so it was implemented — easy to swap (only `net.gd` knows ENet).
- **Wolf look**: by user request the wolf uses the "Arctic Blood Wolf" look instead of the GLB vertex colours.

## Criaturas más listas

- Araña: se retira herida o tras fallar el salto, vuelve a cobertura, flanquea en grupo y ralentiza con una telaraña avisada y limitada por enfriamiento.
- Escorpión: conserva la emboscada, rodea al objetivo, aguijonea durante su ataque/recuperación y retrocede; el Dragón Negro prioriza daño reciente y busca suelo llano.

### Doma universal y patrullas montadas
- La fauna animal que no es jefe ni raza acepta doma con comida; dificultad y nivel cambian la probabilidad, y la habilidad «Doma» y la clase Domador la aumentan.
- Las especies de tamaño suficiente reciben datos de montura sin mover el índice de red `KINDS`.
- Hombres y elfos patrullan a caballo; los elfos oscuros patrullan en corceles sombríos.
- Las cargas tienen aviso visible, tiempo de preparación y enfriamiento; el jinete cae cuando pierde su montura.
- Verificado: `compile_all.gd` (300 scripts), `test_mob_brains.gd` (9), `test_creatures.gd` (120), `test_ai.gd` (372), `test_spells.gd` (224) y `test_projectiles.gd` (145) pasan.
- La prueba ENet (`test_net.gd`) no pudo abrir el socket local en este entorno; el canal de telaraña usa el efecto cooperativo existente con radio y duración acotados.

### Territorio, represalia y hambre de los jefes alados

- Wyvern y Dragón Negro patrullan alrededor de sus guaridas y vuelven a casa al salir de su radio.
- Si reciben daño persiguen al atacante hasta una correa mayor; el recuerdo dura 45 s y los PNJ del mismo grupo racial también provocan represalia.
- El hambre sube con el tiempo; cazan fauna próxima, dan un aviso, matan una presa y comen 18 s en el suelo, vulnerables.
- La pose de mordisco se replica por `ents`. Pruebas: `test_flyer_brains.gd`, `test_flyer_roam.gd` y `test_mob_brains.gd`.
## Primera persona y zancada del jugador

- Primera persona oculta cara, cabeza, pelo y yelmo del héroe y del aspecto de elfo, sin perder los brazos y el arma visibles.
- El héroe conserva fase de zancada según la distancia; el elfo mezcla clips al cambiar de ritmo y escala la reproducción para acompasar velocidades de andar, carrera y sprint.
- El elfo inclina el tronco al acelerar y girar; `test_player_gait.gd` y `test_elf_skin.gd` comprueban ocultado, cadencia y transiciones. Captura lateral: `review/player-gait.png`.

## Change log

- Planta 1: los troncos visibles y una selección de rocas de pedrera y orilla son sólidos en la colisión del mundo. Las piedras pequeñas instanciadas ruedan y rebotan al pisarlas o patearlas. `--solidez-base` recupera la comparación anterior. Prueba específica en `tests/solidity_valley.gd`.
- 2026-12-09 Claude: cuerno del jugador (tecla 9, `scripts/sim/player_horn.gd`, `tests/test_player_horn.gd`): cuerno de
  plata con el elfo, cuerno de los hombres con el héroe; llama a mascotas y hombres, asusta a los enemigos débiles,
  alarma a los campamentos; mensaje `phorn` en `coop.gd`. Cuernos nuevos de ElevenLabs para elfos y hombres (CREDITS_AUDIO.md).


- 2026-12-09 Claude (integración de modelos nuevos): entran al juego los modelos terminados que faltaban.
  Gólem v2 (`assets/golem/golem.glb`, `scripts/game/golem_rig.gd`) para el gólem de práctica (`golem`: golpe,
  muerte, reaparición con `spawn`, color del elemento) y el Titán (`titan`: anda, `slam` sincronizado con el aviso,
  `punch` al lanzar la volea, `roar` a media vida). Oso nuevo (`assets/oso_nuevo/oso.glb`, `bear_rig.gd`; el viejo
  vuelve con `BearRig.off`). Caballero humano (`assets/caballero/`, `knight_rig.gd`, kind nuevo `caballero_colina`
  al final de `KINDS` en `knight_kinds.gd`): capitán de la guardia en el puesto 2 del Salón de la Colina
  (`town_folk.gd`), solo pelea si le atacan. Dragón v5 pasa al Dragón Negro (`dragon_rig.gd`, chorro nuevo
  `assets/dragon_anim/flame_thrower.gd`, aliento sostenido mientras escupe, rugido a media vida; `wild_fx.gd`
  deja de pintar su cono con `glb_flame`); el Wyvern de Tormenta lleva el wyvern gris sin silla ×1.3
  (`storm_wyvern_rig.gd`). Consola: `/spawn caballero`; F8 los muestra (el gólem de práctica no es criatura de `MOB`: se ve en sus sitios de siempre). Rigs con meta
  "dragon_glb" + "rig" (como el zorro). Pruebas: `tests/run_integracion.gd`.

- 2026-12-08: market merchants keep their generated base stock and rotate 2–4 race-themed items by in-game day and merchant. A stable hash selects extras without world RNG or save/network fields; day 0 remains unchanged. Trade cards mark rotating items as «Hoy».

- 2026-12-05 Claude: took over from the stopped Qwen4 and Opus runs. Fixed `terrain.gd` (did not
  compile: `hash()` clashes with the GDScript built-in → `hash_ij`). Extended `tools/extract_reference.mjs`
  (FB, maxPets/MMP/lvMul, meleeHit params, pet damage, taming thresholds; mulberry fixtures as exact u32
  because Godot's JSON parser is not bit-exact). Added project, sim, scene, visuals and tests listed above.
- 2026-12-05 Claude: world generation (`worldgen.gd`, `tools/extract_world.mjs`, `test_worldgen.gd`), golems,
  threaded generation in the scene + `world_props.gd`, keys 1-6/Q/X. Helper agent (Claude subagent) wrote
  `spells.gd` + `test_spells.gd`; reviewed and wired into `run_all.gd` here.
- 2026-12-05 Claude: helper agent (Claude subagent) wrote `camps.gd`, `goblin_ai.gd` (replacing the placeholder)
  and `test_camps.gd`; wired into `world.gd` (`arrows`, `camp_vis`, `update_arrows` every frame) and `run_all.gd`
  here. Kept reference quirk: the king's guards spawn at king level −6 (`{lvl:o.lvl-6}`, mundo.html 1201).
- 2026-12-05 Claude (wolf session): Arctic Blood Wolf look for `lobo` (`wolf_look.gd`, `assets/shaders/wolf_fur.gdshaderinc`,
  `wolf_fur.gdshader`, `wolf_fur_shell.gdshader`), Lobo Alfa on the GLB wolf (`creature_visual.gd`), `tests/test_wolf_look.gd`
  (added to `run_all.gd`). Full run: `TOTAL passed 2716 failed 0`, `RESULT: PASS`.
- 2026-12-05 Claude: second integration round. Helper agents (Claude subagents) wrote, each in its own files:
  `interact.gd`/`crafting.gd` (+tests), `building.gd`/`inventory_ops.gd` (+tests), `save_game.gd`/`weather.gd`/
  `admin.gd` (+tests), `mob_models.gd`/`hero_model.gd`/`hero_visual.gd` (+`test_models.gd`), `ui_root.gd`/`hud.gd`/
  `ui_inv.gd`/`ui_kit.gd` (+`test_ui.gd`), `fx_*.gd`/`camp_visual.gd`/`world_props.gd` (+`test_fx.gd`),
  `net/*.gd` (+`test_net.gd`). Integrated here: all sim hooks (world/combat/mobs/pets/camps/spells/save/admin
  co-op guards), `main.gd` wiring (UI, effects, saves, weather lighting/fog/rain, build mode input + ghost,
  co-op room + remote heroes, first-person camera V), `build_visual.gd`, start-card co-op controls. Polish:
  one item-use implementation (interact.gd delegates to inventory_ops.gd), water shader int literals → floats
  (Godot shaders reject `vec2(1, 0)`), co-op test made level-up-proof. Full run `TOTAL passed 4317 failed 0`.
- 2026-12-05 Claude (bear session): `oso` now uses its own GLB, `assets/oso-bear.glb` (user request, built in
  Blender from the user's concept card: pale grey shaggy bear, crimson claw scars, snarl; same pivot names as the
  wildlife GLB, baked fur albedo + normal). `creature_visual.gd`: loads the bear GLB for `oso`, one duplicated
  material per mesh surface (flash stays per bear), jaw rests in a snarl, `BEAR_RIDE` + `mount_fit()` (seat 1.65,
  back .25: the GLB bear is ~0.6 m taller than the reference's sphere bear). Small edits in files of the main
  session: `main.gd` (2 lines read `CreatureVisual.mount_fit` instead of `Ref.mount` for the rider seat) and
  `hero_model.gd` (leg spread 1.0 when riding `oso`). New `tests/test_bear.gd` (26), added to `run_all.gd`.
  Full run `TOTAL passed 4353 failed 0`; 600-frame boot clean; spawn → tame → ride checked headless. Not seen
  in a window.
- 2026-12-05 Claude: user report "the boar appears white, no colour" + "enemy health bars didn't appear".
  Boar: the wildlife GLB keeps the fur colour in COLOR_0 (mundo.html wildlifeMesh) and Godot's glTF import
  leaves `vertex_color_use_as_albedo` off → `creature_visual.gd` turns it on for the wildlife GLB (values are
  linear, like three's vertexColors; bear GLB untouched). New check in `test_models.gd` (boar_colour).
  Health bars: `mob_overlay.gd` landed after the user's last run; bars show only for 5 s after a hit and below
  full HP, as in the reference. Integrated the visual-polish helper (`mage_model.gd`, wind, ACES/glow/grade,
  aura, hit/fusion/chain bursts; `test_fx2.gd` 95 added to `run_all.gd`). First copy pushed to the shared repo
  as `godot/` (portable `godot-check`, README in Spanish). Neither fix seen on screen yet.
- 2026-12-05 Claude: integrated the movement/AI helper: `test_movement.gd` (152) and `test_ai.gd` (360) in
  `run_all.gd`; one fix in `player_sim.gd` (first-person facing follows the camera yaw, mundo.html 1990).
  Known: `_last_space` (double-tap) is a static var shared by all Worlds; double tap uses game time.
  Full run `TOTAL passed 4962 failed 0`, pushed to `godot/`.
- 2026-12-05 Claude (razas/territorios session): skill tree from the browser version (`site/mundo.html` SK) ported:
  `scripts/sim/skills.gd` (3 branches × 5 skills, ranks 0-5, 1 point per level, free reset), effects read with`n  `P.skv(k)`, `P.sk` saved as `sk` (sanitized, reset if it spends more points than levels), `/skills max|reset`,
  inventory tab «Habilidades» + key K. `rec` only draws `w.rnd` when it has ranks, so existing sequences are
  unchanged. New `tests/test_skills.gd` (49) in `run_all.gd`.
- 2026-12-05 Claude (razas/territorios session): neutral markets and trade from the browser version: `civs.gd`
  generates, after worldgen and the castle (landmarks.gd), with its own `mulberry(31337)` like the browser, the 4 race
  territory sites (data only for now) and the 2 markets (Bazar de los Cuatro Caminos, Mercado del Paso), avoiding
  the castle too. Gold coins (`moneda`, installed at runtime by `scripts/data/civ_data.gd` so the generated JSON is
  untouched): goblin/orc drops with their own RNG, chests, `/coins`. Buy at VAL, sell at 40 %. `test_civ_markets.gd` (130; renamed from test_civs.gd in the v0.1.6 merge).
  `civs.generate` takes ~3 s on the loading worker thread.
- 2026-12-05 Claude (v0.1.6): auto-update (`scripts/boot/boot.gd` + `scenes/boot.tscn` main scene; `update_check.gd`
  downloads the release asset `ArenaElemental-update-<engine>.pck` into `user://update`, boot.gd loads it on the
  next start when it is newer and for the same engine, crash guard `user://update/booting` cleared by
  `UpdateCheck.mark_boot_ok()`; `tests/test_autoupdate.gd`). Races/markets from `mundo_razas_wip.html` (helper
  agents: `civs_gen.gd`, `markets.gd`, `ui_market.gd`, civ kinds in KINDS, elf/dark-elf/dwarf/orc visuals,
  capitals Torre Oscura / Salón de la Colina / Aguja de las Sombras; the White City has no site yet; markets are
  not drawn in the world yet; `tests/test_civs.gd`, `tests/test_civ_visuals.gd`). Orc and big-orc glTFs refreshed
  from the user's latest models (big orc also used by race warriors). Deer GLB (`assets/ciervo-deer.glb`, same
  pivots, `CreatureVisual.deer_glb`). Castle guardians «Caballero espectral» (`castle_guard.gd`, kind appended to
  KINDS, look of the Oathless wraith in `mob_models.gd`, duel guard; `tests/test_castle_guard.gd`). No floating
  names over landmarks. Sword on the mouse (`main.gd`: click light, hold ≥ .35 s heavy on release, right button
  held = guard, middle = kick; staff keeps the reference mapping) + controls in the menu and a start tip. Main
  menu redesign (helper agent, `main_menu.gd`). Teammate's skill tree merged from the repo. Not seen on screen.
  Merge with the teammate's markets (repo commits c30b1c9..030a91d, done in parallel): the world's settlements AND
  markets are generated by `civs_gen.gd` (same `mulberry(31337)` stream as the browser, settlements with their
  inhabitants); the teammate's `civs.gd` provides everything else for the markets (safe zone, merchants, «Comercio»
  inventory tab, coin drops, place names) and `market_visual.gd` draws them; `Civs.generate` is kept (and tested) but
  not called in the game. The helper's market window (`ui_market.gd`) was dropped; `markets.gd` (its buy/sell helpers)
  stays for its tests only — follow-up: one price table.
- 2026-12-09 Claude: la Torre Oscura (modelo, zona sombría, interior y guardianes) se eliminó; lo que sigue sobre ella es historial. La ciudad de la colina tiene ahora una ladera transitable (`landmarks.gd` `make_skirt`).
- 2026-12-05 Claude (tower session): user request "remove castell, only keep one tower, on a dark biome, with an
  interior" (+ later: keep the hill town, populated and walkable). Removed the Castell de Sant Ferran (code, HUD
  name, `assets/sant_ferran/`, its OpenStreetMap credit in `main_menu.gd`) and the capitals Ciudad Blanca and Aguja
  de las Sombras (`assets/capitals/ciudad_blanca.*`). `landmarks.gd` rewritten: places (after `civs_gen.gd`, no
  `w.rnd` draws) the **Torre Oscura** (≥ 200 m from the plaza, clear of every POI, front on a quarter turn) and the
  **Salón de la Colina** (next to the dwarf settlement, outside the dark zone). The map has no 100 m spot flatter
  than ~20 m, so landmarks sit on the highest ground with a crag foundation drawn under the low side and an apron
  ramp down to the terrain. Walkability comes from `tools/bake_landmark_walk.py` → `data/landmark_walk.json`
  (floor/occupancy raster of each glTF: collision surface + wall circles on its edges; door and watchtower passage
  cut out of the model and the bake; added to the export include filters). **Tierras Sombrías**: 105 m dark zone
  round the tower as an overlay (Terrain.height/biome untouched): ash vertex tint of the terrain mesh
  (`TerrainMesh.tint_zones`, grass disappears with it), charred trees/bushes (`WorldProps.charred`), darker fog/sun/
  ambient while inside (`main.gd _dark_mood`), HUD place name. **Interior** (`tower_interior.gd` data +
  `landmark_visual.gd` drawing): door into a 23 m hall on the plinth, spiral ramp along the walls (3 turns, 8.7 m
  each) to floors 1-2 and the top floor with the tower chest, rail, pillars, throne, torches with lights; the glTF
  keep and watchtowers hide while the player is inside. Guardians re-targeted (`castle_guard.gd` →
  `tower_guard.gd`: 2 on the apron, 2 in the courtyard, 4 in the hall). Townsfolk (`town_folk.gd`): 10 peaceful
  dwarves (enano_* kinds) walking the town's streets, not hurt, not counted in the spawn caps. Tests:
  `test_landmarks.gd` rewritten (placement, zone, player_sim walks apron → door → hall → ramp → top floor and gate →
  great hall, walls, visual), `test_tower_guard.gd` (replaces `test_castle_guard.gd`), new `test_town_folk.gd`,
  updated `test_civs.gd`, `test_civ_markets.gd`, `test_civ_visuals.gd`, `test_menu.gd` (float32 tolerance in the market push-out check). Full run `TOTAL passed 6712 failed 0`. Not seen on screen.
- 2026-12-05 Claude (sesión del dueño del repositorio): magia nueva por petición del dueño (sus normas, no la referencia).
  `scripts/data/magic_data.gd`: 8 elementos (fuego, rayo, hielo, veneno, oscuridad, viento, tierra, luz; teclas 1-8,
  sale el agua y el aire pasa a viento) y para cada uno: bola (clic, al momento, 10 de maná: 10 bolas con 100),
  ataque poderoso (clic derecho, carga 3 s, 33: 3 usos), ulti (R, carga 10 s, necesita 100 y te deja a 0) y escudo
  (F, carga 2 s, 20; absorbe daño 15 s y cada uno tiene su efecto: llamas, arcano, escarcha, naturaleza, sombra,
  viento, piedra, luz). Cargando andas a media velocidad; un golpe que te hace daño corta la carga y devuelve la
  mitad del maná. Comer pasa de R a Y. `spells.gd` reescrito: conserva aimPoint/handPos, la caída de hurtArea y las
  formas del dragón de fuego, los pinchos, el tornado y el rayo del cielo (ahora poderosos); el rayo ya no gasta
  `w.rnd` (patrón fijo). `Ref.t("KEYS")`/`SP` siguen en el JSON porque los gólems usan KEYS al generar el mundo.
  Red: `cast` lleva `tr` (tipo) además de `big`; pvp.gd usa los golpes que cada efecto apunta en `_bl`.
  `P.el` sigue siendo un índice (partidas viejas: el número se conserva, el elemento puede cambiar).
  `test_spells.gd` reescrito (224); `test_fx`, `test_pvp`, `test_ui`, `test_inventory` adaptados. No visto en pantalla.
- 2026-12-05 Claude (sesión del dueño del repositorio): atributos y clases por petición del dueño. `attributes.gd`:
  3 puntos por nivel, aparte del árbol de habilidades (vida +10, resistencia +10 de estamina máxima, maná +8,
  velocidad +2 %, peso +15 de carga máxima, daño cuerpo a cuerpo +3 %; tope 50 por atributo; reiniciar es gratis).
  Peso = capacidad de carga: cada objeto pesa y por encima del límite vas más lento (hasta el 40 %). Clase elegida
  una vez, definitiva (tecla L, pestaña «Atributos»; al empezar sin clase sale el aviso): mago +25 % magia, guerrero
  +25 % cuerpo a cuerpo, espadachín +12,5 % a las dos, domador doma al 50 % de vida, mascotas +25 % de vida y una
  más, asesino +25 % de velocidad. La estamina máxima ya no es fija (`P.mst()`). Se guardan `at` y `cls`
  (validados). Arreglado de paso el aviso de hambre que aún decía «[R] comer». `test_attributes.gd` (78).

- 2026-12-09 Claude (montar): el jinete se mueve con el lomo del caballo (`ride_motion.gd`, `rider_legs.gd` `_seat_body`; el elfo inclina el tronco según el aire y lleva las riendas), silla nueva cortada del pelaje (`horse_mesh.gd` `saddle_parts`), caballo más lento (6 / 15), cascos que no resbalan (`DUTY_MIN`), mano delantera más natural, y R a caballo: se encabrita, relincha y el elfo alza la espada (`main.gd` `_rear_horse`, solo local). El orco en el lobo aún no lee la marcha del lobo.
- 2026-12-09 Claude: todos los elfos en los modelos nuevos (`elf_rig.gd`): elfos de la luz = elfo guerrero, elfos oscuros = hechicera, en todos los roles (arquero con su arma en guardia al apuntar, no hay arco en `assets/`; mercader tranquilo con idle). Borrados `assets/elf_ai`, `assets/elf`, `assets/elf_vrm`, `elf_look.gd`, `elf_vrm.gd`, `elf_vrm_look.gd`, `tools/elf_ai`, el tinte de elfo oscuro, las orejas y `dress_civ` (copia en `~/models/backup/elfos_viejos_2026-12-09`). `elf_motion.gd` se queda: lo usan orcos y goblins. `test_elf_ai.gd` → `test_ual_foes.gd` (solo orcos y goblins); `test_elf_rig`, `test_civ_visuals` y `test_elf_gear` comprueban los roles nuevos.

- Elección de personaje (héroe o elfo): selector «Personaje» en la pantalla de inicio y en Opciones → Controles (`main_menu.gd` `sync_char`), guardado en `user://aspecto.cfg` y sincronizado con F6. Solo lo ve quien juega; los compañeros del cooperativo aún ven el héroe. `test_character_pick.gd`.

- 2026-12-09 Claude (rendimiento): medido con `tools/prof_frame.gd` fuera de pantalla (sway sin pantalla, 1280×720,
  sin vsync; `spot=…` acepta varios sitios separados por comas, `split` desglosa la GPU por hijo de `main`; sitios nuevos
  `aldea`, `muestra`, `muestra_atras`, `muestra_lejos` con F8). En la RTX 5060 Ti manda el script, no la GPU (~3 ms).
  Cambios: (1) `main.gd` `_anim_lod`: una criatura fuera del encuadre (esfera de `_vis_rad` contra los planos de la
  cámara) se posa cada `OFF_LOD` = 4 fotogramas, un jefe cada 2 (cada uno si echa fuego); mascotas, monturas y jinetes
  siempre. (2) `main.gd` `WARM_MODELS`: los modelos de criaturas se cargan en segundo plano al tener el mundo y
  `WARM_BUILD` construye una vez el Dragón Negro y el caballo; antes la primera aparición congelaba 0,3-1,1 s
  (elfo 0,95 s, hechicera 1,1 s, dragón 0,6 s). (3) `world_props.gd`: más allá de `TREE_MID` = 200 m los pinos y
  cipreses usan el segundo LOD del import. Fotograma medio (NVIDIA) antes → después: ciudad goblin 21,5 → 17,1 ms,
  orcos 15,7 → 13,8, fortaleza orca 19,6 → 16,7, elfos 23,5 → 21,6, aldea 12,2 → 9,8, muestra F8 18,9 → 14,9,
  F8 a la espalda 12,2 → 9,9; peor tirón del script 831 → 399 ms (orcos), 271 → 32 (goblins), 412 → 15 (wyvern).
  En la GPU integrada AMD no cambia (≈20-30 ms): allí pesan los árboles (~7 ms, 3,2 M triángulos) y las sombras del
  sol (~5,7 ms); bajarlas cambiaría la imagen (menos cortes de sombra o LOD de árbol más bajos exportados en Blender).
  Prueba nueva `test_perf_lod.gd` `_offscreen`; `tests/run_perf_only.gd`.

### Reacciones de razas y criaturas (2026-12-09)

- Patrullas hostiles: barrido por tick dentro de 60 m del jugador y LOD lejano fuera de ese radio. El daño provoca respuesta inmediata del objetivo y su grupo; las presas huyen y las mascotas con orden pasiva no contraatacan.
- Tabla simétrica de `race_wars.gd`: goblin → orco, elfo, enano, colina; orco → goblin, elfo, enano, colina; elfo → goblin, orco, elfo oscuro; elfo oscuro → elfo, enano, colina; enano → goblin, orco, elfo oscuro; colina → goblin, orco, elfo oscuro. Las parejas omitidas no son hostiles.
- `retaliation.gd` centraliza la respuesta sin sustituir el controlador de cacerías. Verificado en `test_reactions.gd`, `test_race_wars.gd`, `test_npc_life.gd` y `test_wildlife.gd`.
### Brechas y esclavos (2026-12-09)
- Los muros tienen vida por material: el daño muestra deterioro y al romperse desactiva colisión y navegación para abrir paso.
- Los atacantes usan arietes, rampas, hachas o cargas según su raza; los golpes del jugador también dañan estructuras.
- Los cautivos de batallas cercanas son arrastrados al campamento vencedor y pasan a trabajar; la escena muestra grilletes y «¡Ayuda!».
- E libera a un esclavo para que corra a una fortaleza de su raza; recuperar la base también libera a los supervivientes.
- Verificado con `test_breach_slaves.gd`, `test_siege.gd` y `test_captive_econ.gd`.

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
- 2026-12-09 Claude (movimiento): capa visual y de entrada en `scripts/game/move_feel.gd`, sin tocar los archivos del jugador. Medido con `tests/probe_movimiento.gd`: la velocidad se pega con lerp (0 → 0,9 m/s en el primer fotograma al andar, 12,5 → 0,7 m/s en 0,25 s al soltar el esprint), el salto es simétrico (22 m/s² arriba y abajo) y el clip del elfo patinaba en el esprint. Hecho: clip y cadencia del elfo por velocidad con histéresis; inclinación adelante/atrás/ladeo, cabeza hacia la curva y escalones suavizados para héroe y elfo (`hero_visual.gd`); hundimiento al aterrizar en el elfo; salto con memoria, empujón de FOV y cámara que se aleja al esprintar (`main.gd`). Ya existían (y se probaron): coyote 0,12 s, escalón hasta 0,6 m, trepar hasta 1,6 m saltando, giro con inercia. Pendiente en `PROPUESTA_movimiento.patch` (archivo de otro desarrollador): frenada con patinazo, arranque sin tirón, caída más rápida. Prueba: `test_movimiento.gd`.
- 2026-12-09 Claude (HUD nuevo): opción «Estilo de HUD» (Nuevo por defecto / Clásico). `hud_skin.gd` dibuja minimapa, barras, armas 1-3, barra de habilidades, brújula, lugar y tarjeta de misión; `radial_menu.gd` (Tab) abre los paneles existentes y el mapa grande; `hud_theme.gd` trae paleta e iconos. Prueba `test_hud_new.gd`; no cambia red ni guardado de partida (solo `hud_style` en ajustes).

- Wyvern gris: el jinete espectral va sentado en la silla y sigue el cuerpo (antes flotaba detrás); tres colores (original, negro, blanco) y chillido nuevo al atacar, al ser herido y en vuelo. `test_wyvern_looks.gd`.

### Cobertura de bosque de Planta 1

- `valley_ecology.gd` distribuye arboledas por altura, pendiente y huella seca. Conserva vados, senderos y claros. Las encinas tienen ramas y hojas modeladas; la madera detallada de Pinewater sustituye las caras anómalas del modelo intermedio. Los veteranos tienen raíces sobre su terreno real, y sus troncos entran en la colisión de juego.
- Lectura cercana y lejana por celda. La hierba, los juncos y los arbustos comparten el viento y la huella reactiva; un lote de hojas que caen se activa junto a las encinas, no en todo el mapa. Las nuevas pedreras usan la malla estratificada, con líquenes por cara y colisiones en bloques apoyados.
- `tests/capture_valley_ecology.gd` comprueba troncos sólidos y movimiento de las hojas; guarda tres capturas nativas con Forward+. `tests/bench_valley_walk.gd` repite vado, senda y barranco a 1920×1080 con TAA. `-- --valle --cobertura-base` desactiva solo esta ampliación. El perfil de juego normal y las misiones no cambian.

### Cuatro bosques densos

- `forest_plan.gd` define Ribera, Alto Oeste, Ladera y Barranco. La máscara de copa añade mantillo y musgo sin sustituir el material de la senda. El claro de los lobos, el vado y el hombro del barranco conservan sus corredores.
- `forest_core.gd` mantiene volúmenes de colisión por tronco y agrupa copas, madera y sotobosque por celdas. Las ramas se subdividen en abanicos de acículas tridimensionales. El árbol lejano usa una malla más ligera y las raíces adaptadas al relieve solo se dibujan cerca.
- `tests/capture_valley_forest.gd` valida cantidad, altura, radios sólidos y densidad mínima, además de producir capturas nativas. `-- --valle --bosque-base` aísla la ampliación; conserva toda la ecología de la versión anterior.

### Optimización de copas y Mina del Pinar

- El bosque conserva dos lotes por malla visible: cerca no cambia el modelo, a distancia se dibuja un subconjunto de acículas y la sombra usa una malla más simple. Los manojos conservan el viento y la huella; sus transformaciones ortogonales evitan calcular un determinante por vértice. No se quitaron árboles ni se redujo la densidad.
- Recorrido a 1080p: en la senda, 12,04 → 11,42 ms de mediana, 11,97 → 11,02 ms de GPU, 1,69 M → 0,85 M primitivas de sombras. El 1 % bajo de esa pasada no mejoró. `-- --valle --valle-sin-mina --bench-senda --bench-medidores`; añadir `--bosque-perf-base` para comparar el follaje previo. Tiempos de CPU de render y lógica se registran aparte.
- Mina del Pinar, nivel recomendado 4: desvío de la senda oeste, entrada natural de roca, interior con seis salas, llave y puerta del Capataz. Usa la simulación nativa, con ID de guardado propio. No se importan los tablones ni los altares; no cambia ninguna misión de Ilia. `tests/test_valley_mine.gd` recorre el acceso y verifica llave, salida, cielo y botín.

### Fauna del valle, sin cuevas

- El arranque normal de Planta 1 no instala entradas, interiores, colisiones subterráneas ni jefes de mina. El prototipo se conserva solo para reproducir su prueba con `-- --valle --valle-mina-prototipo`. No se añade guarida del oso y no se editan partidas.
- Nueve adiciones de fauna: una manada de cuatro lobos en el bosque occidental, cuatro caballos en la pradera del vado y otro oso en la ladera oriental. Se mantienen los ocho animales anteriores. Se valida el terreno y la colisión antes de colocarlos. Los límites de movimiento se toman del mapa activo, no del tamaño del mapa original.
- Los animales conservan su IA nativa. Los modelos y animaciones de la fauna adicional se preparan cuando el jugador se acerca; la simulación no depende del dibujo. `tests/test_valley_fauna.gd` comprueba ubicación, manadas, ausencia de cuevas y movimiento de caballos fuera del recorte antiguo.

### Hierba baja del valle

- `valley_grassland.gd` distribuye matas 3D deterministas por celdas, con mayor densidad en los pastos del Vado y del Este. Solo se cargan sectores alrededor de la cámara, uno por fotograma. No se pueblan el cauce, la senda, la roca expuesta ni las pendientes fuertes; se reutiliza el viento reactivo.
- `tests/test_valley_grassland.gd` comprueba raíces, densidad y cobertura en puntos separados y guarda capturas. El paseo aislado de rendimiento se ejecuta con `-- --valle --bench-pradera --bench-medidores`; `--hierba-base` desactiva únicamente esta ampliación. Fauna, cuevas y partidas no cambian.


### Segundo pase de hierba: volumen y realismo
- Matas procedurales repartidas por el terreno limpio. Tres perfiles 3D (hoja fina, hoja arqueada y espiga), nervio modelado de cerca y malla reducida de lejos; raíces oscuras, puntas que dejan pasar más luz y las mismas rachas y huellas.
- El modo normal usa la cobertura densa; `--hierba-estilo-base` recupera el pase anterior para comparaciones con idéntica cámara. `--hierba-base` sigue desactivando la capa procedural entera.

### Transición entre pradera y bosque
- Los pastos llevan un tapiz bajo de hierba 3D por sectores de 11,5 m. Bajo las copas más densas disminuye la hierba y gana peso el mantillo; caminos, cauces y pendientes fuertes conservan sus máscaras.
- `--suelo-valle-base` desactiva solo el tapiz y el nuevo acabado del suelo: mantiene las matas altas y los cambios anteriores. `tests/test_valley_understory.gd` comprueba la cobertura y captura la pradera y el borde del bosque.

### Cueva del oso y afluente oriental
- La cueva es una sola malla natural con paredes sólidas, cámara interior y recorrido continuo desde la ladera. No activa el prototipo de mina ni cambia misiones. `--cueva-oso-base` desactiva la cueva y su entorno.
- El afluente de la Umbría usa la misma rejilla de terreno en el render y la simulación. Corriente y flotación nativas, sin tocar los vados originales. `--afluente-base` restaura el cauce anterior.

La cueva de oso sustituyó su posición anterior por la ladera oriental de la montaña en (387, −280). El terreno original se conserva como referencia para la bóveda y la entrada corta solo la zona de la cámara; no se añade una segunda cueva.

### Guarida del Oso Primordial
- Se mantiene la boca de la montaña oriental (387, −280). La planta comparte secciones de galería, suelo, cierre y cámara, a una profundidad de 56,6 m. La bóveda reconstruida tiene soporte de terreno para quien pase por encima.
- Urkhan, el Oso Primero: encuentro solitario que sella el umbral al cruzarlo; victoria, derrota y recarga permiten recuperar una salida. `--sin-oso-primordial` deshabilita el encuentro sin quitar la cueva.
- Las orillas del afluente oriental usan rocas y troncos sólidos y vegetación agrupada. `--orillas-afluente-base` deshabilita solo este adorno.

### Rendimiento y sombras de copa en Planta 1
- `landscape/valley_mesh_lod.gd`: pinos y encinas procedurales (copas, ramas, troncos y copas lejanas) no tenían niveles de detalle y se dibujaban completos hasta 640 m, sombras incluidas. Al crearlas se registran sus arrays (`MeshLod.remember` / `MeshLod.commit`), los LOD se calculan en hilos de trabajo con `ImporterMesh.generate_lods` y la misma `ArrayMesh` se reescribe con índices simplificados, con 2 ms por fotograma como máximo. No se leen mallas de la GPU (cada lectura paraba el fotograma 25–45 ms). Desde La Loma, los triángulos visibles bajan de 2,88 M a 1,60 M; en la ribera del vado, de 6,08 M a 2,13 M. `--lod-base` lo desactiva. Sin ventana no se calcula nada.
- Tirón de La Loma (60–170 ms al empezar a andar): la vaca, las ovejas y el carnero de la pradera se pedían al acercarse a 32 m y sus texturas y pipelines se creaban dentro de un fotograma. Ahora `valley_ambient_fauna.gd` los pide durante la carga; la aparición de cada animal no cambia. `--pradera-carga-base` recupera la carga al acercarse. Las cargas de hábitats no visitados se recogen al cerrar la capa (`_exit_tree`) para no dejar una instancia viva al salir. Medido en nativo 1920x1080 (4 pares): 1% bajo de La Loma 40–55 → 55–67 FPS, tiempo de GPU igual (~9 ms).
- Las arboledas de `valley_ecology.gd` solo daban sombra de tronco. Ahora la copa lejana (ligera y con LOD) proyecta solo sombra hasta 96 m, como en `forest_core.gd`: sombra moteada bajo pinos y encinas. `--sombra-copas-base` la quita.
- `tests/test_valley_mesh_lod.gd` (con `-- --valle`) comprueba los niveles de detalle, las capas de sombra de copa y la carga temprana de la fauna.

- 2026-12-06 Claude (sesión de física): física de todo por petición del dueño, repartido con Flinton (él hace
  rendimiento). Héroe: se sube a las cimas de rocas y postes (`collision.gd` `top_at`/`stand_at`; árboles, cactus,
  arbustos y fuego no), sube escalones de 0,35 m sin saltar, en el agua poco honda va más lento (hasta el 55 %) y
  una caída de más de 15 m/s de impacto quita vida (rodar la reduce a la mitad; nada en montura, modo dios ni
  mercados). Botín (`physics_props.gd`): sale despedido, rebota, choca con rocas, rueda cuesta abajo y flota; el
  impulso sale del id (no usa `w.rnd`). Muertes (`game/ragdoll.gd`): el cuerpo sale volando según el golpe mortal
  (`o.dk`), gira, rebota y luego se tumba como antes. Borlas de las armas con muelle (`spring_chain.gd`) y pelo y
  faldones del VRM más vivos y sin atravesar las piernas (`hero_vrm.gd` `tune_springs`). `test_physics.gd` (58);
  `test_movement.gd`: la caída de 60 m ahora mata.
- 2026-12-06 Claude (sesión de física, 2): volar ya no es libre: hacen falta las Botas de levitación (equipadas,
  gastan maná) o el Hechizo de vuelo (90 s sin maná); si se pierde en el aire, caída lenta sin daño (`flight.gd`).
  Salto guardado: Espacio 0,15 s antes de aterrizar salta al tocar el suelo. Grimorio (`grimoire.gd`): de primeras
  solo la Bola de fuego y el báculo de aprendiz con núcleo de fuego; cada hechizo se aprende con su tomo (bola y
  escudo en la mesa arcana, poderoso de criaturas legendarias o mejores o con muchos recursos, ulti de jefes o con
  un trofeo) y cada báculo solo lanza los elementos de sus núcleos (1 a 4 huecos según rareza; dos báculos nuevos).
  Z envaina y desenvaina (`sheath.gd`). Cinemáticas de combate (`game/combat_cine.gd`). `test_grimoire.gd`.
- 2026-12-12 Claude (0.1.13): fusión de la rama de la 0.1.9 (plantas, gólem del portal, ciudades de los clanes en la planta 2 con mapa de 1280 m, héroe de la catana, vuelo con botas, grimorio, envainar, física, cámara de combate) con main 0.1.12. El clip de la catana pasa a catana_clips.gd (hero_clips.gd es el de main); ajuste modelo en Opciones → Gráficos; el gólem de la planta 1 se aparta del monumento; las criaturas con muerte horneada no salen despedidas (Ragdoll solo sin clip). Fallos de la batería que ya estaban en main: test_wyvern_ride, test_weather, test_models y test_orcs (KINDS 61), test_fx, test_toon, test_wolf_riders, test_recruits, test_freerun.
- 2026-12-17 Claude (0.1.14): planta 2 básica de 640 m con solo las ciudades japonesas, teletransporte entre plantas, movimiento de la elfa nueva; ver AI_COORDINATION/CHANGELOG.md.
