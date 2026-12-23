## Main scene glue: owns the headless World sim, maps keyboard/mouse to the reference controls,
## mirrors sim state into nodes (terrain, hero, creatures, loot), camera (updateCam) and HUD.
## Controls (from the reference's "entrada"): WASD/flechas mover · ratón mirar · clic atacar ·
## clic derecho mantener guardia/parada (duel.gd) · F golpe potente · Espacio saltar (x3 volar) · Mayús correr / carrera libre (freerun.gd) · Z agacharse · C esquivar · E usar/domar ·
## H montar/bajar · G volar · Z bajar (vuelo) · Esc soltar el ratón.
## Armas a distancia (projectiles.gd): J lanzar el arma de la mano · U lanzar una arrojadiza · con arco: mantener
## el clic tensa, soltar dispara (clic derecho destensa).
## Con báculo (magic_data.gd): clic bola · clic derecho poderoso · R ulti · F escudo · 1-8 elemento · Y comer.
extends Node3D

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const TerrainMesh := preload("res://scripts/world/terrain_mesh.gd")
const World := preload("res://scripts/sim/world.gd")
const Pets := preload("res://scripts/sim/pets.gd")
const Interact := preload("res://scripts/sim/interact.gd")
const Building := preload("res://scripts/sim/building.gd")
const Weather := preload("res://scripts/sim/weather.gd")
const SaveGame := preload("res://scripts/sim/save_game.gd")
const BuildVisual := preload("res://scripts/game/build_visual.gd")
const Builders := preload("res://scripts/sim/builders.gd") # planos y constructores
const CreatureVisual := preload("res://scripts/game/creature_visual.gd")
const HeroVisual := preload("res://scripts/game/hero_visual.gd")
const Hud := preload("res://scripts/game/hud.gd")
const UiRoot := preload("res://scripts/game/ui_root.gd")
const Coop := preload("res://scripts/net/coop.gd")
const FxRoot := preload("res://scripts/game/fx_root.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const CivsGen := preload("res://scripts/world/civs_gen.gd")
const Settings := preload("res://scripts/game/settings.gd")
const Duel := preload("res://scripts/sim/duel.gd")
const MenuCamera := preload("res://scripts/game/menu_camera.gd")
const MobOverlay := preload("res://scripts/game/mob_overlay.gd")
const Protocol := preload("res://scripts/net/protocol.gd")
const WorldProps := preload("res://scripts/game/world_props.gd")
const Projectiles := preload("res://scripts/sim/projectiles.gd") # thrown weapons / bow (not in the reference)
const MoveFeel := preload("res://scripts/game/move_feel.gd") # salto con memoria, empujón de FOV (move_feel.gd)
const Freerun := preload("res://scripts/sim/freerun.gd") # Espacio: tocar saltar / mantener esprintar · Mayús agacharse
const Toon := preload("res://scripts/game/toon_kit.gd")
const Ragdoll := preload("res://scripts/game/ragdoll.gd") # muerte con física: el cuerpo sale despedido (ragdoll.gd)
const Plantas := preload("res://scripts/world/plantas.gd") # plantas del mundo y gólem del portal

var world
var cam: Camera3D
var move_fx # anime_move_fx.gd: residuales y estela del dash, líneas de velocidad, polvo al aterrizar
## Cámara en tercera persona (_update_cam). Rapidez de seguimiento en 1/s: igual a cualquier FPS.
@export var cam_follow := 22.0 ## horizontal: el héroe nunca se queda atrás al correr
@export var cam_follow_y := 9.0 ## vertical: saltos y aterrizajes sin sacudir la imagen
@export var cam_dash_lag := 0.9 ## metros que el héroe se adelanta a la cámara en el dash (sensación de aceleración)
@export var cam_sprint_fov := 7.0 ## grados extra a velocidad máxima de esprint
@export var cam_dash_fov := 4.0 ## grados extra en el pico del dash
@export var cam_land_dip := 0.14 ## metros que baja la cámara en el aterrizaje más fuerte
@export var cam_min_r := 0.8 ## los colisionadores más finos (troncos, postes) no acercan la cámara
const FollowCamera := preload("res://scripts/game/follow_camera.gd")
var _follow_cam := FollowCamera.new()
var _radial_cam := 0.0 # 0 cámara normal … 1 menú radial: sin hombro, el héroe queda centrado en el anillo
var _dip_a := 0.0
var _dip_t := 1.0
var sun: DirectionalLight3D
var env: Environment
var toon: Node = null # toon_kit.gd Converter (estilo anime)
var hero
var armored_horse_playtest:Node3D
var aurora_duel: RefCounted
var _duel_guard_tap := false
var _armored_playtest_enabled:=OS.get_cmdline_user_args().has("--armored-horse-playtest")
var planta_elf: Node3D # la elfa del vestido y las joyas (elf_preview/avatar.gd): se elige con F10
var hud
var ui # ui_root.gd: HUD, inventory, quest dialog, admin console, start/pause card
var terrain_node: MeshInstance3D
var visuals := {} # ent id -> CreatureVisual
var menu_t := 0.0 # start card: slow 3D orbit over the world behind the menu (menu_camera.gd)
var menu_blend := 0.0
## Llegada desde la cinemática del menú (play_arrival): la cámara baja desde el cielo hasta su sitio detrás del héroe.
const ARRIVAL_T := 2.6
var arrival_t := -1.0
var menu_look := Vector3.ZERO
var corpses: Array = [] # {n: CreatureVisual, t, side, z0, sc}: killed enemies fall over and lie a while (_sync_corpses)
const CORPSE_LIE := 25.0 # s on the ground before sinking
const CORPSE_SINK := 2.5
const CORPSE_MAX := 30
var overlays := {} # ent id -> MobOverlay (hp bar, name/level label, rarity glow, pet label)
var loot_nodes := {} # loot id -> MeshInstance3D
var cell_nodes: Array = [] # capture.gd prison cells -> Node3D cage (bars; door bars in meta "door")
var gib_nodes := {} # dismember.gd fallen limb (Dictionary) -> MeshInstance3D
var mount_vis = null
var mount_vis_kind := ""
var _terrain_task := -1
var _terrain_mesh: ArrayMesh
var _terrain_shadow: Array[ArrayMesh] = [] # shadow-only terrain tiles (terrain_mesh.gd shadow_tiles)
var _world_task := -1
## Rendimiento: la primera criatura de cada tipo congelaba el juego 0,1-1,1 s mientras se leía su modelo del disco
## (elfo ~0,95 s, hechicera ~1,1 s, caballero ~0,5 s). Al tener el mundo se piden en segundo plano y se guardan aquí,
## así ya están en memoria cuando aparecen. No alarga la pantalla de carga.
const WARM_MODELS := ["res://assets/goblin_ai/goblin_ai.gltf", "res://assets/goblin_ai/goblin_rey_ai.gltf",
	"res://assets/orc_rig/orc.glb", "res://assets/orc/high_orc.glb", "res://assets/lobo_corrupto/lobo_corrupto.glb", "res://assets/lobo/lobo.glb",
	"res://assets/oso_nuevo/oso.glb", "res://assets/ciervo-deer.glb", "res://assets/open-world-wildlife.glb", "res://assets/arana/arana.glb",
	"res://assets/elf_hero/elfo.glb", "res://assets/elf_hero/espada_cisne.glb", "res://assets/elf_hero/vaina_cisne.glb",
	"res://assets/elf_sorc/sorceress.glb", "res://assets/elf_sorc/staff.glb", "res://assets/dwarf_rig/dwarf.glb",
	"res://assets/caballero/caballero.glb", "res://assets/shadow_rider/rider.glb", "res://assets/golem/golem.glb",
	"res://assets/zorro/zorro.glb", "res://assets/dragon_anim/dragon_anim_color.glb", "res://assets/wyvern_gris/wyvern_gris.glb",
	"res://assets/caballo/caballo_body.res", "res://assets/caballo/caballo_coats.png", "res://assets/caballo/caballo_pelo.png",
	"res://assets/armas/mandoble.glb", "res://assets/shadow_rider/rider_albedo.jpg", "res://assets/shadow_rider/rider_normal.png",
	"res://assets/shadow_rider/rider_orm.jpg", "res://assets/shadow_rider/rags.png", "res://assets/shadow_rider/hand_albedo.png",
	"res://assets/shadow_rider/hand_normal.png", "res://assets/shadow_rider/hand_orm.png", "res://assets/shadow_rider/smoke.png",
	"res://assets/dragon_anim/velkrath_belly_mask.png"]
## Y estos se construyen una vez al tener el mundo (en el menú de inicio): el Dragón Negro prepara sus texturas a 4K
## (~0,6 s) y el caballo su pelaje (~0,3 s) la primera vez; luego queda en caché y el siguiente sale al momento.
const WARM_BUILD := ["dragon_negro", "caballo"]
var _warm_wait: Array = [] # rutas pedidas que aún se cargan
var _warm: Array = [] # modelos ya cargados (la referencia los mantiene en la caché)
var _gen_world = null
var _worldgen_script = null
var props = null
var piece_nodes := {} # piece id -> Node3D
var coop # coop.gd (co-op over ENet), created with the generated world
var fx = null # fx_root.gd: spells, particles, combat effects, camps, sky, water
var sfx = null # scripts/audio/sfx.gd: synthesized sound (events + state → 3D/2D voices, ambience, music)
var remote_vis := {} # remote player id -> HeroVisual
var ghost: MeshInstance3D
var bp_vis: Node3D # blueprints, plan preview, carts (blueprint_visual.gd)
var rain: CPUParticles3D
var dust: CPUParticles3D # clima realista: arena o nieve arrastrada por el viento (tormenta de arena, ventisca) o granizo
var bolt: MeshInstance3D # rayo que cae (tormenta eléctrica)
var bolt_mesh: ImmediateMesh
var _bolt_at := Vector3.INF
var drop_mesh: QuadMesh # gota de lluvia (raya)
var flake: QuadMesh # copo de nieve
var ground_mat: ShaderMaterial # clima: segunda pasada del terreno con nieve cuajada, suelo mojado y charcos
const GROUND_WX_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;
uniform float snow = 0.0; // nieve cuajada (0..1)
uniform float wet = 0.0; // suelo mojado y charcos (0..1)
uniform float rain = 0.0; // lluvia cayendo ahora: ondas en los charcos
uniform float t = 0.0;
varying vec3 wp;
varying vec3 wn;
float hh(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p){ vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hh(i), hh(i + vec2(1.0, 0.0)), f.x), mix(hh(i + vec2(0.0, 1.0)), hh(i + vec2(1.0, 1.0)), f.x), f.y); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz); }
void fragment() {
	float up = smoothstep(0.45, 0.85, wn.y); // la nieve no se queda en las paredes de roca
	float n = vn(wp.xz * 0.45) * 0.55 + vn(wp.xz * 2.1) * 0.3 + vn(wp.xz * 7.0) * 0.15;
	// la nieve empieza a manchas (huecos entre la hierba) y acaba cubriéndolo todo
	float s = smoothstep(0.0, 0.18, snow * 1.25 * up - (1.0 - n) * (1.0 - snow) * 0.9) * (wp.y > -0.2 ? 1.0 : 0.0);
	// charcos: en lo llano, donde el ruido grande hace hondonadas
	float flat_k = smoothstep(0.94, 0.99, wn.y);
	float pn = vn(wp.xz * 0.11) * 0.7 + vn(wp.xz * 0.5) * 0.3;
	float pud = smoothstep(0.66, 0.7, pn + wet * 0.22) * flat_k * smoothstep(0.25, 0.6, wet) * (1.0 - s);
	float damp = wet * (1.0 - s);
	vec3 col = vec3(0.03, 0.025, 0.02); // tierra mojada: más oscura
	float a = damp * 0.38;
	// agua del charco: refleja el cielo, con ondas de gotas si llueve
	vec2 rp = wp.xz * 3.0;
	vec2 rf = fract(rp) - 0.5;
	float rr = length(rf);
	float rip = sin(rr * 40.0 - t * 12.0 + hh(floor(rp)) * 6.28) * (1.0 - smoothstep(0.15, 0.5, rr)) * rain;
	col = mix(col, vec3(0.32, 0.38, 0.44), pud);
	a = max(a, pud * 0.85);
	vec3 sc = vec3(0.93, 0.95, 1.0) * mix(0.9, 1.04, n);
	col = mix(col, sc, s);
	a = max(a, s * 0.97);
	ALBEDO = col;
	ALPHA = a;
	ROUGHNESS = mix(mix(0.85, 0.05, pud), 0.75, s);
	METALLIC = pud * 0.4;
	SPECULAR = mix(0.5, 0.9, pud);
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(rip * 0.08, 1.0, rip * 0.08, 0.0)).xyz, pud));
}
"""
var tornado: Node3D # embudo del tornado
var tornado_mat: ShaderMaterial
var tornado_dust: CPUParticles3D
const TORNADO_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
uniform float t = 0.0;
uniform float a = 0.0;
float hh(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p){ vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hh(i), hh(i + vec2(1.0, 0.0)), f.x), mix(hh(i + vec2(0.0, 1.0)), hh(i + vec2(1.0, 1.0)), f.x), f.y); }
void vertex() {
	float h = VERTEX.y + 35.0;
	VERTEX.x += sin(h * 0.07 + t * 1.3) * h * 0.09;
	VERTEX.z += cos(h * 0.05 + t * 0.9) * h * 0.06;
}
void fragment() {
	float n = vn(vec2(UV.x * 14.0 + t * 4.0 - UV.y * 7.0, UV.y * 9.0 - t * 2.0));
	float n2 = vn(vec2(UV.x * 30.0 + t * 6.0, UV.y * 20.0));
	ALBEDO = vec3(0.36, 0.37, 0.39) * (0.6 + 0.6 * n);
	ALPHA = a * clamp(0.35 + n * 0.55 + n2 * 0.2, 0.0, 1.0) * smoothstep(0.0, 0.08, UV.y) * (1.0 - smoothstep(0.85, 1.0, UV.y) * 0.6);
}
"""
## Saves read/write user://mundo-save-v2.json; off in headless runs so tests never touch the player's save.
var saves_enabled := DisplayServer.get_name() != "headless" and not OS.get_cmdline_user_args().has("--armored-horse-playtest")
var shake_a := 0.0
var cine = null # combat_cine.gd: remates a cámara lenta, jefe derrotado, golpes de zoom y bandas de cine
var hit_stop := 0.0 # s left of the hit-stop: only the player's swing clock runs at HeroVisual.HS_SCALE (melee.gd tick)
var hs_hist: Array = [] # [time, s] of granted hit-stops (HeroVisual.hs_grant: at most 25 % of any second)
var hs_clock := 0.0
var frames := 0
## Sword on the mouse (Chivalry 2 / Oathless melee, melee.gd + duel.gd; not in the reference): with a weapon in
## hand left click = slash (alternating sides; kept down into the windup it turns heavy), wheel up = overhead,
## wheel down = stab; another attack during the windup morphs it, during the release / recovery it chains a
## combo; Q feints (cancels the windup); holding the right button raises the guard (parry just before a blow,
## block if held; asked for during a windup it is a feint into a parry); middle button kicks. With the staff
## the mouse keeps the reference's mapping (left attack, right heavy cast) and Q / the wheel pick the element.


