## Headless game simulation root (the reference's global state + `sim(dt)`, mundo.html ~2305-2317).
## No nodes, no rendering: scenes read this state and push input into it; tests drive it directly.
## Systems live in separate scripts that take this world as first argument:
##   player_sim.gd (updatePlayer, jump, dash, fly), mobs.gd (mkMob, updateMobs, updateBoss, spawnTick),
##   combat.gd (hurt, kill, melee, loot, orbs, XP, quests), pets.gd (taming, pets, mounts),
##   spells.gd (magic), camps.gd + goblin_ai.gd (goblin camps, alarm, traps, tunnels, arrows).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Collision := preload("res://scripts/world/collision.gd")
const PlayerState := preload("res://scripts/sim/player_state.gd")
const PlayerSim := preload("res://scripts/sim/player_sim.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Takedowns := preload("res://scripts/sim/takedowns.gd")
const Pets := preload("res://scripts/sim/pets.gd")
const Interact := preload("res://scripts/sim/interact.gd")
const Weather := preload("res://scripts/sim/weather.gd")
const Orcs := preload("res://scripts/sim/orcs.gd") # orc warbands (not in the reference)
const TownFolk := preload("res://scripts/sim/town_folk.gd") # Salón de la Colina townsfolk (not in the reference)
const Wildlife := preload("res://scripts/sim/wildlife.gd") # wolf packs, deer herds, bears, dragon fire (not in the reference)
const Coop := preload("res://scripts/net/coop.gd")
const Neutrals := preload("res://scripts/sim/neutrals.gd") # colina, elfos y enanos neutrales con el jugador
const Capture := preload("res://scripts/sim/capture.gd") # knockout / drag / cells (not in the reference)
const Dismember := preload("res://scripts/sim/dismember.gd") # severed limbs (not in the reference)
const Projectiles := preload("res://scripts/sim/projectiles.gd") # thrown weapons / bow (not in the reference)

const WORLD_SEED := 20261204

var rnd # JS.Mulberry — the reference's single `rnd` stream
var P # PlayerState
var cols # Collision
var ents: Array = [] # creature dictionaries (see mobs.gd mk_mob)
var loot: Array = [] # {id,item,n,x,y,z,t}
var orbs: Array = [] # enemy projectiles {pos,vel,c,dmg,t}
var fires: Array = [] # {x,y,z}
var bm := {"on": false, "sel": 0, "rot": 0, "t": null} # build mode (building.gd)
var pieces := {} # built pieces id -> q (building.gd)
var arrows: Array = [] # goblin arrows (camps.gd gob_shoot / update_arrows)
# fauna (wildlife.gd, dragon_fire.gd; no están en la referencia): manadas de lobos, carroña, fuego del dragón
var packs := {} # id -> manada {id, alpha, ids, st, prey, t, fed, ...}
var carcasses: Array = [] # {kind,x,y,z,rot,sc,t,id}
var fire_patches: Array = [] # {x,y,z,r,t,tick}
var pins: Array = [] # víctimas derribadas / inmovilizadas / agarradas (afflictions.gd)
var afflictions := {} # id de víctima -> {bleed, poison} (afflictions.gd)
var fauna := true # false: lobos/osos/ciervos con la IA salvaje de la referencia (tests de paridad)
## Global pace for creatures and enemies (not pets or recruits). The reference speeds (6-8 m/s chasing) were
## faster than the player walking (5.4); .75 keeps a chase below the sprint. Parity tests set 1.0.
var mob_pace := 0.75
# seeded world (worldgen.gd)
var flower_count := 0
var ruins: Array = []
var golem_spots: Array = []
var trees: Array = []
var cacti: Array = []
var rocks: Array = []
var bushes: Array = []
var lairs: Array = []
var village = null
var chests: Array = []
var camps: Array = []
var tunnels: Array = []
var traps: Array = []
var generated := false
var day_t := 0.3
var T := 0.0
var spawn_t := 2.0
var playing := true
var ui_open := false
## Spawning of wild creatures around the player (spawnTick). Tests may turn it off.
var spawning := true
var armies := false # batallas de la hueste humana (human_army.gd): main.gd y /batalla; las pruebas, no
var ai_lod := false # mobs.gd AI level of detail by distance (main.gd turns it on; tests step every mob)
## input state, set by the scene (keyboard) or a test: fw/st in [-1,1], run/up/down booleans
var input := {"fw": 0.0, "st": 0.0, "run": false, "up": false, "down": false, "crouch": false, "guard": false, "use": false}
var msgs: Array = [] # player-facing Spanish messages, newest last
var events: Array = [] # visual-effect requests for the scene layer: {k:..., ...}
var stats := {"kills": {}, "tamed": 0}
var _uid := 0
var _camps = load("res://scripts/sim/camps.gd") if ResourceLoader.exists("res://scripts/sim/camps.gd") else null
var _spells = load("res://scripts/sim/spells.gd") if ResourceLoader.exists("res://scripts/sim/spells.gd") else null


## gen=false skips the seeded world (fast unit tests); the scene always generates it.
func _init(seed: int = WORLD_SEED, gen: bool = false) -> void:
	rnd = JS.mulberry(seed)
	P = PlayerState.new()
	cols = Collision.new()
	if gen:
		generate()


func generate() -> void:
	load("res://scripts/world/worldgen.gd").generate(self)
	generated = true


func r() -> float:
	return rnd.next()


func uid() -> String:
	_uid += 1
	return "e%d" % _uid


func msg(s: String) -> void:
	msgs.append(s)
	if msgs.size() > 64:
		msgs.pop_front()


func fx(ev: Dictionary) -> void:
	events.append(ev)
	if events.size() > 256:
		events.pop_front()


func last_msg() -> String:
	return msgs[-1] if msgs.size() else ""


## const isNight=()=>Math.sin((dayT-.25)*Math.PI*2)<-.06
func is_night() -> bool:
	return sin((day_t - 0.25) * TAU) < -0.06


func ground(x: float, z: float) -> float:
	return Terrain.ground(x, z)


func ground_at(x: float, z: float, y: float) -> float:
	return cols.ground_at(x, z, y)


func near_fire(x: float, z: float, r_: float) -> bool:
	for f in fires:
		if JS.hypot(f.x - x, f.z - z) < r_:
			return true
	return false


## Opciones → «Los enemigos no me ven» (ui_root.gd apply_settings). Solo vale para tu personaje jugando solo o como
## anfitrión: nada te elige como objetivo, pero el mundo sigue apareciendo a tu alrededor.
static var unseen := false


## plist(): the local player plus co-op remotes (coop.gd) when in a room.
func plist() -> Array:
	var a: Array = plist_all()
	if Neutrals.ctx != null: # una criatura neutral no te ve (neutrals.gd)
		a = Neutrals.filter(self, a)
	return a


## plist() sin el filtro de neutrales (conteos, escalado de vida).
func plist_all() -> Array:
	# Barrera de sombra (spells.gd): oculto, los enemigos no te ven ni te alcanzan sus orbes
	var hid: bool = P.shield != null and bool(P.shield.get("hid", false))
	# captive (capture.gd: asleep, dragged or in a cell): not a target
	# in a cell: a target again only while forcing the door (capture.gd escape: the guards come for you)
	var free: bool = String(P.cap) == "" or (String(P.cap) == "jail" and float(P.esc_t) > 0)
	var a: Array = [{"id": "me", "pos": P.pos, "alive": P.dead <= 0 and not hid and free and not unseen, "local": true,
		"unseen": unseen and P.dead <= 0}]
	var cn = Coop.of(self)
	if cn:
		a.append_array(cn.plist_remotes())
	return a


func targets() -> Array:
	var a := plist()
	for o in ents:
		if o.tame and not o.ridden and not o.gone and String(o.get("cap", "")) == "":
			a.append({"id": o.id, "pos": o.pos, "alive": true, "pet": o})
	return a


func find_ent(id: String):
	for o in ents:
		if o.id == id:
			return o
	return null


## One simulation step (sim(dt) without the rendering/network parts).
func sim(dt: float) -> void:
	if playing:
		T += dt
		PlayerSim.update_player(self, dt, T)
		var host := Coop.auth(self) # co-op clients mirror the host's creatures (coop.gd update_proxies)
		if Terrain.planta == 2: host = false # la planta 2 no tiene criaturas (plantas/planta2.gd strip)
		if host:
			Mobs.update_golems(self, dt, T)
			Mobs.update_mobs(self, dt, T)
			if not Terrain.valley: load("res://scripts/sim/shadow_wyverns.gd").tick(self, dt) # el valle no tiene razas ni la Torre
		if not P.adm.noai:
			if not Terrain.valley: Neutrals.tick(self, dt) # avisos de invasión, reputación y saludos (neutrals.gd)
		elif not Terrain.valley:
			load("res://scripts/sim/shadow_wyverns.gd").client_links(self)
		Takedowns.hurt_check(self)
		Takedowns.tick(self, dt) # stealth kill / execution in progress holds both bodies (takedowns.gd)
		if host and _camps != null and not P.adm.noai:
			_camps.update_camps(self, dt)
		if host and spawning and not P.adm.noai:
			spawn_t -= dt
			if spawn_t <= 0:
				spawn_t = 1.5
				Mobs.spawn_tick(self)
		if Terrain.valley: # el valle (planta 1 de ahora) no tiene razas, ciudades ni mazmorras: solo fauna y caballos
			Dismember.update(self, dt)
			Wildlife.tick(self, dt)
			load("res://scripts/sim/horses.gd").tick(self, dt)
			load("res://scripts/sim/builders.gd").tick(self, dt)
		elif Terrain.planta != 2: # la planta 2 no tiene criaturas ni razas (plantas/planta2.gd strip)
			Capture.tick(self, dt) # captives: sleep, drag home, cells (host); cell doors (everyone)
			load("res://scripts/sim/captive_econ.gd").tick(self, dt) # camps chain other races home and set them to work
			Dismember.update(self, dt) # fallen limbs (cosmetic, every peer)
			Orcs.spawn_tick(self, dt) # checks host / ai off / spawning itself
			TownFolk.tick(self, dt) # townsfolk of the Salón de la Colina (town_folk.gd), same checks
			load("res://scripts/sim/dungeon_sim.gd").tick(self, dt) # dungeons (every peer; creatures on the host)
			Wildlife.tick(self, dt) # manadas, carroña y manchas de fuego del dragón (wildlife.gd; solo anfitrión)
			load("res://scripts/sim/horses.gd").tick(self, dt) # wild horse herds on the grassland (horses.gd), same checks
			load("res://scripts/sim/boar_riders.gd").tick(self, dt) # dwarf boar cavalry: links, charges, patrols (boar_riders.gd)
			load("res://scripts/sim/wolf_riders.gd").tick(self, dt) # orcos y goblins sobre lobos corruptos (wolf_riders.gd)
			load("res://scripts/sim/shadow_riders.gd").tick(self, dt) # jinetes de la sombra: columns, charges, fear, Heraldo (shadow_riders.gd)
			load("res://scripts/sim/horse_riders.gd").tick(self, dt) # patrullas humanas y élficas a caballo
			load("res://scripts/sim/wyvern_scream.gd").tick(self, dt) # el chillido del wyvern asusta y debilita
			load("res://scripts/sim/builders.gd").tick(self, dt) # hired builders (builders.gd), host only
			load("res://scripts/sim/race_wars.gd").safe_tick(self, dt) # patrullas, incursiones y conquistas entre razas (race_wars.gd)
			if armies:
				load("res://scripts/sim/human_army.gd").tick(self, dt) # la hueste humana contra las razas
				load("res://scripts/sim/wander_men.gd").tick(self, dt) # los hombres sin hogar, que vagan en cuadrillas
			load("res://scripts/sim/siege.gd").safe_tick(self, dt) # muros, arietes y la guarnición que se queda (siege.gd)
			load("res://scripts/sim/recruits.gd").safe_tick(self, dt) # hombres de la colina a tu servicio (recruits.gd)
			load("res://scripts/sim/npc_life.gd").safe_tick(self, dt) # vida de los PNJ: necesidades, monturas, veteranos, espías (npc_life.gd)
		Combat.update_orbs(self, dt)
		Projectiles.tick(self, dt) # thrown weapons, arrows, javelins (projectiles.gd; not in the reference)
		if _camps != null: # campVis + arrows run even with AI off, as in the reference
			_camps.camp_vis(self, dt)
			_camps.update_arrows(self, dt)
		if _spells != null:
			_spells.update(self, dt)
		Combat.update_loot(self, dt, T)
		Interact.update(self, dt) # resTick once per second (mundo.html 2312)
	var cn = Coop.of(self)
	if cn:
		cn.tick(dt) # net send/apply; before main.gd clears `events`
	Weather.update(self, dt) # updateWeather (own RNG, never w.rnd), runs while paused too
	# updateSky: dayT=(dayT+dt/DAY)%1 (time runs at 20 % while not playing)
	day_t = fmod(day_t + (dt if playing else dt * 0.2) / float(Ref.t("DAY")), 1.0)


# ---- actions (keyboard / touch bindings call these) ----
func attack(big: bool, style: String = "") -> void:
	Combat.attack(self, big, style)


func interact() -> void:
	if load("res://scripts/world/plantas.gd").use(self): # gólem del portal: cambiar de planta (plantas.gd)
		return
	if Projectiles.try_pickup(self): # a thrown weapon / arrow lying here (projectiles.gd)
		return
	Pets.interact(self)


func mount_press() -> void:
	Pets.mount_press(self)


func jump_press(now_ms: float = -1.0) -> void:
	PlayerSim.jump_press(self, now_ms)


func dash() -> void:
	PlayerSim.dash(self)
