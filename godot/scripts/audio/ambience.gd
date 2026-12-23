## Ambiente (bus «Ambiente»): bucles que se cruzan suavemente según dónde está el jugador y la hora, más
## sonidos sueltos repartidos a su alrededor. Lo crea y lo actualiza sfx.gd; no dibuja ni toca la simulación
## (no usa w.rnd: su propio RandomNumberGenerator).
##   viento   por bioma (pradera templado, tundra silbante, desierto con arena), más fuerte en lo alto,
##            con tormenta o volando
##   grillos  de noche, fuera de la tundra y el desierto;  pájaros de día (sueltos, 3D);  búho de noche
##   agua     arroyo o lago cerca;  mar  cuando hay mucha agua alrededor;  lluvia  con el tiempo de weather.gd
##   fuego    hogueras (w.fires) y campamentos cercanos;  cueva  dentro de una mazmorra (con antorchas)
## Dentro de una mazmorra se enciende la reverberación del bus «Efectos» (sfx.gd ensure_buses).
extends RefCounted

const Terrain := preload("res://scripts/world/terrain.gd")
const JS := preload("res://scripts/core/jsmath.gd")

## loop name -> base gain (linear) at target 1
const LOOPS := {"amb_wind": 0.55, "amb_wind_cold": 0.6, "amb_wind_desert": 0.55, "amb_crickets": 0.35,
	"amb_water": 0.6, "amb_sea": 0.7, "amb_fire": 0.6, "amb_cave": 0.6, "amb_rain": 0.6}
## How fast a loop fades towards its target (per second).
const FADE := 0.6
## Seconds between looks for water and fire around the player.
const SCAN_T := 0.5

var sfx = null # sfx.gd node (owns the players, the banks and emit())
var players := {} # loop -> AudioStreamPlayer
var target := {} # loop -> 0..1
var level := {} # loop -> 0..1 (current, fading)
var in_dungeon := false
var _scan := 0.0
var _water := 0.0
var _sea := 0.0
var _fire := 0.0
var _bird_t := 3.0
var _owl_t := 20.0
var _drip_t := 4.0
var rng := RandomNumberGenerator.new()


func _init(owner_node) -> void:
	sfx = owner_node
	rng.seed = 0x5eed1
	for k in LOOPS:
		target[k] = 0.0
		level[k] = 0.0
		if owner_node != null:
			var p := AudioStreamPlayer.new()
			p.name = "Amb_" + k
			p.bus = "Ambiente"
			p.volume_db = -80.0
			owner_node.add_child(p)
			players[k] = p


## Where the player is: what should be heard (pure; tests call it). Returns loop -> 0..1.
static func targets_for(biome: String, night: bool, altitude: float, rain: float, water: float, sea: float,
		fire: float, dungeon: bool, flying: bool) -> Dictionary:
	var t := {}
	for k in LOOPS:
		t[k] = 0.0
	if dungeon:
		t.amb_cave = 1.0
		t.amb_fire = 0.45 # torches along the walls
		return t
	var wind := 0.45 + clampf((altitude - 20.0) / 90.0, 0.0, 0.5) + rain * 0.3 + (0.35 if flying else 0.0)
	var wk := "amb_wind_cold" if biome == "tundra" else ("amb_wind_desert" if biome == "desierto" else "amb_wind")
	t[wk] = clampf(wind, 0.0, 1.0)
	if night and biome != "tundra" and biome != "desierto" and rain < 0.3:
		t.amb_crickets = 1.0
	t.amb_water = clampf(water, 0.0, 1.0)
	t.amb_sea = clampf(sea, 0.0, 1.0)
	t.amb_fire = clampf(fire, 0.0, 1.0)
	if biome != "tundra":
		t.amb_rain = clampf(rain, 0.0, 1.0)
	return t


func update(w, dt: float, listener: Vector3) -> void:
	var P = w.P
	_scan -= dt
	if _scan <= 0.0:
		_scan = SCAN_T
		_look_around(w, P.pos)
	var wx = w.get_meta("wx", null) if w.has_meta("wx") else null # weather.gd state (read only)
	var rain := float(wx.w) if wx is Dictionary and wx.has("w") else 0.0
	var biome := Terrain.biome(P.pos.x, P.pos.z)
	var night: bool = w.is_night()
	target = targets_for(biome, night, P.pos.y, rain, _water, _sea, _fire, in_dungeon, bool(P.fly))
	# clima realista: el viento del frente (tormenta, ventisca, arena) se oye más
	var wo: Dictionary = w.get_meta("wx_out") if w.has_meta("wx_out") else {}
	for wk in ["amb_wind", "amb_wind_cold", "amb_wind_desert"]:
		if target.has(wk):
			target[wk] = clampf(float(target[wk]) + float(wo.get("wind", 0.0)) * 0.45, 0.0, 1.0)
	for k in LOOPS:
		var cur: float = level[k]
		var goal: float = target[k]
		cur = move_toward(cur, goal, FADE * dt)
		level[k] = cur
		_apply(k, cur)
	_one_shots(w, dt, listener, biome, night, rain)