const Valley:=preload("res://landscape/valley_data.gd")
const ValleySky:=preload("res://landscape/valley_sky.gd")
const ValleyWorld:=preload("res://landscape/valley_world.gd")
const ValleyMine:=preload("res://landscape/valley_mine.gd")
const ValleyFauna:=preload("res://landscape/valley_fauna.gd")
const ValleyFaunaLook:=preload("res://landscape/valley_fauna_look.gd")
const ValleyDungeons:=preload("res://scripts/world/dungeons.gd")
const ValleyLabels:=["Día HDR","Hora dorada HDR","Dorada HDR con bruma"]
var valley_enabled:=false
var valley_loma: Node3D
var loma_chest: Node
var _loma_qa_pending:=false
var berry_bushes:Node3D
const BearCave:=preload("res://landscape/bear_cave.gd")
var valley_renderer:Node3D
var valley_weather: Node3D # aspecto del clima (landscape/valley_weather.gd)
var valley_ambient_fauna:Node3D
var valley_ambient_boar:Node3D
var valley_livestock:Node3D # vacas, ovejas y cabras con IA de rebaño (landscape/valley_livestock.gd)
var valley_birds:Node3D # águilas y cornejas con vuelo (landscape/valley_birds.gd)
var bear_cave:Node3D
var primordial_bear:Node3D
var valley_water_fx: Node3D
var valley_solidity: Node3D
var valley_sky:Dictionary
var valley_mode:=1
var _valley_mine_inside:=false
var _valley_mine_view:Node3D
var _valley_enter_pending:=false
var _valley_proof_frames:=0

## El valle es la planta 1 al jugar. Sin ventana (las pruebas) vale el mapa antiguo de la referencia, salvo que se pida
## con `-- --valle` o `--entrar-valle`; `-- --sin-valle` lo apaga siempre.
func _valley_default() -> bool:
	var a := OS.get_cmdline_user_args()
	if a.has("--sin-valle"):
		return false
	return DisplayServer.get_name() != "headless" or a.has("--valle") or a.has("--entrar-valle") or a.has("--captura-valle")


func _ready() -> void:
	# planta (plantas.gd): la de llegada tras usar el gólem, si no la guardada; `-- planta=2` manda
	var pl := Plantas.arriving if Plantas.arriving > 0 else (Plantas.read_current() if saves_enabled else 1)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("planta=") and a.substr(7).is_valid_int():
			pl = int(a.substr(7))
	Plantas.set_current(pl if Plantas.LIST.has(pl) else 1)
	# El Valle de la Puerta es la planta 1 (landscape/); `-- --sin-valle` vuelve al mapa antiguo de la referencia
	valley_enabled=Terrain.planta==1 and _valley_default() and Valley.init_grid()
	Terrain.valley=valley_enabled
	if Terrain.planta==1 and _valley_default() and not valley_enabled: push_error("Datos de Planta 1 no disponibles.")
	world = World.new()
	var P = world.P
	P.pos.y = world.ground_at(P.pos.x, P.pos.z, P.pos.y + 1)
	_build_env()
	hero = HeroVisual.new()
	add_child(hero)
	if valley_enabled:
		planta_elf = preload("res://elf_preview/avatar.gd").new()
		add_child(planta_elf)
		planta_elf.load_avatar()
		planta_elf.build_menu()
		if _armored_playtest_enabled:
			preload("res://scripts/game/elf_skin.gd").set_choice("elfa",false)
			armored_horse_playtest=load("res://scripts/game/aurora_horse_playtest.gd").new()
			armored_horse_playtest.name="Armored Aurora + Horse4 playtest"
			add_child(armored_horse_playtest)
			if not armored_horse_playtest.setup(self,planta_elf):
				armored_horse_playtest.queue_free()
				armored_horse_playtest=null
				push_error("Armored Aurora playtest could not initialize")

	ui = UiRoot.new()
	add_child(ui)
	ui.setup(self)
	hud = ui.hud
	if String(ui.settings.get("estilo", "anime")) == "anime" and not OS.get_cmdline_user_args().has("estilo=clasico"): # estilo anime: materiales toon + contorno (toon_kit.gd)
		toon = Toon.Converter.new()
		toon.name = "Toon"
		toon.root_node = self
		add_child(toon)
	cam = Camera3D.new()
	cam.fov = 62
	cam.far = 900
	add_child(cam)
	cam.make_current()
	if valley_enabled:
		valley_renderer=load("res://landscape/valley_render.gd").new()
		add_child(valley_renderer)
		valley_renderer.install(cam)
		if DisplayServer.get_name()!="headless": get_viewport().use_taa=true
		if OS.get_cmdline_user_args().has("--captura-valle") or OS.get_cmdline_user_args().has("--loma-capture"):
			get_window().content_scale_size=Vector2i(1920,1080)
			get_window().content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
		for geo in valley_renderer.find_children("*","GeometryInstance3D",true,false): geo.set_meta("no_toon",true)
		_apply_valley_light(1)
	fx = FxRoot.new()
	add_child(fx)
	cine = load("res://scripts/game/combat_cine.gd").new()
	add_child(cine)
	fx.setup(self, not valley_enabled)
	move_fx = load("res://scripts/game/anime_move_fx.gd").new()
	move_fx.name = "AnimeMoveFx"
	add_child(move_fx)
	sfx = load("res://scripts/audio/sfx.gd").new()
	add_child(sfx)
	add_child(load("res://scripts/game/projectile_visual.gd").new(self)) # thrown weapons / bow (projectiles.gd)
	# terrain is ~6 s of GDScript math: build it off the main thread
	if not valley_enabled: _terrain_task = WorkerThreadPool.add_task(_build_terrain)
	# seeded world generation (worldgen.gd, ~6 s) also runs off the main thread; the sim waits for it
	# (scripts are loaded and the World object is created here on the main thread: a GDScript loaded
	# from a worker thread leaked one object at exit in 4.7.2 headless runs)
	_worldgen_script = load("res://scripts/world/worldgen.gd")
	_gen_world = World.new(Plantas.seed_of(Plantas.cur()), false)
	_world_task = WorkerThreadPool.add_task(_build_world)
	world.msg("Generando el mundo…")


## Installs the terrain mesh once the worker is done (or blocks for it when `wait` is true).
func finish_terrain(wait: bool) -> void:
	if _terrain_task < 0 or not (wait or WorkerThreadPool.is_task_completed(_terrain_task)):
		return
	WorkerThreadPool.wait_for_task_completion(_terrain_task)
	_terrain_task = -1
	terrain_node = MeshInstance3D.new()
	terrain_node.mesh = _terrain_mesh
	add_child(terrain_node)
	if not _terrain_shadow.is_empty(): # the shadow splits draw culled tiles instead of the whole terrain
		terrain_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for tm in _terrain_shadow:
			var st := MeshInstance3D.new()
			st.name = "TerrainShadow"
			st.mesh = tm
			st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			st.set_meta("no_toon", true)
			terrain_node.add_child(st)


## Swaps in the generated world once its worker is done (or blocks for it when `wait` is true).
func finish_world(wait: bool) -> void:
	if _world_task < 0 or not (wait or WorkerThreadPool.is_task_completed(_world_task)):
		return
	WorkerThreadPool.wait_for_task_completion(_world_task)
	_world_task = -1
	world = _gen_world
	world.ai_lod = true # far creatures think less often (mobs.gd LOD_R)
	world.armies = not valley_enabled # batallas de la hueste humana (human_army.gd)
	world.set_meta("wx_hazards", true) # clima: los rayos y tornados hacen daño en la partida de verdad
	_gen_world = null
	if valley_enabled:
		valley_renderer.register_gatherables(world)
		berry_bushes = load("res://landscape/berry_bushes.gd").new() # arbustos con bayas (E: +3 bayas)
		berry_bushes.name = "BerryBushes"
		add_child(berry_bushes)
		berry_bushes.install(world, Vector3(7.5, 5.65, 333.0))
		if not OS.get_cmdline_user_args().has("--solidez-base"):
			valley_solidity = preload("res://landscape/solidity_valley.gd").new()
			add_child(valley_solidity)
			valley_solidity.install(world,valley_renderer)
		if not OS.get_cmdline_user_args().has("--fauna-valle-base"):
			ValleyFauna.add(world)
		valley_water_fx = preload("res://landscape/water_fx.gd").new()
		add_child(valley_water_fx)
		world.set_meta("valley_water",valley_water_fx.install(valley_renderer))
		world.cols.ice_water = world.get_meta("valley_water") # hielo a la altura de cada lámina (collision.gd ice_at)
		if not OS.get_cmdline_user_args().has("--cueva-oso-base"):
			bear_cave=BearCave.install(self,world)
	if valley_enabled:
		valley_loma=preload("res://landscape/valley_loma.gd").new()
		valley_loma.name="CasaDeLaLoma"
		add_child(valley_loma)
		if not valley_loma.install(world):
			valley_loma.queue_free()
			valley_loma=null
		else:
			_loma_qa_pending=OS.get_cmdline_user_args().has("--loma-qa")
	var P = world.P
	P.pos.y = world.ground_at(P.pos.x, P.pos.z, P.pos.y + 1)
	world.msg("El Valle de la Puerta · Planta 1" if valley_enabled else ("Santuario de los Elementos" if Plantas.cur() == 1 else Plantas.name_of()))
	for p in ([] if valley_enabled else WARM_MODELS): # modelos de criaturas en segundo plano (ver WARM_MODELS)
		if ResourceLoader.exists(p) and not ResourceLoader.has_cached(p) and ResourceLoader.load_threaded_request(p) == OK:
			_warm_wait.append(p)
	if not valley_enabled and DisplayServer.get_name() != "headless": # las pruebas no lo necesitan
		for k in WARM_BUILD:
			var wv = CreatureVisual.new()
			wv.setup(k)
			wv.free()
	if saves_enabled: # boot: loadGame(), then startGame() spawns the saved pets
		SaveGame.load_game(world)
		Interact.refresh_chests(world)
		Pets.spawn_my_pets(world)
	if Plantas.arriving > 0: # llegada por el gólem del portal: sin menú, directo a jugar
		Plantas.arriving = 0
		ui.start_game()
		world.msg("El Valle de la Puerta · Planta 1" if valley_enabled else Plantas.name_of())
	if is_instance_valid(valley_loma):
		loma_chest=load("res://loma_v13/chest/store_loma.gd").new()
		add_child(loma_chest)
		loma_chest.setup(world,self,valley_loma.room)
	if not valley_enabled and Plantas.cur() != 2: load("res://scripts/sim/fox_guardian.gd").ensure(world) # Zorro de nueve colas en el centro del santuario
	_load_cam()
	coop = Coop.new(world)
	add_child(coop.net) # net.gd polls itself while in the tree
	props = WorldProps.new()
	add_child(props)
	if valley_enabled:
		world.set_meta("elemental_valley",true)
		if bear_cave!=null and not OS.get_cmdline_user_args().has("--sin-oso-primordial"):
			primordial_bear=preload("res://landscape/primordial_bear.gd").install(self,bear_cave,world)
		if not ValleyDungeons.list(world).is_empty():
			_valley_mine_view=preload("res://scripts/game/dungeon_visual.gd").new()
			add_child(_valley_mine_view)
			_valley_mine_view.setup(self)
		valley_ambient_fauna=preload("res://landscape/valley_ambient_fauna.gd").install(self)
		valley_ambient_boar=preload("res://landscape/valley_ambient_boar.gd").install(self)
		preload("res://landscape/valley_blizzard.gd").install(self,world) # ventisca en las cumbres
		preload("res://landscape/valley_underwater.gd").install(self) # vista bajo el agua al nadar
		valley_weather = load("res://landscape/valley_weather.gd").install(self)
		load("res://landscape/valley_portal.gd").install(self,world) # La Puerta: portal a la planta 2 (plantas.gd)
		load("res://landscape/valley_atlas.gd").install(self,world) # el gólem titán que sostiene el valle
		valley_livestock=preload("res://landscape/valley_livestock.gd").install(self)
		if valley_livestock!=null and berry_bushes!=null: berry_bushes.extra_actors=valley_livestock.actors
		if ResourceLoader.exists("res://landscape/valley_birds.gd"):
			valley_birds=load("res://landscape/valley_birds.gd").install(self)
		_valley_enter_pending=OS.get_cmdline_user_args().has("--entrar-valle") or OS.get_cmdline_user_args().has("--captura-valle")
		preload("res://landscape/valley_mesh_lod.gd").install(self) # LOD de pinos y encinas, en segundo plano
		if DisplayServer.get_name()!="headless": _warm_fauna()
		print("ELEMENTAL_VALLEY_GAME_READY HUD=",hud.name," spawn=",world.P.pos," entities=",world.ents.size())
		return
	props.build(world)
	add_child(load("res://scripts/game/teleport_portal.gd").build(world)) # teletransporte entre plantas (plantas.gd)
	if world.has_meta("ciudad_casas"): # ciudades de los clanes (planta 2, plantas/ciudades.gd)
		add_child(load("res://scripts/game/ciudad_visual.gd").build(world))
	add_child(load("res://scripts/game/market_visual.gd").build(world)) # market stalls + merchants (teammate, civs.gd); markets come from civs_gen.gd
	var dv = load("res://scripts/game/dungeon_visual.gd").new() # dungeon entrances + interiors (dungeon_visual.gd)
	add_child(dv)
	dv.setup(self)
	var rwv = load("res://scripts/game/race_wars_visual.gd") # speech lines, camp banners, O: mando + mapa de guerra
	if rwv != null:
		add_child(rwv.new(self))


## Monta una vez cada animal del valle mientras se carga: la primera vez de cada uno (oso, caballo de cada capa…)
## tardaba de 0,2 a 1 s y congelaba el juego al acercarte. Se quedan escondidos y con el destello de golpe puesto: si
## nadie usa ese material, Godot lo descarta y cada golpe a un animal lo recompilaba (0,3 s de parón).
func _warm_fauna() -> void:
	var kinds := {"lobo": 1, "oso": 1, "ciervo": 1, "jabali": 1, "caballo": 1}
	for o in world.ents: kinds[o.kind] = 1
	var holder := Node3D.new() # diminutos ante la cámara unos fotogramas, detrás del menú
	holder.name = "AnimalesPreparados"
	holder.process_mode = Node.PROCESS_MODE_DISABLED
	holder.position = Vector3(0, 0, -2)
	holder.scale = Vector3.ONE * .002
	for k in kinds:
		for lit in 2: # sin destello y con él
			var v = CreatureVisual.new()
			if k == "lobo": v.set_meta("wolf_v2_wild", true)
			ValleyFaunaLook.setup(v, k, true)
			holder.add_child(v)
			v.set_flash(.01 * lit, "#ffffff")
	cam.add_child(holder)
	for c in load("res://scripts/game/oath_horse.gd").COATS:
		_warm.append(load("res://scripts/game/horse_mesh.gd").coat_mesh(c, true, true))
	for q in 8: await get_tree().process_frame
	holder.hide()


## Petición del usuario: sin la montaña del Salón de la Colina ni mazmorras (fallaban). true las devuelve.
const OLD_BUILDINGS := false
## Petición del usuario, «de momento»: sin árboles, cactus ni rocas (costaban la mitad del dibujo). true los devuelve.
const FLORA := false


func _build_world() -> void:
	if valley_enabled:
		# This worker uses only sim state and the preloaded height samples.
		ValleyWorld.populate(_gen_world)
		if OS.get_cmdline_user_args().has("--valle-mina-prototipo") and not OS.get_cmdline_user_args().has("--valle-sin-mina"):
			ValleyMine.place(_gen_world)
		Plantas.place(_gen_world) # La Puerta: choques, suelo del estrado y [E] (plantas.gd, landscape/valley_portal.gd)
		return
	_gen_world.generate()
	if Plantas.cur() == 1:
		load("res://scripts/world/dragon_lair.gd").place_wyvern(_gen_world) # guarida del wyvern en la montaña más alta (sin tiradas)
		CivsGen.generate(_gen_world) # race settlements + markets (own RNG)
		load("res://scripts/world/town.gd").place(_gen_world) # plaza de inicio: suelo y choques (sin tiradas rnd)
		load("res://scripts/sim/elf_gear.gd").stock_markets(_gen_world) # equipo élfico en los puestos élficos
		if OLD_BUILDINGS:
			Landmarks.place(_gen_world) # Salón de la Colina (la montaña): suelos, ladera, muros, sin tiradas rnd
		load("res://scripts/world/dragon_lair.gd").place(_gen_world) # guarida del Dragón Negro, lejos del wyvern
		if OLD_BUILDINGS:
			load("res://scripts/world/dungeons.gd").place(_gen_world) # mazmorras bajo las laderas (no rnd draws)
		if not FLORA:
			clear_flora(_gen_world) # al final: la generación coloca todo igual que antes
	else: # otras plantas: su propio contenido (scripts/world/plantas/plantaN.gd)
		if Plantas.cur() == 2: load("res://scripts/world/plantas/planta2.gd").strip(_gen_world) # sin criaturas ni estructuras de la planta 1
		load("res://scripts/world/plantas/planta%d.gd" % Plantas.cur()).place(_gen_world)
	Plantas.place(_gen_world) # gólem del portal en el centro


## Quita árboles, cactus y rocas del mundo ya generado, con sus choques.
static func clear_flora(w) -> void:
	for i in w.cacti.size():
		for q in w.cols.near_cols(w.cacti[i].x, w.cacti[i].z):
			if q.t == "cactus" and int(q.i) == i:
				q.off = true
	for arr in [w.trees, w.rocks]:
		for o in arr:
			if o.get("col") != null:
				o.col.off = true
	w.trees.clear()
	w.rocks.clear()
	w.cacti.clear()


func _build_terrain() -> void:
	_terrain_mesh = TerrainMesh.build()
	_terrain_shadow = TerrainMesh.shadow_tiles(_terrain_mesh)


func _build_env() -> void:
	if valley_enabled:
		valley_sky=ValleySky.create(self)
		env=valley_sky.env
		sun=valley_sky.sun
	else:
		var we := WorldEnvironment.new()
		env = Environment.new()
		env.background_mode = Environment.BG_SKY
		var sky := Sky.new()
		sky.sky_material = ProceduralSkyMaterial.new()
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_DEPTH # reference: linear THREE.Fog(near, far)
		env.fog_depth_curve = 1.0
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		we.environment = env
		add_child(we)
	rain = CPUParticles3D.new() # rain/snow box around the player (updateWeather drops)
	rain.amount = 4000
	rain.lifetime = 0.8
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(20, 5, 20)
	rain.direction = Vector3.DOWN
	rain.spread = 0
	rain.initial_velocity_min = 10
	rain.initial_velocity_max = 14
	var drop := QuadMesh.new()
	drop.size = Vector2(0.022, 0.75)
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.vertex_color_use_as_albedo = true
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	drop.material = dm
	rain.mesh = drop
	drop_mesh = drop
	flake = QuadMesh.new() # copo de nieve: cuadradito redondeado que mira a la cámara
	flake.size = Vector2(0.14, 0.14)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.vertex_color_use_as_albedo = true
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var fg := GradientTexture2D.new() # disco suave
	fg.fill = GradientTexture2D.FILL_RADIAL
	fg.fill_from = Vector2(0.5, 0.5)
	fg.fill_to = Vector2(1.0, 0.5)
	var fgr := Gradient.new()
	fgr.set_color(0, Color(1, 1, 1, 1))
	fgr.set_color(1, Color(1, 1, 1, 0))
	fg.gradient = fgr
	fm.albedo_texture = fg
	flake.material = fm
	rain.emitting = false
	add_child(rain)
	if valley_enabled: return
	dust = CPUParticles3D.new()
	dust.amount = 1200
	dust.lifetime = 1.6
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(28, 7, 28)
	dust.spread = 25
	dust.initial_velocity_min = 1
	dust.initial_velocity_max = 3
	dust.scale_amount_min = 0.6
	dust.scale_amount_max = 1.6
	var mote := QuadMesh.new()
	mote.size = Vector2(0.09, 0.09)
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.vertex_color_use_as_albedo = true
	mm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mote.material = mm
	dust.mesh = mote
	dust.emitting = false
	add_child(dust)
	# rayo: línea quebrada brillante que se redibuja en cada descarga
	bolt_mesh = ImmediateMesh.new()
	bolt = MeshInstance3D.new()
	bolt.mesh = bolt_mesh
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_color = Color(0.85, 0.9, 1.0)
	bm.emission_enabled = true
	bm.emission = Color(0.8, 0.88, 1.0)
	bm.emission_energy_multiplier = 6.0
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	bolt.material_override = bm
	bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bolt.extra_cull_margin = 500
	bolt.visible = false
	add_child(bolt)
	# tornado: cono invertido con un shader de nubes que giran + polvo en la base
	tornado = Node3D.new()
	var funnel := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 16.0
	cm.bottom_radius = 2.0
	cm.height = 70.0
	cm.radial_segments = 24
	cm.rings = 16
	cm.cap_top = false
	cm.cap_bottom = false
	funnel.mesh = cm
	funnel.position.y = 35.0
	tornado_mat = ShaderMaterial.new()
	var tsh := Shader.new()
	tsh.code = TORNADO_SHADER
	tornado_mat.shader = tsh
	funnel.material_override = tornado_mat
	funnel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tornado.add_child(funnel)
	tornado_dust = CPUParticles3D.new()
	tornado_dust.amount = 500
	tornado_dust.lifetime = 2.0
	tornado_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	tornado_dust.emission_ring_axis = Vector3.UP
	tornado_dust.emission_ring_radius = 7.0
	tornado_dust.emission_ring_inner_radius = 2.0
	tornado_dust.emission_ring_height = 1.0
	tornado_dust.direction = Vector3.UP
	tornado_dust.spread = 40
	tornado_dust.initial_velocity_min = 4
	tornado_dust.initial_velocity_max = 9
	tornado_dust.orbit_velocity_min = 0.4
	tornado_dust.orbit_velocity_max = 0.8
	tornado_dust.gravity = Vector3(0, -2, 0)
	tornado_dust.scale_amount_min = 3.0
	tornado_dust.scale_amount_max = 6.0
	tornado_dust.mesh = mote
	tornado_dust.color = Color(0.45, 0.4, 0.33, 0.6)
	tornado.add_child(tornado_dust)
	tornado.visible = false
	add_child(tornado)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	add_child(sun)
	var water := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(Terrain.S * 3, Terrain.S * 3)
	water.mesh = pm
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color("#1a6a8c", 0.84)
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.roughness = 0.06
	wm.metallic = 0.35
	water.material_override = wm
	add_child(water)


## _input (not _unhandled) so Esc / F2 reach the UI before the console's text field
func _input(e: InputEvent) -> void:
	if aurora_duel != null and e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_F11:
		aurora_duel.reset_round(world)
		for corpse in corpses.duplicate():
			if corpse.n.get_meta("aurora_duel", false):
				corpse.n.queue_free()
				corpses.erase(corpse)
		_duel_guard_tap = false
		_follow_cam.invalidate()
		get_viewport().set_input_as_handled()
		return
	if loma_chest != null and loma_chest.handle_input(e):
		get_viewport().set_input_as_handled()
		return
	if is_instance_valid(valley_livestock) and world != null and ui != null and not ui.blocks_game() and e is InputEventKey and e.pressed and not e.echo and e.physical_keycode in [KEY_E,KEY_H,KEY_COMMA]:
		if valley_livestock.key(e.physical_keycode): # domar, ordeñar y atar al ganado (valley_livestock.gd)
			get_viewport().set_input_as_handled()
			return
	if is_instance_valid(valley_loma) and world != null and ui != null and not ui.blocks_game() and e is InputEventKey and e.pressed and not e.echo:
		if e.physical_keycode==KEY_E and (valley_loma.begin_ladder() or valley_loma.interact_rest()):
			get_viewport().set_input_as_handled()
			return
		if not valley_loma.rest_mode().is_empty() and e.physical_keycode in [KEY_SPACE,KEY_C,KEY_G,KEY_H,KEY_F3,KEY_F4]:
			get_viewport().set_input_as_handled()
			return
		if valley_loma.ladder_active() and e.physical_keycode in [KEY_SPACE,KEY_C,KEY_G,KEY_H]:
			get_viewport().set_input_as_handled()
			return
	if planta_elf != null and world != null and ui != null and ui.started and e is InputEventKey and e.pressed and not e.echo:
		if e.physical_keycode == KEY_F10 or (planta_elf.menu_open and e.physical_keycode == KEY_ESCAPE):
			planta_elf.menu(not planta_elf.menu_open, ui, world)
			get_viewport().set_input_as_handled()
			return
		if world.playing and not world.ui_open and not planta_elf.menu_open and planta_elf.selected:
			if e.physical_keycode == KEY_F3:
				planta_elf.cast()
				get_viewport().set_input_as_handled()
				return
			if e.physical_keycode == KEY_F4:
				planta_elf.toggle_power()
				get_viewport().set_input_as_handled()
				return
	if valley_enabled and world != null and e is InputEventKey and e.pressed and not e.echo and e.physical_keycode==KEY_F9:
		_apply_valley_light((valley_mode+1)%ValleyLabels.size())
		world.msg("Cielo: "+ValleyLabels[valley_mode])
		get_viewport().set_input_as_handled()
		return
	if ui != null and e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_F1:
		ui.pin_free = not ui.pin_free # F1: free the cursor and keep it free until F1 again
		if world != null:
			world.msg("Cursor libre (F1 para volver)" if ui.pin_free else "Cursor capturado")
		get_viewport().set_input_as_handled()
		return
	if ui != null and world != null and ui.handle_input(e):
		get_viewport().set_input_as_handled()