func _apply(k: String, cur: float) -> void:
	var p: AudioStreamPlayer = players.get(k)
	if p == null:
		return
	if cur <= 0.001:
		if p.playing:
			p.stop()
		return
	if p.stream == null:
		var clips: Array = sfx.banks.get(k, []) if sfx != null else []
		if clips.is_empty():
			return
		p.stream = clips[0]
	p.volume_db = linear_to_db(cur * float(LOOPS[k]))
	if not p.playing and sfx != null and sfx.enabled and p.is_inside_tree():
		# start somewhere inside the loop, so two loops never line up the same way twice
		p.play(rng.randf() * maxf(p.stream.get_length() - 0.1, 0.0))


## Water, sea, fire and dungeon around the player (every SCAN_T s).
func _look_around(w, p: Vector3) -> void:
	var Dg = load("res://scripts/world/dungeons.gd")
	var D: Dictionary = Dg.at(w, p) if w.generated else {}
	var was := in_dungeon
	in_dungeon = not D.is_empty() and Dg.inside(D, p)
	if was != in_dungeon and sfx != null:
		sfx.set_reverb(in_dungeon)
	var near := 0
	var far := 0
	for i in 12:
		var a := i * TAU / 12.0
		if Terrain.ground(p.x + sin(a) * 10.0, p.z + cos(a) * 10.0) < -0.3:
			near += 1
		if Terrain.ground(p.x + sin(a) * 32.0, p.z + cos(a) * 32.0) < -0.3:
			far += 1
	var swim: bool = bool(w.P.swim)
	_sea = clampf((far - 5) / 5.0, 0.0, 1.0)
	_water = maxf(1.0 if swim else 0.0, clampf(near / 4.0, 0.0, 1.0) * (1.0 - _sea * 0.7))
	if _water <= 0.0 and far > 0 and _sea <= 0.0:
		_water = 0.3
	var best := 999.0
	for f in w.fires:
		best = minf(best, JS.hypot(float(f.x) - p.x, float(f.z) - p.z))
	for c in w.camps:
		if c.has("x"):
			best = minf(best, JS.hypot(float(c.x) - p.x, float(c.z) - p.z))
	_fire = clampf(1.0 - (best - 3.0) / 16.0, 0.0, 1.0)


## Birds by day, an owl at night, drips in a dungeon.
func _one_shots(w, dt: float, listener: Vector3, biome: String, night: bool, rain: float) -> void:
	if sfx == null:
		return
	var P = w.P
	if in_dungeon:
		_drip_t -= dt
		if _drip_t <= 0.0:
			_drip_t = rng.randf_range(2.5, 7.0)
			sfx.emit("drip", _around(P.pos, 4.0, 12.0), {"bus": "Ambiente"})
		return
	if not night and rain < 0.3 and biome == "pradera" and P.pos.y < 70.0:
		_bird_t -= dt
		if _bird_t <= 0.0:
			_bird_t = rng.randf_range(2.0, 7.0)
			var at := _around(P.pos, 8.0, 26.0) + Vector3(0, rng.randf_range(3.0, 9.0), 0)
			sfx.emit("bird_trill" if rng.randf() < 0.3 else "bird_chirp", at, {"bus": "Ambiente", "pitch": rng.randf_range(0.85, 1.2)})
	elif night and biome != "desierto":
		_owl_t -= dt
		if _owl_t <= 0.0:
			_owl_t = rng.randf_range(18.0, 45.0)
			sfx.emit("owl", _around(P.pos, 20.0, 40.0) + Vector3(0, 6, 0), {"bus": "Ambiente"})


func _around(p: Vector3, r0: float, r1: float) -> Vector3:
	var a := rng.randf() * TAU
	var r := rng.randf_range(r0, r1)
	var x := p.x + sin(a) * r
	var z := p.z + cos(a) * r
	return Vector3(x, maxf(Terrain.ground(x, z), 0.0) + 1.0, z)


func stop_all() -> void:
	for k in players:
		(players[k] as AudioStreamPlayer).stop()
		level[k] = 0.0