func _unhandled_input(e: InputEvent) -> void:
	if world == null:
		return
	if world.ui_open or not world.playing:
		return
	if aurora_duel != null and e.is_pressed() and not e.is_echo():
		if not world.bm.on and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			if (e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT and sword_in_hand()) or (e is InputEventKey and e.physical_keycode == KEY_CTRL):
				_duel_guard_tap = true
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var P = world.P
		var ms: Vector2 = Settings.mouse_scale(ui.settings) # Opciones → Controles: sensibilidad, invertir Y
		P.yaw -= e.relative.x * 0.0023 * ms.x
		P.pitch = JS.clampf_js(P.pitch + e.relative.y * 0.0023 * 0.9 * ms.y, -1.1, 1.25)
	elif e is InputEventMouseButton and not e.pressed and e.button_index == MOUSE_BUTTON_LEFT and world.P.bow_t >= 0:
		Projectiles.bow_release(world, cam.global_position, -cam.global_transform.basis.z) # bow: loose the arrow
	elif e is InputEventMouseButton and e.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			if not ui.pin_free:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
		if world.bm.on: # build mode: click place, right click remove, wheel piece
			if Builders.click(world, e.button_index, _aim_plan()): # plano / contratar (builders.gd)
				return
			match e.button_index:
				MOUSE_BUTTON_LEFT: Building.place_build(world)
				MOUSE_BUTTON_RIGHT: Building.remove_build(world, _aim_build())
				MOUSE_BUTTON_WHEEL_UP: Building.wheel(world, -1)
				MOUSE_BUTTON_WHEEL_DOWN: Building.wheel(world, 1)
			return
		if e.button_index == MOUSE_BUTTON_LEFT:
			if Projectiles.bow_press(world): # bow in hand: hold to draw, release to shoot (projectiles.gd)
				return
			if sword_in_hand():
				world.attack(false) # slash at once; still held into the windup it turns heavy (melee.gd)
			else:
				world.attack(false)
		elif e.button_index == MOUSE_BUTTON_RIGHT and not sword_in_hand():
			world.attack(true) # staff: heavy cast (reference)
		elif e.button_index == MOUSE_BUTTON_MIDDLE:
			Duel.kick(world)
		elif e.button_index == MOUSE_BUTTON_WHEEL_UP or e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var up: bool = e.button_index == MOUSE_BUTTON_WHEEL_UP
			if sword_in_hand(): # Chivalry-like strikes (combat.gd STYLES): wheel up overhead, wheel down stab
				world.attack(false, "ov" if up else "pk")
			else: # staff: next / previous element (the menu's "Q / rueda")
				_spells().cycle_el(world, 1 if up else -1) # solo los elementos con núcleo en el báculo (grimoire.gd)
	elif e is InputEventKey and e.pressed and not e.echo:
		if valley_enabled and e.shift_pressed and e.physical_keycode == KEY_H and world.P.mount != null and String(world.P.mount.kind) == "caballo":
			var coat_label: String = preload("res://scripts/game/horse4_runtime.gd").next_for(String(world.P.mount.id))
			if not coat_label.is_empty():
				world.msg("Caballo: " + coat_label + "  ·  Mayús+H cambia el pelaje")
				return
		if e.physical_keycode == KEY_Z: # crouch toggle mode (Opciones); held mode reads the key (_read_keys)
			Freerun.crouch_press(world, bool(ui.settings.get("crouch_toggle", false)))
		if world.bm.on: # mundo.html 1829-1830: movement keys still work, build keys swallow the rest
			if Builders.key(world, e.physical_keycode, _aim_plan()): # P plano, N plantilla, K constructores
				return
			match e.physical_keycode:
				KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6: Building.select_piece(world, e.physical_keycode - KEY_1)
				KEY_R: Building.rotate(world)
				KEY_X: Building.remove_build(world, _aim_build())
				KEY_B: Building.toggle_build(world)
				KEY_SPACE:
					if not MoveFeel.buffer_jump(world): Freerun.space_press(world, Time.get_ticks_msec())
				KEY_C: world.dash()
				KEY_H: world.mount_press()
				KEY_G: load("res://scripts/sim/player_sim.gd").set_fly(world, not world.P.fly)
				KEY_ESCAPE: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			return
		# O: mando (órdenes a tus hombres de la colina + mapa de guerra); 1-5 mientras está abierto (recruits.gd)
		if load("res://scripts/sim/recruits.gd").key(world, e.physical_keycode, -cam.global_transform.basis.z) == true:
			return
		match e.physical_keycode:
			KEY_B: Building.toggle_build(world)
			KEY_SPACE:
				if not MoveFeel.buffer_jump(world): Freerun.space_press(world, Time.get_ticks_msec())
			KEY_C: world.dash()
			KEY_H: world.mount_press()
			KEY_P: ui.open_pets(cam.global_position, -cam.global_transform.basis.z) # órdenes a tus mascotas (pet_orders.gd)
			KEY_E: world.interact()
			KEY_J: Projectiles.throw_weapon(world, cam.global_position, -cam.global_transform.basis.z) # lanzar el arma de la mano
			KEY_U: Projectiles.throw_item(world, cam.global_position, -cam.global_transform.basis.z) # lanzar una arrojadiza
			KEY_N: load("res://scripts/sim/player_sim.gd").toggle_sneak(world) # alternar agacharse (Z mantener)
			KEY_F: # con báculo: escudo del elemento; con espada: golpe potente
				if sword_in_hand():
					world.attack(true)
				else:
					_spells().cast(world, 3)
			KEY_ALT: Duel.kick(world)
			KEY_G: load("res://scripts/sim/player_sim.gd").set_fly(world, not world.P.fly)
			KEY_ESCAPE: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			KEY_Q: # espada: finta (cancela la preparación del golpe, melee.gd); báculo: siguiente elemento
				if sword_in_hand():
					load("res://scripts/sim/melee.gd").feint(world)
				else:
					_spells().cycle_el(world, 1)
			KEY_X: swap_hand()
			KEY_Z: # envainar / desenvainar (sheath.gd); volando, Z baja (Freerun.read_keys)
				if not world.P.fly:
					load("res://scripts/sim/sheath.gd").toggle(world)
			KEY_V: toggle_cam()
			KEY_F5: world.msg("Partida guardada" if ui.save_now() else "No se pudo guardar")
			KEY_F6: world.msg("Aspecto: " + HeroVisual.ElfSkin.cycle(saves_enabled)) # héroe o elfo (elf_skin.gd)
			KEY_F7: world.msg(HeroVisual.ElfSkin.toggle_helmet(saves_enabled)) # yelmo del elfo
			KEY_F8: load("res://scripts/sim/showcase.gd").run(world) # criaturas nuevas en fila, quietas (muestra)
			KEY_M: # envainar / desenvainar (solo el aspecto: hero_visual.gd)
				if world.P.eq.arma != null and world.P.hand == "arma":
					var sh := not bool(world.P.get_meta("sheathed", false))
					world.P.set_meta("sheathed", sh)
					world.msg("Envainas el arma" if sh else "Desenvainas el arma")
					load("res://scripts/audio/sfx.gd").play(world, "sheath_weapon" if sh else "draw_weapon", world.P.pos + Vector3(0, 1.1, 0))
			KEY_R: # a caballo: se encabrita y relincha, y el jinete alza la espada; si no, ulti (necesita el báculo)
				if not _rear_horse():
					_spells().cast(world, 2)
			KEY_Y: Interact.eat(world)
			KEY_T: Interact.use_item(world, "pocion")
			KEY_9: load("res://scripts/sim/player_horn.gd").blow(world, load("res://scripts/sim/player_horn.gd").fac_for(HeroVisual.ElfSkin.choice() != "")) # cuerno: llama a los tuyos, asusta a los débiles
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8: _spells().set_el(world, e.physical_keycode - KEY_1)


## Remote co-op players: one HeroVisual per remote (coat colour PAL[hashS(id)]), animated from their `st`.
func _sync_remotes() -> void:
	var rs: Dictionary = coop.remotes if coop != null else {}
	for id in rs:
		var r: Dictionary = rs[id]
		var v = remote_vis.get(id)
		if v == null:
			v = HeroVisual.new(r.color)
			add_child(v)
			remote_vis[id] = v
		var f: int = int(r.flags)
		var kinds: Array = Ref.t("KINDS")
		var mk: int = int(r.mk)
		var proxy := {"dead": 1.0 if f & Protocol.F_DEAD else 0.0, "hs": float(r.hs), "on_ground": bool(f & Protocol.F_GROUND),
			"swim": bool(f & Protocol.F_SWIM), "fly": bool(f & Protocol.F_FLY), "climb": bool(f & Protocol.F_CLIMB),
			"cast_t": 1.0 if f & Protocol.F_CAST else 0.0, "draw_t": 1.0 if r.dr else 0.0, "atk": null,
			"sneak": bool(f & Protocol.F_SNEAK), "fr": int(r.get("fr", 0)), "fk": Freerun.remote_k(r), # free-run pose (freerun.gd)
			"grd": false, "kick_t": 0.0, "stun": 0.0, # HeroVisual.state_of reads these (duel.gd); remotes send none yet
			"mount": {"kind": kinds[mk]} if mk >= 0 and mk < kinds.size() else null,
			"el": int(r.el) if int(r.el) >= 0 else 0, "hand": String(r.hd),
			"eq": {"arma": r.wa if r.wa != null else "puno", "baculo": r.wb if r.wb != null else "aprendiz"}}
		v.position = r.pos
		v.rotation.y = float(r.face)
		v.anim(proxy, world.T, 0.0)
	for id in remote_vis.keys():
		if not rs.has(id):
			remote_vis[id].queue_free()
			remote_vis.erase(id)


func _aim_build():
	return Building.aim_build(world, cam.global_position, -cam.global_transform.basis.z)


## Plan mode aims at blueprint pieces too (builders.gd).
func _aim_plan():
	if not Builders.plan_on(world):
		return _aim_build()
	return Builders.aim(world, cam.global_position, -cam.global_transform.basis.z)


## Mirrors built pieces into nodes and moves the build ghost.
func _sync_build() -> void:
	var ps: Dictionary = Building.pieces(world)
	for id in ps:
		if not piece_nodes.has(id):
			var n := BuildVisual.make(ps[id])
			add_child(n)
			piece_nodes[id] = n
	for id in piece_nodes.keys():
		if not ps.has(id):
			piece_nodes[id].queue_free()
			piece_nodes.erase(id)
	if ghost == null:
		ghost = BuildVisual.make_ghost()
		add_child(ghost)
	if world.bm.on:
		Building.update_target(world, _aim_build())
	else:
		world.bm.t = null
	Builders.update_target(world, _aim_plan() if world.bm.on and Builders.plan_on(world) else null)
	if bp_vis == null:
		bp_vis = load("res://scripts/game/blueprint_visual.gd").new()
		add_child(bp_vis)
	bp_vis.sync(world)
	BuildVisual.update_ghost(ghost, world.bm.t, Building.ghost(world.bm.t))


func _spells():
	return load("res://scripts/sim/spells.gd")


## Hay más jugadores en la sala: sin cámara lenta (combat_cine.gd).
func _coop_on() -> bool:
	return coop != null and coop.get("remotes") is Dictionary and not (coop.remotes as Dictionary).is_empty()


## toggleCam (mundo.html 1819): 3p ⇄ 1p, remembered like localStorage 'mundo-cam'
const CAM_PATH := "user://mundo-cam.txt"


func toggle_cam() -> void:
	world.P.cam = "1p" if world.P.cam == "3p" else "3p"
	if saves_enabled:
		var f := FileAccess.open(CAM_PATH, FileAccess.WRITE)
		if f:
			f.store_string(world.P.cam)


func _load_cam() -> void:
	if saves_enabled and FileAccess.file_exists(CAM_PATH) and FileAccess.get_file_as_string(CAM_PATH).strip_edges() == "1p":
		world.P.cam = "1p"


## swapHand (mundo.html ~1432): inventory_ops.gd swap_hand
## A melee weapon (not the staff) in hand: the mouse fights with the sword (melee.gd).
func sword_in_hand() -> bool:
	return world != null and String(world.P.hand) != "baculo"


## R a caballo (petición del usuario): el caballo se encabrita (oath_horse.gd act_rear, unos 2 s) y relincha; el
## jinete se queda quieto encima y levanta la espada (ride_motion.gd "rear" → rider_legs.gd). Solo aspecto local.
func _rear_horse() -> bool:
	var P = world.P
	if P.mount == null or P.mount.kind != "caballo" or not P.on_ground or mount_vis == null:
		return false
	if float(P.get_meta("rear_until", 0.0)) > world.T:
		return true
	var g = (mount_vis.get_meta("mm_extra", {}) as Dictionary).get("horse")
	if g == null:
		return false
	g.act_rear()
	P.set_meta("rear_until", world.T + 2.0)
	load("res://scripts/audio/sfx.gd").play(world, "neigh", P.pos)
	return true


func swap_hand() -> void:
	load("res://scripts/sim/inventory_ops.gd").swap_hand(world)


func _read_keys() -> void:
	if ui.blocks_game() or (planta_elf != null and planta_elf.menu_open): # reference clears held keys while a panel is open / paused
		world.input = {"fw": 0.0, "st": 0.0, "run": false, "up": false, "down": false, "crouch": false, "guard": false, "use": false}
		_duel_guard_tap = false
		return
	var fw := 0.0
	var st := 0.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP): fw += 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN): fw -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT): st += 1
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT): st -= 1
	if world.P.mount != null and float(world.P.get_meta("rear_until", 0.0)) > world.T:
		fw = 0.0 # encabritado: el caballo no avanza hasta volver a posar las manos
		st = 0.0
	world.input.fw = fw
	world.input.st = st
	# Mayús mantenida: correr (a caballo galopar, volando turbo) · Espacio: subir (volando / nadando) · Z: agacharse, bajar
	Freerun.read_keys(world, Input.is_physical_key_pressed(KEY_SPACE), Input.is_physical_key_pressed(KEY_SHIFT),
		Input.is_physical_key_pressed(KEY_Z), bool(ui.settings.get("crouch_toggle", false)))
	_apply_aurora_ground_input()
	world.input["use"] = Input.is_physical_key_pressed(KEY_E) # held E: force / open a prison cell (capture.gd)
	# duel (duel.gd, from Oathless): hold the right mouse button (or Ctrl / the mouse back button) to guard/parry
	world.input["atk"] = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not world.bm.on and sword_in_hand() # held slash → heavy
	world.input["guard_tap"] = _duel_guard_tap
	_duel_guard_tap = false
	world.input["guard"] = (Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and not world.bm.on and sword_in_hand()) or Input.is_physical_key_pressed(KEY_CTRL) or Input.is_mouse_button_pressed(MOUSE_BUTTON_XBUTTON1)


# Use the processed input for both outfits, independent of camera or body heading.
func _apply_aurora_ground_input() -> void:
	if planta_elf != null and planta_elf.loaded and planta_elf.selected and world.P.mount == null and not world.P.fly and not world.P.swim:
		# Preserve Freerun's hold/toggle setting; held Z must affect the real
		# player state, not just the visible animation. While held it wins over sprint.
		var armored_ground: bool = planta_elf.armored_ground_motion and world.P.cam != "1p"
		world.input["aurora_ground"] = armored_ground
		var sprint_input := Vector2(float(world.input.fw), float(world.input.st)).length_squared() > .01
		var elf_run := bool(world.input.run) and sprint_input and not bool(world.input.get("crouch",false))
		world.input["run"] = elf_run
		world.input["elf_stride"] = planta_elf.ground_pace(elf_run and not world.P.fr_tired and world.P.st > 2.0)
		if planta_elf.casting > 0.0:
			world.input.fw = 0.0
			world.input.st = 0.0
	else:
		world.input.erase("elf_stride")
		world.input.erase("aurora_ground")


func _process(delta: float) -> void:
	frames += 1
	var dt := minf(0.05, delta)
	if sfx != null and ui != null:
		sfx.menu = not ui.started # tema del menú hasta entrar en el mundo (music.gd)
	finish_terrain(false)
	finish_world(false)
	if _valley_enter_pending:
		_valley_enter_pending=false
		ui.start_game()
		world.msg("Planta 1 · El Valle de la Puerta | F9: cielo y luz")
	if not world.generated:
		_update_sky()
		_update_cam(dt)
		ui.refresh(world, "Generando el mundo…", dt)
		return
	if _loma_qa_pending:
		_loma_qa_pending=false
		var ok:bool=preload("res://landscape/valley_loma_qa.gd").run(self)
		if not ok or DisplayServer.get_name()=="headless":
			get_tree().quit(0 if ok else 4)
			return
	if armored_horse_playtest != null:
		if OS.get_cmdline_user_args().has("--aurora-duel"):
			if aurora_duel == null and ui.started and not world.has_meta("aurora_duel_attempted"):
				world.set_meta("aurora_duel_attempted", true)
				var trial: RefCounted = load("res://scripts/game/aurora_duel.gd").new()
				if trial.install(self):
					aurora_duel = trial
					_follow_cam.invalidate()
				else:
					push_error("Aurora duel failed to initialize")
		else:
			armored_horse_playtest.spawn(world)
	_read_keys()
	if not _warm_wait.is_empty() and frames % 15 == 0:
		_warm_poll()
	world.set_meta("hs_k", HeroVisual.HS_SCALE if hit_stop > 0 else 1.0) # the world and movement never slow down
	var previous: Vector3 = world.P.pos
	world.sim(dt * (cine.step(dt, _coop_on()) if cine != null else 1.0)) # cámara lenta de los remates (combat_cine.gd)
	if primordial_bear!=null: primordial_bear.tick(dt,previous)
	if valley_solidity != null: valley_solidity.tick(world,dt,previous)
	if valley_water_fx != null: valley_water_fx.tick(dt,world.events)
	MoveFeel.tick_buffer(world, dt) # un salto pulsado justo antes de tocar suelo sale al aterrizar
	hit_stop = maxf(0.0, hit_stop - dt)
	hs_clock += dt
	if frames % 20 == 0:
		if valley_enabled:
			valley_renderer.sync_gatherables(world)
			if berry_bushes != null: berry_bushes.sync()
		else: props.sync_removed(world)
	if saves_enabled:
		SaveGame.autosave_tick(world, dt, ui.started)
	if berry_bushes != null: berry_bushes.tick(dt) # matas que se abren y se sacuden al pasar (berry_bushes.gd)
	fx.update(world, dt, world.events)
	sfx.update(world, dt, world.events) # sounds from the same events + state (scripts/audio/sfx.gd)
	shake_a = maxf(shake_a, fx.take_shake())
	for ev in world.events:
		if ev.k == "shake":
			shake_a = maxf(shake_a, ev.a)
		elif ev.k == "land" and not ev.get("_net", false): # aterrizaje del jugador local (player_sim.gd)
			move_fx.land(fx, ev.p, float(ev.f))
			_dip_a = cam_land_dip * float(ev.f)
			_dip_t = 0.0
	var hs_req: float = HeroVisual.hit_stop_for(world.events, world.P)
	if hs_req > hit_stop:
		hit_stop += HeroVisual.hs_grant(hs_hist, hs_clock, hs_req - hit_stop)
	if hero:
		hero.feel(world.events, world.P)
	if cine != null:
		cine.read(world.events, world.P, _coop_on())
	if aurora_duel != null:
		aurora_duel.read_events(world.events)
	world.events.clear()
	_sync_creatures(dt)
	_sync_corpses(dt)
	_sync_loot()
	_sync_cells()
	_sync_gibs()
	_sync_hero(dt)
	move_fx.update(world, hero, fx, dt)
	_sync_build()
	_sync_remotes()
	_update_sky()
	_update_cam(dt)
	if valley_ambient_fauna!=null:
		valley_ambient_fauna.update_view(world.P.pos,cam.global_position,ui.started and not _valley_mine_inside)
	if valley_ambient_boar!=null:
		valley_ambient_boar.update_view(world.P.pos,cam.global_position,ui.started and not _valley_mine_inside,dt)
	if valley_livestock!=null:
		valley_livestock.update_view(world.P.pos,cam.global_position,ui.started and not _valley_mine_inside,dt)
	if valley_birds!=null:
		valley_birds.update_view(world.P.pos,cam.global_position,ui.started and not _valley_mine_inside,dt)
	ui.refresh(world, _prompt(), dt)
	if valley_loma != null and ui.started and OS.get_cmdline_user_args().has("--loma-capture"):
		preload("res://landscape/valley_loma_qa.gd").capture(self)

	if valley_enabled and ui.started and OS.get_cmdline_user_args().has("--captura-valle"):
		_valley_proof_frames+=1
		if _valley_proof_frames==150:
			var shot:=ProjectSettings.globalize_path("user://Valle-HUD.png")
			print("ELEMENTAL_HUD_CAPTURE ",get_viewport().get_texture().get_image().save_png(shot)," ",shot)
			get_tree().quit()
	if world.has_meta("travel_to"):
		_travel(int(world.get_meta("travel_to")))


## Gólem del portal (plantas.gd): guarda esta planta, pasa el jugador a la partida de la otra y recarga la escena.
func _travel(to: int) -> void:
	world.remove_meta("travel_to")
	if not Plantas.LIST.has(to):
		return
	if saves_enabled:
		SaveGame.save(world)
		var s = JSON.parse_string(FileAccess.get_file_as_string(Plantas.save_path()))
		if s is Dictionary:
			Plantas.carry(s, Plantas.save_path(to))
		Plantas.write_current(to)
	Plantas.arriving = to
	if coop != null:
		coop.leave_room()
	set_process(false)
	get_tree().reload_current_scene.call_deferred()


## Progreso REAL de la carga para la cinemática del menú (menu_cinematic.gd), 0..1: terreno (0.3), mundo generado
## con la partida cargada (0.45), decorado (0.1) y modelos de WARM_MODELS en segundo plano (0.15).
func load_progress() -> float:
	var k := 0.0
	if _terrain_task < 0 and (terrain_node != null or valley_renderer != null):
		k += 0.3
	if world != null and world.generated:
		k += 0.45
		if props != null:
			k += 0.1
		var n := WARM_MODELS.size()
		var left := 0.0
		for p in _warm_wait:
			var pr := []
			var st := ResourceLoader.load_threaded_get_status(p, pr)
			left += 1.0 - (float(pr[0]) if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS and not pr.is_empty() else 0.0)
		k += 0.15 * (1.0 - left / maxf(1.0, float(n)))
	return clampf(k, 0.0, 1.0)


## Recoge los modelos de WARM_MODELS que ya terminaron de cargarse (load_threaded_get no espera si están listos).
func _warm_poll() -> void:
	for p in _warm_wait.duplicate():
		var st := ResourceLoader.load_threaded_get_status(p)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			_warm.append(ResourceLoader.load_threaded_get(p))
			_warm_wait.erase(p)
		elif st != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_warm_wait.erase(p)


## Performance: tiny parts of a creature (eyes, teeth, claws, buckles: under SMALL_SHADOW m across at its size)
## cast no shadow. Every caster is drawn again for each shadow split; those shadows are a few pixels anyway.
const SMALL_SHADOW := 0.3
## Parts under DETAIL_MAX m are not drawn (nor their outline and shadow passes) past DETAIL_RANGE_K x their size
## (about 1.5 px at 720p, FOV 62), never closer than DETAIL_MIN_RANGE. A far dwarf warband was ~75 parts each,
## ~3.5 draw calls per part.
const DETAIL_MAX := 0.6
const DETAIL_RANGE_K := 400.0
const DETAIL_MIN_RANGE := 40.0


func _trim_shadows(v: Node3D, sc: float) -> void:
	for g in v.find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		if gi is MeshInstance3D and (gi as MeshInstance3D).mesh != null:
			var ab: AABB = (gi as MeshInstance3D).get_aabb()
			var s: Vector3 = gi.global_transform.basis.get_scale() if gi.is_inside_tree() else Vector3.ONE
			if ab.size.x * absf(s.x) * sc < SMALL_SHADOW and ab.size.y * absf(s.y) * sc < SMALL_SHADOW and ab.size.z * absf(s.z) * sc < SMALL_SHADOW:
				gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var big: float = maxf(ab.size.x * absf(s.x), maxf(ab.size.y * absf(s.y), ab.size.z * absf(s.z))) * sc
			if big < DETAIL_MAX and gi.visibility_range_end <= 0.0:
				gi.visibility_range_end = maxf(DETAIL_MIN_RANGE, big * DETAIL_RANGE_K)
				gi.visibility_range_end_margin = 4.0


## Animation detail by distance to the camera: 1 = every frame, else every n-th frame.
const ANIM_LOD := [[40.0, 1], [80.0, 2], [1e9, 4]]


## Rendimiento: fuera del encuadre una criatura se posa cada OFF_LOD fotogramas (su sombra aún puede asomar, por eso
## no se para del todo); un jefe fuera de cámara, cada 2 (salvo echando fuego: el chorro sigue a la boca).
const OFF_LOD := 4


func _anim_lod(o: Dictionary, cam_p: Vector3, fr: Array = [], rad: float = 0.0) -> int:
	if o.tame or o.ridden or o.has("wrides") or o.has("wrider") or o.has("hrides") or o.has("hrider") or o.has("swr") or o.has("swrider"): # monturas y jinetes siempre animados
		return 1
	var off := false
	for pl in fr: # planos del encuadre (normales hacia fuera): fuera si la esfera queda entera al otro lado de uno
		if (pl as Plane).distance_to(o.pos) > rad:
			off = true
			break
	if o.boss:
		var br = o.get("br")
		return 2 if off and not (br is Dictionary and br.get("on", false)) else 1
	var d2: float = cam_p.distance_squared_to(o.pos)
	var k := 1
	for r in ANIM_LOD:
		if d2 < r[0] * r[0]:
			k = int(r[1])
			break
	return maxi(k, OFF_LOD) if off else k


## Radio de la esfera que envuelve el modelo (para _anim_lod), medido una vez al crearlo y guardado en el visual.
func _vis_rad(v: Node3D) -> float:
	if v.has_meta("vrad"):
		return float(v.get_meta("vrad")) * absf(v.scale.x)
	var r := 1.5
	for g in v.find_children("*", "MeshInstance3D", true, false):
		var mi := g as MeshInstance3D
		if mi.mesh != null:
			var ab: AABB = mi.get_aabb()
			var ab2: AABB = (v.global_transform.affine_inverse() * mi.global_transform) * ab # en unidades del modelo
			r = maxf(r, maxf(ab2.position.length(), ab2.end.length()))
	r += 1.0 # margen: el clip puede sacar alas, colas o armas un poco más allá de la pose de reposo
	v.set_meta("vrad", r)
	return r * absf(v.scale.x)


func _sync_creatures(dt: float) -> void:
	var seen := {}
	var cam_p: Vector3 = cam.global_position if cam != null and cam.is_inside_tree() else world.P.pos
	var fr: Array = cam.get_frustum() if cam != null and cam.is_inside_tree() else []
	var built := 0 # rendimiento: como mucho 2 modelos nuevos por fotograma (un grupo de 17 orcos a la vez costaba 50-70 ms de golpe)
	for o in world.ents:
		seen[o.id] = true
		var v = visuals.get(o.id)
		# La simulación sigue activa. Se evita preparar o animar los modelos de la nueva fauna desde otra comarca.
		if o.has("fauna_valle") and not o.tame and not o.ridden and not o.dead:
			var cutoff := 232. if v!=null and v.visible else 196.
			if cam_p.distance_squared_to(o.pos)>cutoff*cutoff:
				if v!=null: v.hide()
				if overlays.has(o.id): overlays[o.id].hide()
				continue
		if v == null:
			if built >= 2:
				continue # aparece en los próximos fotogramas; seen ya evita que se trate como desaparecida
			built += 1
			v = CreatureVisual.new()
			if o.get("aurora_duel", false):
				v.set_meta("aurora_duel", true)
			v.set_meta("coat_id", String(o.id)) # color del wyvern gris (storm_wyvern_rig.gd)
			if o.get("oso_primordial",false): v.set_meta("oso_primordial",true)
			# The V2 lobo is chosen once at spawn. Bosses, pets and mount visuals keep their original rig.
			if valley_enabled and o.kind=="lobo" and not o.tame and not o.ridden and not o.boss and o.get("owner")==null and not o.has("wrider") and not o.has("wrides"):
				v.set_meta("wolf_v2_wild",true)
			ValleyFaunaLook.setup(v, o.kind, valley_enabled)
			if o.get("oso_primordial",false): preload("res://landscape/primordial_bear.gd").aging(v)
			add_child(v)
			visuals[o.id] = v
			_trim_shadows(v, float(o.vscale))
		var boss_dead: bool = o.boss and o.dead
		v.visible = not o.ridden and (not boss_dead or (v.has_meta("dragon_glb") and
			CreatureVisual.DragonRig.death_visible(v)))
		# AI LOD (mobs.gd _lod_k): a creature that skipped its think this frame is drawn where its velocity carries it
		var ldt: float = float(o.get("ldt", 0.0))
		var at_p: Vector3 = o.pos if ldt <= 0.0 else o.pos + Vector3(float(o.vx) + float(o.kx), 0.0, float(o.vz) + float(o.kz)) * ldt
		v.position = at_p
		v.rotation.y = o.rot_y
		v.scale = Vector3.ONE * o.vscale
		v.set_flash(o.flash, o.col)
		load("res://scripts/game/diplomacy_visual.gd").apply(v, o, world)
		# animation LOD (performance): far creatures pose every ANIM_LOD frames with the summed dt and keep the
		# pose offset (lying, sitting) in between; bosses and anything close always animate
		var lk := _anim_lod(o, cam_p, fr, _vis_rad(v) if not fr.is_empty() else 0.0)
		v.lod_dt += dt
		if lk <= 1 or (frames + int(v.lod_seed)) % lk == 0:
			var draw_o: Dictionary = o
			if o.has("hrider") and not o.tame: # silla y brida visibles en el caballo de patrulla
				draw_o = o.duplicate()
				draw_o.tame = true
			v.anim(draw_o, o.mv * (0.6 if o.kind == "alfa" else 1.0), world.T, v.lod_dt)
			if v.has_meta("retrim"): # anim() rebuilt the model (level / element look): trim the new parts
				v.remove_meta("retrim")
				_trim_shadows(v, 1.0) # v.scale already holds o.vscale
			v.lod_dt = 0.0
			v.lod_off = v.position - at_p
		else:
			v.position = at_p + v.lod_off
		if o.get("aurora_duel", false):
			preload("res://scripts/game/aurora_duel_foe.gd").draw(v, o)
		if valley_enabled and o.kind=="oso" and o.has("fauna_valle") and not o.get("oso_primordial",false):
			preload("res://scripts/game/bear_rig.gd").fit_wild_ground(v,o,world.ground_at,dt)
		v.set_meta("ent", o) # _to_corpse reads its final hp (a kill removes it in the same tick)
		# overlay is a sibling (models may rebuild their children); same transform as o.g
		var ov = overlays.get(o.id)
		if ov == null:
			ov = MobOverlay.new()
			ov.setup(o)
			add_child(ov)
			overlays[o.id] = ov
		ov.visible = v.visible and not boss_dead
		ov.position = at_p
		ov.scale = Vector3.ONE * o.vscale
		if ov.visible:
			ov.update(o, world.P.pos, _pet_label(o) if o.tame else "")
	for id in visuals.keys():
		if not seen.has(id):
			if not _to_corpse(visuals[id]):
				visuals[id].queue_free()
			visuals.erase(id)
			if overlays.has(id):
				overlays[id].queue_free()
				overlays.erase(id)


## A killed enemy's body stays: it falls over and lies there, then sinks into the ground.
## Only for a death (last seen hp <= 0), not a despawn; wildlife natural deaths already leave a carcass (wild_fx.gd).
func _to_corpse(v) -> bool:
	var o = v.get_meta("ent", null)
	if not v.visible or o == null or float(o.hp) > 0.0 or o.get("tame", false):
		return false
	if world.P.pos.distance_to(v.position) > 150.0:
		return false
	for c in world.carcasses:
		if absf(float(c.x) - v.position.x) < 0.6 and absf(float(c.z) - v.position.z) < 0.6:
			return false
	var spider: bool = v.has_meta("spider_glb")
	var dragon: bool = v.has_meta("dragon_glb")
	var orc_rig: bool = v.has_meta("orc_glb")
	var dwarf_rig: bool = v.has_meta("dwarf_glb")
	var elf_rig: bool = v.has_meta("elf_glb")
	var wraith: bool = v.has_meta("wraith_glb")
	var clip: bool = spider or dragon or orc_rig or dwarf_rig or elf_rig or wraith or v.has_meta("wolf_glb")
	if int(o.get("parts", 0)) & 4: # decapitado en el golpe que lo mató: el cuerpo cae sin cabeza (dismember.gd)
		v._cut_parts(int(o.parts), v.get_meta("mm_extra", {}))
	if o.has("wrides"): # muerto en la silla de un lobo: cae al suelo (wolf_riders.gd)
		v.position.y = world.ground_at(v.position.x, v.position.z, (o.get("pos", v.position) as Vector3).y)
		v.rotation = Vector3(0.0, v.rotation.y, 0.0)
	if orc_rig: # the new orc falls with its own death clip (orc_rig.gd)
		load("res://scripts/game/orc_rig.gd").die(v)
	elif dwarf_rig:
		load("res://scripts/game/dwarf_rig.gd").die(v)
	elif elf_rig:
		load("res://scripts/game/elf_rig.gd").die(v)
	elif wraith: # el jinete espectral se desploma en el suelo, aunque muriera en la silla (shadow_rig.gd)
		v.position.y = (o.get("pos", v.position) as Vector3).y
		load("res://scripts/game/shadow_rig.gd").die(v)
	elif dragon:
		v.anim(o, 0.0, world.T, 0.0)
	elif spider:
		load("res://scripts/game/spider_rig.gd").die(v)
		var at: Vector3 = o.get("pos", v.position)
		v.position.y = at.y
		if not o.has("dg") and float(o.get("y", 0.0)) > 0.0:
			v.position.y = world.ground_at(at.x, at.z, at.y)
	elif clip:
		load("res://scripts/game/wolf_rig.gd").die(v)
	elif v.anim_player != null:
		v.anim_player.pause() # rigs: freeze the last pose
	v.set_flash(0.0, "#ffffff")
	var side := 1.0 if (hash(v.get_instance_id()) & 1) == 0 else -1.0
	corpses.append({"n": v, "t": 0.0, "side": side, "z0": v.rotation.z, "x0": v.rotation.x, "y0": v.position.y, "sc": v.scale.x, "clip": clip})
	if not clip: # las criaturas con muerte horneada (clip) caen con su animación; el resto sale despedido
		Ragdoll.init(corpses[-1], o, world)
	while corpses.size() > CORPSE_MAX:
		var old: Dictionary = corpses.pop_front()
		(old.n as Node3D).queue_free()
	return true


func _sync_corpses(dt: float) -> void:
	for i in range(corpses.size() - 1, -1, -1):
		var c: Dictionary = corpses[i]
		var n: Node3D = c.n
		if Ragdoll.step(c, dt, world): # aún vuela (ragdoll.gd); al aterrizar sigue el tumbado de abajo
			continue
		c.t += dt
		var t: float = c.t
		var k := clampf(t / 0.55, 0.0, 1.0)
		k = k * k # falls faster as it goes (gravity), then a small bounce
		var bounce := sin(clampf((t - 0.55) / 0.25, 0.0, 1.0) * PI) * 0.08
		var sink := clampf((t - CORPSE_LIE) / CORPSE_SINK, 0.0, 1.0) * 1.4 * float(c.sc)
		if c.get("clip", false):
			if n.has_meta("dragon_glb"):
				n.anim(n.get_meta("ent"), 0.0, world.T, dt)
			elif n.has_meta("spider_glb"):
				load("res://scripts/game/spider_rig.gd").animate(n, {}, 0.0, dt)
			elif n.has_meta("orc_glb"):
				load("res://scripts/game/orc_rig.gd").animate(n, {"hp": 0.0}, 0.0, dt)
			elif n.has_meta("dwarf_glb"):
				load("res://scripts/game/dwarf_rig.gd").animate(n, {"hp": 0.0}, 0.0, dt)
			elif n.has_meta("elf_glb"):
				load("res://scripts/game/elf_rig.gd").animate(n, {"hp": 0.0}, 0.0, dt)
			elif n.has_meta("wraith_glb"):
				load("res://scripts/game/shadow_rig.gd").animate(n, {"hp": 0.0}, 0.0, dt)
			else:
				load("res://scripts/game/wolf_rig.gd").animate(n, {}, 0.0, 0.0, dt)
				n.rotation.x = lerpf(float(c.x0), 0.0, k)
			n.position.y = float(c.y0) - sink
		else:
			n.rotation.z = lerpf(float(c.z0), float(c.side) * 1.45, k) - float(c.side) * bounce
			n.rotation.x = lerpf(float(c.x0), 0.0, k)
			n.position.y = float(c.y0) + 0.22 * float(c.sc) * k - sink
		if t > CORPSE_LIE + CORPSE_SINK:
			n.queue_free()
			corpses.remove_at(i)


## Prison cells (capture.gd): a ring of iron bars with a roof ring; the door bars hide while it is open.
func _sync_cells() -> void:
	var C: Array = load("res://scripts/sim/capture.gd").cells(world)
	while cell_nodes.size() > C.size(): # a new world / a reloaded game
		(cell_nodes.pop_back() as Node3D).queue_free()
	while cell_nodes.size() < C.size():
		cell_nodes.append(_build_cage(C[cell_nodes.size()]))
	for i in C.size():
		var n: Node3D = cell_nodes[i]
		for b in n.get_meta("door"):
			(b as Node3D).visible = not bool(C[i].open)


func _build_cage(c: Dictionary) -> Node3D:
	var Cap = load("res://scripts/sim/capture.gd")
	var root := Node3D.new()
	root.name = "Cage"
	root.position = Vector3(float(c.x), float(c.y), float(c.z))
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color("#3a342e")
	iron.metallic = 0.7
	iron.roughness = 0.5
	var bar := CylinderMesh.new()
	bar.top_radius = 0.05
	bar.bottom_radius = 0.05
	bar.height = 2.3
	bar.radial_segments = 6
	var door: Array = []
	var n: int = Cap.CELL_POSTS * 2
	for k in n:
		var a: float = float(c.da) + (k * 0.5 - (Cap.DOOR_POSTS - 1) * 0.5) * TAU / Cap.CELL_POSTS
		var mi := MeshInstance3D.new()
		mi.mesh = bar
		mi.material_override = iron
		mi.position = Vector3(sin(a) * Cap.CELL_R, 1.15, cos(a) * Cap.CELL_R)
		root.add_child(mi)
		if k < Cap.DOOR_POSTS * 2 - 1:
			door.append(mi)
	for h in [0.15, 2.25]:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = Cap.CELL_R - 0.06
		tm.outer_radius = Cap.CELL_R + 0.06
		tm.rings = 24
		tm.ring_segments = 6
		ring.mesh = tm
		ring.material_override = iron
		ring.position.y = h
		root.add_child(ring)
	root.set_meta("door", door)
	add_child(root)
	return root


## Fallen limbs (dismember.gd): a capsule for an arm or legs (with the blade for the weapon arm), a ball for a head.
func _sync_gibs() -> void:
	var G: Array = load("res://scripts/sim/dismember.gd").gibs(world)
	var seen := {}
	for g in G:
		var key: int = int(g.get("gid", 0))
		seen[key] = true
		var m = gib_nodes.get(key)
		if m == null:
			m = _build_gib(g)
			add_child(m)
			gib_nodes[key] = m
		m.position = g.pos
		m.rotation = g.rot
	for key in gib_nodes.keys():
		if not seen.has(key):
			gib_nodes[key].queue_free()
			gib_nodes.erase(key)


func _build_gib(g: Dictionary) -> Node3D:
	var sc: float = float(g.get("sc", 1.0))
	if int(g.part) == 4 and not bool(g.get("ichor", false)): # una cabeza de verdad (gib_head.gd)
		return load("res://scripts/game/gib_head.gd").build(String(g.get("kind", "")), sc)
	var mi := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(String(g.get("col", "#888888"))).darkened(0.15)
	if bool(g.get("ichor", false)):
		mat.albedo_color = Color("#101014")
		mat.emission_enabled = true
		mat.emission = Color("#3a5aa8")
		mat.emission_energy_multiplier = 0.3
	if int(g.part) == 4:
		var sm := SphereMesh.new()
		sm.radius = 0.17 * sc
		sm.height = 0.34 * sc
		mi.mesh = sm
	else:
		var cm := CapsuleMesh.new()
		cm.radius = (0.11 if int(g.part) == 8 else 0.08) * sc
		cm.height = (0.8 if int(g.part) == 8 else 0.6) * sc
		mi.mesh = cm
	mi.material_override = mat
	var stump := MeshInstance3D.new() # the cut: dark red end
	var sm2 := SphereMesh.new()
	sm2.radius = 0.07 * sc
	sm2.height = 0.1 * sc
	stump.mesh = sm2
	var sr := StandardMaterial3D.new()
	sr.albedo_color = Color("#1a1a2e") if bool(g.get("ichor", false)) else Color("#5a0606")
	stump.material_override = sr
	stump.position.y = 0.3 * sc if int(g.part) != 4 else -0.15 * sc
	mi.add_child(stump)
	if bool(g.get("weapon", false)): # the weapon arm takes its blade along
		var bl := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.07, 0.9, 0.02) * sc
		bl.mesh = bm
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = Color("#9aa0a8")
		bmat.metallic = 0.8
		bmat.roughness = 0.3
		bl.material_override = bmat
		bl.position = Vector3(0, -0.55 * sc, 0.12 * sc)
		bl.rotation.x = PI / 2
		mi.add_child(bl)
	return mi


## petLabel(o): "Tu lobo" / "Lobo de <name>" (co-op)
func _pet_label(o: Dictionary) -> String:
	if o.has("rec"): # hill-town recruits: name and order (recruits.gd)
		var rl = load("res://scripts/sim/recruits.gd").label(world, o)
		if rl is String:
			return rl
	if coop != null and Coop.is_online(world):
		return coop.pet_label(o)
	return "Tu " + String(Ref.mob(o.kind).n).to_lower()


func _sync_loot() -> void:
	var seen := {}
	for l in world.loot:
		seen[l.id] = true
		var m = loot_nodes.get(l.id)
		if m == null:
			m = MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.22
			sm.height = 0.44
			sm.radial_segments = 4
			sm.rings = 2
			m.mesh = sm
			var mat := StandardMaterial3D.new()
			var c := Color(Ref.t("ITEMS")[l.item].c)
			mat.albedo_color = c
			mat.emission_enabled = true
			mat.emission = c * 0.8
			m.material_override = mat
			add_child(m)
			loot_nodes[l.id] = m
		m.position = Vector3(l.x, l.y + sin(world.T * 3 + l.x) * 0.12, l.z)
		m.rotation.y += 0.033
	for id in loot_nodes.keys():
		if not seen.has(id):
			loot_nodes[id].queue_free()
			loot_nodes.erase(id)


## First-person viewmodel: the (headless, legless) body is drawn FP_RAISE m higher and FP_BACK m behind
## the true spot, so the shoulders sit just under the eye and the guard, swings and parries are on screen.
const FP_RAISE := 0.2 # VRM hero (hero_clips.gd fp_rest): the guard sits below the eye already
const FP_BACK := 0.1
func _sync_hero(dt: float) -> void:
	var P = world.P
	hero.position = P.pos
	if P.swim:
		hero.position.y -= 1.07 if P.cam == "1p" and P.dead <= 0 else 0.4 # primera persona: el ojo baja de 1,62 a 0,55 m (_update_cam), los hombros con él
	hero.rotation.y = P.vis_rot
	if String(P.cap) == "drag": # knocked out across an orc's shoulders (capture.gd): lying crosswise, hips on its neck
		var sh = load("res://scripts/sim/capture.gd").shoulder_of(world, P.pos)
		if sh != null:
			hero.rotation.y = float(sh.rot_y) + PI * 0.5
			hero.position -= Vector3(cos(float(sh.rot_y)), 0, -sin(float(sh.rot_y))) * 0.12 # the lying hero's middle (hips), not its feet's end, on the neck
	if P.mount != null:
		if mount_vis == null or mount_vis_kind != P.mount.kind:
			if mount_vis:
				mount_vis.queue_free()
			mount_vis = CreatureVisual.new()
			mount_vis.set_meta("coat_id", String(P.mount.id))
			ValleyFaunaLook.setup(mount_vis, P.mount.kind, valley_enabled)
			add_child(mount_vis)
			mount_vis_kind = P.mount.kind
		# mountVis: scale (sc||1)*1.3; seatRider: hero y += seat, translateZ(-back)
		var msc = Ref.mob(P.mount.kind).get("mount_sc", Ref.mob(P.mount.kind).get("sc", 1)) # oso: wild bears are huge (wild_kinds.gd), the mount keeps its size
		mount_vis.scale = Vector3.ONE * float(msc) * 1.3
		mount_vis.position = P.pos
		mount_vis.rotation.y = P.vis_rot
		var wob := {"wob": 0.0, "pose": 0}
		if P.mount.kind == "caballo": # the horse's own coat, its saddle, legs tucked in a jump (oath_horse.gd)
			wob.merge({"id": P.mount.id, "tame": true, "air": not P.on_ground, "mounted_visual": true})
			if P.mount.id == "horse4_aurora_playtest" and not OS.get_cmdline_user_args().has("--caballo-giro-base"):
				wob["mounted_turn_rate"] = P.turn_v
		var wy: bool = P.mount.kind == "wyvern_gris" # vuela: su rig lee la altura sobre el suelo (o.y), no las patas
		if wy:
			wob.merge({"id": P.mount.id, "tame": true, "hp": 1.0, "y": load("res://scripts/sim/wyvern_ride.gd").height(world)})
		mount_vis.anim(wob, P.hs if (P.on_ground or wy) else 0.0, world.T, dt)
		if not P.on_ground and not wy:
			mount_vis.air_pose()
		var M: Dictionary = CreatureVisual.mount_fit(P.mount.kind) # Ref.mount + GLB bear rider fit
		hero.position.y += float(M.seat)
		hero.position -= Vector3(sin(P.vis_rot), 0, cos(P.vis_rot)) * float(M.get("back", 0))
		# el jinete sube, baja y se mece con el lomo del caballo (ride_motion.gd); su postura, en rider_legs.gd
		var rm: Dictionary = load("res://scripts/game/ride_motion.gd").horse(mount_vis) if P.mount.kind == "caballo" else {}
		if rm.has("off"):
			hero.position += rm.off
		hero.set_meta("ride_m", rm)
	elif mount_vis:
		mount_vis.queue_free()
		mount_vis = null
	if P.cam == "1p" and P.dead <= 0: # first person: lift the body under the eye so the hands and blade sit in view
		hero.position += Vector3(0, FP_RAISE, 0) - Vector3(sin(P.yaw), 0, cos(P.yaw)) * FP_BACK
	hero.model.vrm_char = String(ui.settings.get("modelo", "heroe")) # Opciones → Gráficos → Modelo del héroe (hero_vrm.gd CHARS)
	hero.anim(P, world.T, dt)
	if planta_elf != null: planta_elf.tick(hero, P, world.input, dt)
	if armored_horse_playtest!=null:armored_horse_playtest.ride_state(self,dt)


## updateSky + updateWeather's visual part (values from weather.gd sky()/info())
func _apply_valley_light(index:int) -> void:
	valley_mode=index
	if _valley_mine_inside: return # Guarda el ajuste de cielo para al salir de la mina.
	ValleySky.apply(valley_sky,index)
	load("res://landscape/valley_night.gd").capture(self) # la noche parte del preset recién puesto
	if valley_renderer!=null: valley_renderer.apply_atmosphere(index)
	if ui!=null: sun.shadow_enabled=int(ui.settings.get("shadows",2))>0

func _update_sky() -> void:
	if valley_enabled:
		cam.far=maxf(cam.far,1500.)
		if _valley_mine_view!=null:
			var inside:=not ValleyDungeons.at(world,world.P.pos).is_empty()
			if inside!=_valley_mine_inside:
				_valley_mine_inside=inside
				valley_renderer.visible=not inside
				if inside:
					env.volumetric_fog_enabled=false
					env.fog_mode=Environment.FOG_MODE_DEPTH
					env.fog_density=.50
					_valley_mine_view.mood(self)
				else:
					env.fog_mode=Environment.FOG_MODE_EXPONENTIAL
					_apply_valley_light(valley_mode)
		if not _valley_mine_inside: load("res://landscape/valley_night.gd").tick(self) # noche del valle (reloj del juego)
		if valley_weather != null: # aspecto del clima (valley_weather.gd)
			if _valley_mine_inside: valley_weather.hide_all()
			else: valley_weather.apply(minf(.05, get_process_delta_time()))
		return
	var sk: Dictionary = Weather.sky(world)
	var wx: Dictionary = world.get_meta("wx_out") if world.has_meta("wx_out") else Weather.info(world)
	var sd: Vector3 = sk.sun_dir
	sun.look_at_from_position(world.P.pos + sd * 110, world.P.pos, Vector3.UP if absf(sd.y) < 0.99 else Vector3.RIGHT)
	sun.light_color = sk.sun_color
	sun.light_energy = float(sk.sun_intensity) * float(wx.sun_mul) / 3.1 + 0.05
	sun.shadow_enabled = sk.sun_shadow and int(ui.settings.shadows) > 0 # Opciones: sombras desactivadas
	env.ambient_light_energy = float(sk.hemi_intensity) * float(wx.hemi_mul) + float(wx.hemi_add)
	var fog: Color = sk.fog_color
	env.fog_light_color = fog.lerp(wx.fog_tint, float(wx.fog_tint_k))
	var vd := float(ui.settings.view_dist) # Opciones: distancia de visión
	env.fog_depth_begin = float(wx.fog_near) * vd
	env.fog_depth_end = float(wx.fog_far) * vd
	if toon == null: # estilo clásico
		env.ambient_light_energy += 0.45 * (1.0 - float(sk.day))
	_anime_mood(sk)
	if props != null:
		props.set_tree_far(env.fog_depth_end + 40.0) # tree tiles past the fog are not drawn (world_props.gd)
	rain.emitting = wx.rain_visible or wx.snow_visible
	rain.position = world.P.pos + Vector3(0, 10, 0)
	# clima realista: el viento inclina la lluvia y arrastra la nieve
	var wd: Vector2 = wx.get("wind_dir", Vector2.ZERO)
	var wv := Vector3(wd.x, 0, wd.y) * float(wx.get("wind", 0.0))
	var bz := float(wx.get("blizzard", 0.0))
	if wx.snow_visible:
		rain.gravity = Vector3(0, -2.6, 0) + wv * (2.0 + bz * 14.0)
		rain.color = Color(1, 1, 1, float(wx.snow_opacity))
	else:
		var sl := float(wx.get("sleet", 0.0)) # aguanieve: gotas más lentas y blanquecinas
		rain.gravity = Vector3(0, lerpf(-30.0, -14.0, sl), 0) + wv * 9.0
		rain.color = Color(0.7, 0.8, 1, float(wx.rain_opacity)).lerp(Color(0.92, 0.95, 1.0, float(wx.rain_opacity) * 1.4), sl)
	var sand := float(wx.get("sand", 0.0))
	var hail := float(wx.get("hail", 0.0))
	dust.emitting = sand > 0.05 or bz > 0.05 or hail > 0.05
	if dust.emitting:
		if hail > sand and hail > bz: # granizo: bolitas blancas que caen rápido
			dust.position = world.P.pos + Vector3(0, 14, 0)
			dust.direction = Vector3.DOWN
			dust.gravity = Vector3(0, -40, 0) + wv * 6.0
			dust.color = Color(0.95, 0.97, 1.0, hail * 0.9)
		else:
			dust.position = world.P.pos + Vector3(0, 4, 0) - wv * 14.0 # sale a barlovento y cruza delante
			dust.direction = wv.normalized() if wv.length() > 0.01 else Vector3.RIGHT
			dust.gravity = wv * 22.0 + Vector3(0, -0.4, 0)
			dust.color = Color(0.5, 0.33, 0.17, sand * 0.8) if sand >= bz else Color(1, 1, 1, bz * 0.7) # arena marrón
	_update_bolt(wx)
	_update_tornado(wx)
	_update_ground(wx)
	if wx.snow_visible: # copos de verdad (no rayas): nacen a tu altura para que se vean caer alrededor
		if rain.mesh != flake:
			rain.mesh = flake
			rain.emission_box_extents = Vector3(22, 7, 22)
			rain.lifetime = 3.5 # los copos caen despacio
			rain.initial_velocity_min = 0.3
			rain.initial_velocity_max = 1.2
		rain.position = world.P.pos + Vector3(0, 6, 0)
	elif rain.mesh != drop_mesh:
		rain.mesh = drop_mesh
		rain.emission_box_extents = Vector3(20, 5, 20)
		rain.lifetime = 0.8
		rain.initial_velocity_min = 10.0
		rain.initial_velocity_max = 14.0
	var dvn = get_node_or_null("DungeonVisual")
	if dvn != null:
		dvn.mood(self) # underground: no sun, dark warm fog (va al final: también apaga lluvia y polvo)

## Rayo visible: zigzag desde las nubes hasta el punto donde cae (weather.gd _strike), con ramas cortas.
func _update_bolt(wx: Dictionary) -> void:
	var st := float(wx.get("strike_t", 0.0))
	if st <= 0.0:
		bolt.visible = false
		_bolt_at = Vector3.INF
		return
	var at: Vector3 = wx.get("strike", Vector3.ZERO)
	bolt.visible = fmod(st, 0.12) > 0.03 # parpadea como un rayo de verdad
	if at == _bolt_at:
		return
	_bolt_at = at
	bolt_mesh.clear_surfaces()
	bolt_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := at + Vector3(randf_range(-20, 20), 120, randf_range(-20, 20))
	var pts: Array = [top]
	for i in range(1, 15):
		var k := i / 14.0
		pts.append(top.lerp(at, k) + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4)) * (1.0 - k * 0.8))
	pts[pts.size() - 1] = at
	_bolt_strip(pts, 0.45)
	for b in 3: # ramas
		var s: int = randi_range(2, 9)
		var p0: Vector3 = pts[s]
		var dirv := Vector3(randf_range(-1, 1), -1.2, randf_range(-1, 1)).normalized()
		var br: Array = [p0]
		for j in 4:
			br.append(br[j] + dirv * randf_range(5, 9) + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2)))
		_bolt_strip(br, 0.2)
	bolt_mesh.surface_end()


func _bolt_strip(pts: Array, wdt: float) -> void:
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		for side in [Vector3(wdt, 0, 0), Vector3(0, 0, wdt)]: # dos cintas cruzadas: se ve desde cualquier lado
			bolt_mesh.surface_add_vertex(a - side)
			bolt_mesh.surface_add_vertex(a + side)
			bolt_mesh.surface_add_vertex(b + side)
			bolt_mesh.surface_add_vertex(a - side)
			bolt_mesh.surface_add_vertex(b + side)
			bolt_mesh.surface_add_vertex(b - side)


## Nieve cuajada, suelo mojado y charcos: segunda pasada sobre el material que tenga el terreno (estándar o anime).
func _update_ground(wx: Dictionary) -> void:
	if terrain_node == null:
		return
	if ground_mat == null:
		ground_mat = ShaderMaterial.new()
		var gs := Shader.new()
		gs.code = GROUND_WX_SHADER
		ground_mat.shader = gs
	var m := terrain_node.get_active_material(0)
	var sn := float(wx.get("snow_ground", 0.0))
	var wt := float(wx.get("wet_ground", 0.0))
	if m != null and m != ground_mat:
		var want: Material = ground_mat if (sn > 0.005 or wt > 0.005) else null
		if m.next_pass != want:
			m.next_pass = want
	ground_mat.set_shader_parameter("snow", sn)
	ground_mat.set_shader_parameter("wet", wt)
	ground_mat.set_shader_parameter("rain", clampf(float(wx.get("rain_opacity", 0.0)) * 2.4, 0.0, 1.0))
	ground_mat.set_shader_parameter("t", world.T)
	if fx != null and fx.sky != null:
		fx.sky.set_ice(float(wx.get("ice", 0.0)), sn)


func _update_tornado(wx: Dictionary) -> void:
	var tr: Array = wx.get("tornado", [])
	if tr.size() < 3 or float(tr[2]) <= 0.01:
		tornado.visible = false
		tornado_dust.emitting = false
		return
	tornado.visible = true
	tornado_dust.emitting = true
	var x := float(tr[0])
	var z := float(tr[1])
	tornado.position = Vector3(x, Terrain.ground(x, z) - 1.0, z)
	tornado.rotation.y += get_process_delta_time() * 2.5
	tornado_mat.set_shader_parameter("t", world.T)
	tornado_mat.set_shader_parameter("a", float(tr[2]) * 0.9)


var _forest_k := 0.0 # densidad de bosque alrededor de la cámara, suavizada (niebla del bosque)
const NIGHT_FILL := 1.1 # luz de ambiente extra de noche: se ve el suelo y a quién tienes delante
const NIGHT_EXPOSURE := 1.0 # exposición de noche (de día, la de fx_sky.gd)
const FOG_DESERT := Color("#e2cba2") # bruma cálida de arena
const FOG_SNOW := Color("#d2e0f0") # bruma fría y clara de nieve


## Estilo anime (toon_kit.gd): sol cálido contra ambiente azul (volumen sin gris sucio), ocaso con relleno malva
## cálido, noche azul con luz de luna plateada y niebla por bioma (arena cálida, nieve fría, pradera verdeazul).
## Solo con el ajuste «Estilo gráfico: Anime». sk = Weather.sky (de _update_sky).
func _anime_mood(sk: Dictionary) -> void:
	if toon == null:
		return
	var day: float = clampf(sun.light_energy * 1.2, 0.0, 1.0)
	var dusk: float = 4.0 * day * (1.0 - day) # 0..1, máximo en plena transición (ocaso/amanecer)
	sun.light_color = sun.light_color.lerp(Color("#ffd9a4"), 0.32 * day)
	sun.shadow_blur = 1.6 # sombras más suaves (pincelada, no recorte)
	sun.shadow_opacity = 0.88 # la sombra conserva algo de color de la escena
	# ambiente: cielo real de día, azul profundo de noche y malva cálido en el ocaso
	env.ambient_light_sky_contribution = lerpf(0.12, 0.62, day)
	var amb := Color("#7d92d4").lerp(Color("#b4c2d6"), day)
	env.ambient_light_color = amb.lerp(Color("#d4a4b8"), dusk * 0.6)
	env.ambient_light_energy = env.ambient_light_energy * (0.66 + 0.1 * dusk) + 0.05 + NIGHT_FILL * (1.0 - day) + 0.8 * dusk
	sun.light_energy *= 1.3
	# niebla por bioma (des_w / sno_w son suaves: no hay saltos al cruzar la frontera)
	var pp: Vector3 = world.P.pos
	var fc: Color = env.fog_light_color.lerp(Color("#b3c3d1"), 0.4 * day)
	fc = fc.lerp(FOG_DESERT, Terrain.des_w(pp.x, pp.z) * 0.55 * day).lerp(FOG_SNOW, Terrain.sno_w(pp.x, pp.z) * 0.6 * day)
	env.fog_light_color = fc.lerp(Color("#3a4a78"), 0.6 * (1.0 - day))
	env.fog_depth_begin *= 1.25
	env.tonemap_exposure = lerpf(NIGHT_EXPOSURE, 0.74, day) # 0.74 = fx_sky.ANIME_EXPOSURE
	env.fog_depth_end *= 1.35 # perspectiva aérea suave: montañas lejanas azuladas pero visibles
	# entre árboles, niebla ligera: empieza más cerca y tira a verde grisáceo (mapa de bosque de world_props.gd)
	var fo: float = props.forest_at(cam.global_position) if props != null and cam != null else 0.0
	_forest_k = lerpf(_forest_k, fo, 0.03)
	var fk := smoothstep(0.15, 0.8, _forest_k) * day
	env.fog_depth_begin *= lerpf(1.0, 0.4, fk)
	env.fog_depth_end *= lerpf(1.0, 0.8, fk)
	env.fog_light_color = env.fog_light_color.lerp(Color("#b9c6b4"), 0.5 * fk)


## Behind the menu the camera circles a different place each time the game opens (user request): a random camp,
## market, lair or the village first, then the next one every MENU_SPOT_T seconds (a cut, not a flight). Only
## before the first game starts.
const MENU_SPOT_T := 30.0
var _menu_spots: Array = []
var _menu_si := -1
var _menu_st := 0.0


func _menu_center(dt: float) -> Vector3:
	if ui.started: # the pause menu during a game keeps circling the hero
		return world.P.pos
	if _menu_spots.is_empty():
		for c in world.camps:
			_menu_spots.append(Vector2(float(c.x), float(c.z)))
		for m in world.get_meta("markets", []):
			_menu_spots.append(Vector2(float(m.x), float(m.z)))
		for l in world.lairs:
			_menu_spots.append(Vector2(float(l.x), float(l.z)))
		if world.village != null:
			_menu_spots.append(Vector2(float(world.village.x), float(world.village.z)))
		if _menu_spots.is_empty():
			return world.P.pos
		_menu_si = randi() % _menu_spots.size()
		_menu_st = 0.0
	_menu_st += dt
	if _menu_st > MENU_SPOT_T:
		_menu_st = 0.0
		_menu_si = (_menu_si + 1 + randi() % maxi(1, _menu_spots.size() - 1)) % _menu_spots.size()
		menu_blend = MenuCamera.BLEND_TIME # cut straight to the new place
	var p: Vector2 = _menu_spots[_menu_si]
	return Vector3(p.x, Terrain.ground(p.x, p.y), p.y)


## updateCam (third person; the first-person toggle V is not ported yet)
func _update_cam(dt: float) -> void:
	if ui != null and ui.start.visible and world.generated:
		_follow_cam.invalidate()
		if menu_blend == 0.0: # card just appeared: start from where the camera is looking
			menu_look = cam.position - cam.global_transform.basis.z * 10.0
		menu_t += dt
		menu_blend += dt
		var mf: Dictionary = MenuCamera.menu_frame(cam.position, menu_look, _menu_center(dt), menu_t, menu_blend, Terrain.ground)
		var mpos: Vector3 = mf.pos
		menu_look = mf.look
		cam.fov = float(mf.fov)
		hero.visible = true
		hero.model.set_first_person(false)
		cam.position = mpos
		if mpos.distance_to(menu_look) > 0.01:
			cam.look_at(menu_look, Vector3.UP)
		return
	menu_blend = 0.0
	# menú radial abierto: la cámara suelta el hombro para encuadrar al héroe en el centro del anillo
	_radial_cam = move_toward(_radial_cam, 1.0 if ui != null and ui.radial != null and ui.radial.is_open else 0.0, dt * 6.0)
	var P = world.P
	var f := Vector3(sin(P.yaw), 0, cos(P.yaw))
	var r := Vector3(-f.z, 0, f.x)
	var cp := cos(P.pitch)
	var spp := sin(P.pitch)
	var impulse := shake_a
	shake_a = maxf(0, shake_a - dt * 1.8)
	var kick := (minf(16, P.hs * 0.6) if P.fly else 0.0) + (8.0 if P.dash_t > 0 and float(P.adash_t) <= 0 else 0.0) + (minf(8, P.hs * 0.4) if P.mount != null else 0.0) + Freerun.cam_kick(P)
	kick -= Projectiles.aim_zoom(world) # bow drawn: zoom in (projectiles.gd)
	var seat := float(CreatureVisual.mount_fit(P.mount.kind).seat) if P.mount != null else 0.0
	var horse_bob := 0.0
	if P.mount != null and P.mount.kind == "caballo" and hero.has_meta("ride_m"):
		horse_bob = float((hero.get_meta("ride_m",{}) as Dictionary).get("seat_delta",0.0))
	if P.cam == "1p" and P.dead <= 0: # first person: eye at 1.62 (.55 swimming) + seat, fov 74
		_follow_cam.invalidate()
		seat += horse_bob
		var jx := (randf() - 0.5) * impulse * 0.25
		var jy := (randf() - 0.5) * impulse * 0.25
		cam.fov = lerpf(cam.fov, float(ui.settings.fov) + 12.0 + kick, 1.0 - exp(-dt * 13.0))
		var eye: Vector3 = P.pos + Vector3(0, (0.55 if P.swim else 1.62) + seat, 0) + f * 0.15
		hero.visible = true # solo sus brazos y manos (fp_arms.gd); el resto del cuerpo no se dibuja
		hero.model.set_first_person(true)
		if mount_vis:
			mount_vis.visible = false
		cam.position = eye + Vector3(jx, jy, 0)
		cam.look_at(eye + Vector3(f.x * cp, -spp, f.z * cp), Vector3.UP)
		return
	hero.visible = planta_elf == null or not planta_elf.visible
	hero.model.set_first_person(false)
	if mount_vis:
		mount_vis.visible = true
	var cc: Dictionary = cine.cam() if cine != null else {"dist": 0.0, "fov": 0.0, "yaw": 0.0, "look_k": 0.0, "look": Vector3.ZERO, "up": 0.0}
	var p_rest_bed:bool=String(P.get_meta("loma_rest",""))=="bed"
	var loma_interior: bool=is_instance_valid(valley_loma) and valley_loma.inside(P.pos)
	var mounted:bool=P.mount!=null
	var steady_aurora: bool = not mounted and planta_elf != null and planta_elf.visible and planta_elf.armored_ground_motion
	# Keep the mounted horizon steady instead of attaching the boom to the horse's animated saddle.
	var body:Vector3=P.pos+Vector3(0.,(.70 if p_rest_bed else (1.43 if loma_interior else 1.75))+seat+horse_bob*.12,0.)
	_follow_cam.step(body,P.yaw,P.pitch,dt,mounted,P.on_ground,float(P.adash_t)>0.0,cam_follow,cam_follow_y,cam_dash_lag,steady_aurora)
	var yaw:=_follow_cam.yaw+float(cc.yaw) # preserve authored cinematic orbits
	f=Vector3(sin(yaw),0.,cos(yaw));r=Vector3(-f.z,0.,f.x)
	cp=cos(_follow_cam.pitch);spp=sin(_follow_cam.pitch)
	if mounted: kick -= minf(8.,P.hs*.4)*.50
	# FOV: base + vuelo / montura + esprint + pico del dash, suavizado igual a cualquier FPS
	var run_fov := cam_sprint_fov * clampf((float(P.hs) - 7.0) / 7.0, 0.0, 1.0) if P.on_ground and P.mount == null and not P.fly else 0.0
	if P.on_ground and P.mount == null and not P.fly:
		if not steady_aurora: run_fov += MoveFeel.fov_burst(float(P.fr_t)) # empujón al arrancar el esprint
	var dash_fov := 0.0
	if float(P.adash_t) > 0:
		var dk := 1.0 - float(P.adash_t) / 0.24 # player_sim.gd DASH_T
		dash_fov = cam_dash_fov * sin(minf(1.0, dk * 2.2) * PI * 0.5)
	cam.fov = lerpf(cam.fov, float(ui.settings.fov) + kick + run_fov + dash_fov + float(cc.fov), 1.0 - exp(-dt * 9.0))
	_dip_t=minf(1.,_dip_t+dt/.31)
	var dip:=_dip_a*.35*sin(_dip_t*PI) if _dip_t<1. and not mounted and not steady_aurora else 0.
	var inert:=_follow_cam.sway(impulse,dt)
	var center:Vector3=_follow_cam.anchor+Vector3(0.,float(cc.up)-dip+inert.y,0.)+r*inert.x
	# Don't let the damped target or shoulder anchor cross a doorway, thin wall or cave.
	var clear:=Callable(self,"_follow_cam_blocked")
	if clear.call(center):center=body+Vector3.UP*float(cc.up)
	var shoulder := (.88 if steady_aurora and aurora_duel != null else .55) * (1.0 - _radial_cam)
	var side_limit:=FollowCamera.limit(center,-r,maxf(shoulder,_follow_cam.shoulder),clear)
	var piv:=center-r*_follow_cam.shoulder_offset(shoulder,side_limit,dt)
	var dist:float=(5.4 if P.fly else (5.0 if mounted else 4.3+.45*smoothstep(8.,12.5,float(P.hs))))+float(cc.dist)
	dist+=load("res://scripts/game/wild_fx.gd").cam_extra(world,P.pos)
	if loma_interior:dist=minf(dist,2.7)
	dist=maxf(.1,dist)
	var ray:=Vector3(-f.x*cp,spp,-f.z*cp)
	var limit:=FollowCamera.limit(piv,ray,maxf(dist,_follow_cam.boom),clear)
	var preferred := dist
	if steady_aurora:
		var turn := angle_difference(_follow_cam.yaw, P.yaw)
		var drift := Vector3(P.vel.x, 0., P.vel.z) * .19
		# Shorten before the orbit or the followed body reaches an occluding
		# edge. The current line of sight still sets the hard safety limit.
		if absf(turn) > .10 or drift.length_squared() > .015:
			var lead := clampf(turn, -.65, .65)
			for fraction in [.36, .70, 1.0]:
				var next_yaw: float = yaw + lead * fraction
				var next_ray := Vector3(-sin(next_yaw) * cp, spp, -cos(next_yaw) * cp)
				preferred = minf(preferred, FollowCamera.limit(piv + drift * fraction, next_ray, preferred, clear))
	var cam_pos := piv + ray * _follow_cam.distance(preferred, limit, dt, 13.0 if steady_aurora else 10.5)
	var look := piv + f * 2.5 + Vector3(0, -0.25, 0)
	if planta_elf != null and planta_elf.visible: look.y -= 0.6
	if float(cc.look_k) > 0.0: # remate / jefe / ulti: mira hacia el golpe
		look = look.lerp(cc.look as Vector3, float(cc.look_k))
	if arrival_t >= 0.0: # llegada: de muy arriba (mirando al héroe) a la posición normal, frenando al final
		arrival_t += dt
		var ak := clampf(arrival_t / ARRIVAL_T, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - ak, 3.0)
		var high: Vector3 = piv + Vector3(0, 26.0, 0) - f * 9.0
		cam_pos = high.lerp(cam_pos, e)
		look = piv.lerp(look, smoothstep(0.35, 1.0, ak))
		if ak >= 1.0:
			arrival_t = -1.0
	if valley_loma != null and valley_loma.rest_mode() == "bed" and planta_elf != null and planta_elf.visible:
		cam_pos = valley_loma.to_global(Vector3(.24, 4.91, -1.03))
		look = valley_loma.to_global(Vector3(1.48, 4.07, -1.84))
		if dt > 0.0 and not steady_aurora: cam_pos = cam.position.lerp(cam_pos, 1.0 - exp(-10.0 * dt))
	cam.position = cam_pos
	if cam.position.distance_to(look) > 0.01:
		cam.look_at(look, Vector3.UP)


func _follow_cam_blocked(p:Vector3)->bool:
	var ug=world.cols.cave_at(p.x,p.z,p.y) if world.generated else null
	if ug!=null:return load("res://scripts/world/dungeons.gd").cam_blocked(ug.D,p.x,p.y,p.z)
	return p.y<Terrain.ground(p.x,p.z)+.35 or Landmarks.cam_blocked(world,p.x,p.y,p.z) or _cam_hits(p.x,p.y,p.z)


## Tras la cinemática del menú (menu_cinematic.gd): la cámara baja del cielo y aparece el círculo de runas del altar
## del menú a los pies del héroe (arrival_fx.gd).
func play_arrival() -> void:
	if world == null or world.P == null:
		return
	arrival_t = 0.0
	var fx = load("res://scripts/game/arrival_fx.gd").new()
	add_child(fx)
	fx.global_position = world.P.pos


## La cámara choca con rocas, muros y edificios (colisionadores de collision.gd de radio >= cam_min_r y cajas),
## no con troncos ni postes finos: pasar junto a un árbol no la hace saltar.
func _cam_hits(x: float, y: float, z: float) -> bool:
	if not world.generated:
		return false
	if is_instance_valid(valley_loma) and valley_loma.camera_blocked(Vector3(x,y,z)):
		return true
	if bear_cave!=null and BearCave.camera_blocked(x,y,z):
		return true
	var cols = world.cols
	for o in cols.near_cols(x, z):
		if o.off or o.nb or float(o.r) < cam_min_r:
			continue
		if (x - o.x) * (x - o.x) + (z - o.z) * (z - o.z) < (o.r + 0.2) * (o.r + 0.2) and cols.spans(o, y - 0.2, 0.4):
			return true
	for b in cols.boxes:
		if x > b.x0 - 0.2 and x < b.x1 + 0.2 and z > b.z0 - 0.2 and z < b.z1 + 0.2 and y > b.y0 and y < b.y1:
			return true
	return false


## Interaction prompt (hud(): tame target, mount/dismount, flying, death)
func _prompt() -> String:
	var P = world.P
	if P.dead > 0:
		return "Has caído… reapareces en %d" % ceili(P.dead)
	var Cap = load("res://scripts/sim/capture.gd")
	if String(P.cap) == "ko" or String(P.cap) == "drag":
		return "Inconsciente…" + (" te arrastran" if String(P.cap) == "drag" else "")
	var cpr: String = Cap.door_prompt(world)
	if cpr != "":
		var pg: float = Cap.esc_progress(world)
		return cpr + (" · %d %%" % int(pg * 100) if pg >= 0 else "")
	if loma_chest != null:
		var store_prompt: String=loma_chest.prompt()
		if not store_prompt.is_empty(): return store_prompt
	if is_instance_valid(valley_loma):
		var ladder_prompt:String=valley_loma.prompt()
		if not ladder_prompt.is_empty(): return ladder_prompt
	# hud(): findTarget() first (tame, NPC, forge, table, tunnel, chest, fire, resources, water)
	if world.bm.on:
		return ""
	var ppr: String = Projectiles.prompt(world) # thrown weapon / arrows lying here
	if ppr != "":
		return ppr
	var gpr: String = Plantas.prompt(world) # gólem del portal
	if gpr != "":
		return gpr
	var tkp: String = load("res://scripts/sim/takedowns.gd").prompt(world) # stealth kill / execution (takedowns.gd)
	if tkp != "":
		return tkp
	if is_instance_valid(valley_livestock):
		var lsp: String = valley_livestock.prompt()
		if lsp != "": return lsp
	var pr := Interact.prompt_for(world)
	if pr != "":
		return pr
	if P.mount != null:
		return "[H] Bajar de tu " + String(Ref.mob(P.mount.kind).n).to_lower()
	if not P.fly:
		var np = Pets.near_pet(world)
		if np != null:
			return "[H] Montar a tu " + String(Ref.mob(np.kind).n).to_lower()
	if P.fly:
		return "Volando · [Espacio] subir · [Mayús] turbo · [Z] bajar · doble [Espacio] soltarte"
	if P.food < 20 or P.water < 20:
		return "Tienes hambre: [Y] comer" if P.food < P.water else "Tienes sed: busca agua"
	if valley_ambient_fauna!=null:
		return valley_ambient_fauna.lookout_name(P.pos)
	return ""


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and saves_enabled and world != null and world.generated:
		SaveGame.save(world)
	if what == NOTIFICATION_WM_CLOSE_REQUEST and coop != null:
		coop.leave_room()


func _exit_tree() -> void:
	if _terrain_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_terrain_task)
	if _world_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_world_task)
