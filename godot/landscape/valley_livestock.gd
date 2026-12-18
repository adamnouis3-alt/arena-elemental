extends Node3D
## Ganado del valle con esqueleto y comportamiento: vacas y ovejas (con un carnero) en la Pradera de la
## Loma y cabras montesas en la ladera alta de levante. Rigs horneados con tools/bake_livestock_rigs.gd
## (clips idle, graze, walk, run, alert). No son criaturas de la simulación: es fauna de ambiente con
## IA de rebaño propia (pastar, deambular, alertarse y huir del jugador o de lobos y osos; luego se
## calman). Se cargan por cercanía y, lejos, se animan y piensan menos veces por segundo.
const Land := preload("res://landscape/valley_data.gd")
const BushCover := preload("res://scripts/sim/bush_cover.gd")
const RIG := "res://assets/fauna_valle/rig/%s.scn"
const BASE_FLAG := "--ganado-base" # sin ganado nuevo (vuelve la fauna estática de la pradera)
const LOAD_DISTANCE := 115.0
const UNLOAD_DISTANCE := 150.0
const ANIM_FULL := 45.0 # animación cada fotograma hasta aquí
const ANIM_FAR := 110.0 # más lejos, la animación se congela
const SHADOW_DISTANCE := 34.0

# Parámetros por especie: velocidades (m/s), radio de cuerpo, distancia de huida y escala de los clips.
const KIND := {
	"vaca": {"walk": 1.05, "run": 4.6, "body": .95, "fear": 8.5, "len": 1.1, "walk_clip": 1.05, "run_clip": 4.6, "turn": 1.6},
	"oveja": {"walk": .85, "run": 4.2, "body": .55, "fear": 11.0, "len": .62, "walk_clip": .8, "run_clip": 3.6, "turn": 2.6},
	"carnero": {"walk": .85, "run": 4.2, "body": .6, "fear": 9.5, "len": .7, "walk_clip": .85, "run_clip": 3.8, "turn": 2.4},
	"cabra": {"walk": .95, "run": 5.4, "body": .6, "fear": 16.0, "len": .85, "walk_clip": 1.0, "run_clip": 4.4, "turn": 3.0},
}
# Ganadería: bayas para domar, cubo para ordeñar, cuerda para llevarlos (valley_livestock: ver prompt() y key()).
const HUSB := {
	"vaca": {"art": "la", "name": "vaca", "feed": 3, "milk": 3, "every": 50.0, "neck": 1.15, "ring": [.78, 1.0, .185]},
	"oveja": {"art": "la", "name": "oveja", "feed": 2, "milk": 2, "every": 40.0, "neck": .78, "ring": [.72, .68, .10]},
	"carnero": {"art": "el", "name": "carnero", "feed": 3, "milk": 0, "every": 1.0, "neck": .85, "ring": [.72, .74, .115]},
	"cabra": {"art": "la", "name": "cabra", "feed": 3, "milk": 2, "every": 45.0, "neck": .85, "ring": [.72, .76, .10]},
}
const REACH := 3.4 # a esta distancia se doma, ordeña o ata
const ROPE_MAX := 24.0 # más lejos se suelta la cuerda
const ROPE_SEGS := 8
const HERDS := [
	{"label": "Vacas de la Pradera de la Loma", "home": Vector2(29., 341.), "radius": 11.0, "members": ["vaca", "vaca", "vaca"], "rock": false},
	{"label": "Rebaño de la Pradera de la Loma", "home": Vector2(46., 337.), "radius": 9.0, "members": ["oveja", "oveja", "oveja", "oveja", "oveja", "carnero"], "rock": false},
	{"label": "Cabras montesas de la ladera de levante", "home": Vector2(540., -190.), "radius": 14.0, "members": ["cabra", "cabra", "cabra", "cabra"], "rock": true},
]

var _world
var _game
var _herds: Array[Dictionary] = []
var _scenes := {}
var _frame := 0
var _uid := 0
var _own: Array[Dictionary] = [] # animales domados (salen del rebaño y ya no huyen)


static func enabled() -> bool:
	return not OS.get_cmdline_user_args().has(BASE_FLAG)


static func install(game: Node3D) -> Node3D:
	if not enabled():
		return null
	var layer := new()
	layer.name = "GanadoDelValle"
	layer._game = game
	layer._world = game.world
	for def: Dictionary in HERDS:
		var home := _find_home(def.home, def.rock)
		if home == Vector2.INF:
			print("VALLE_GANADO sin_sitio ", def.label)
			continue
		layer._herds.append({"def": def, "home": home, "near": false, "animals": [], "pending": [], "panic": 0.0, "threat": Vector3.ZERO, "seed": layer._herds.size() * 31 + 7})
		for kind: String in def.members:
			if not layer._scenes.has(kind):
				var err := ResourceLoader.load_threaded_request(RIG % kind, "PackedScene")
				layer._scenes[kind] = {"pending": err == OK, "scene": null}
		print("VALLE_GANADO rebano=", def.label, " hogar=", home, " miembros=", def.members.size())
	game.add_child(layer)
	return layer


func _exit_tree() -> void:
	for kind: String in _scenes:
		if _scenes[kind].pending:
			_scenes[kind].pending = false
			ResourceLoader.load_threaded_get(RIG % kind)


## Ladera transitable más cercana al punto pedido (para las cabras se admite roca).
static func _find_home(p: Vector2, rock: bool) -> Vector2:
	for ring in 12:
		for k in maxi(1, ring * 6):
			var q := p + Vector2.from_angle(float(k) * TAU / maxf(1.0, float(ring * 6))) * float(ring) * 6.0
			if walkable(q, rock) and walkable(q + Vector2(4, 0), rock) and walkable(q + Vector2(0, 4), rock) and walkable(q - Vector2(4, 4), rock):
				return q
	return Vector2.INF


static func walkable(p: Vector2, rock: bool) -> bool:
	if absf(p.x) > Land.HALF_X - 20.0 or absf(p.y) > Land.HALF_Z - 20.0:
		return false
	var g := Land.ground(p.x, p.y)
	if g < Land.WATER_LEVEL + 1.0:
		return false
	if not is_inf(Land.Tributary.surface_at(p, g)):
		return false
	var slope := maxf(absf(Land.ground(p.x + 1.0, p.y) - g), absf(Land.ground(p.x, p.y + 1.0) - g))
	if slope > (.62 if rock else .36):
		return false
	if Land.raw(p.x, p.y, 1) > .016: # cauce y agua
		return false
	if not rock and Land.raw(p.x, p.y, 2) > .35: # roca desnuda
		return false
	return true


# ---------------------------------------------------------------- vista y carga
func update_view(player: Vector3, camera: Vector3, on: bool, dt: float) -> void:
	visible = on
	if not on:
		return
	_frame += 1
	var spawned := false
	for h: Dictionary in _herds:
		var d := Vector2(player.x, player.z).distance_to(h.home)
		if h.near and d > UNLOAD_DISTANCE:
			for a: Dictionary in h.animals:
				a.node.queue_free()
			h.animals.clear(); h.pending.clear(); h.near = false
			continue
		if not h.near and d < LOAD_DISTANCE:
			h.near = true
			h.pending = (h.def.members as Array).duplicate()
		if not spawned and not h.pending.is_empty():
			spawned = _spawn(h)
		if h.near and not h.animals.is_empty():
			_think_herd(h, player, camera, dt)
	for a: Dictionary in _own:
		_think_own(a, player, camera, dt)
	_guard_tick(player, dt)


func _spawn(h: Dictionary) -> bool:
	var kind: String = h.pending[0]
	var st: Dictionary = _scenes[kind]
	if st.pending:
		if ResourceLoader.load_threaded_get_status(RIG % kind) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
		st.pending = false
		st.scene = ResourceLoader.load_threaded_get(RIG % kind)
	if st.scene == null:
		st.scene = load(RIG % kind)
		if st.scene == null:
			h.pending.pop_front()
			return false
	h.pending.pop_front()
	var i: int = h.animals.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(h.seed) * 977 + i * 131
	var spot: Vector2 = h.home
	for tries in 20:
		var q: Vector2 = h.home + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(1.5, float(h.def.radius) * .7)
		if walkable(q, h.def.rock) and not _crowded(h, q, float(KIND[kind].body) * 2.2):
			spot = q
			break
	var node: Node3D = st.scene.instantiate()
	_uid += 1
	node.name = "%s_%d" % [kind.capitalize(), _uid]
	add_child(node)
	var geo: Array = node.find_children("*", "GeometryInstance3D", true, false)
	for g: GeometryInstance3D in geo:
		g.set_meta("no_toon", true)
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ap: AnimationPlayer = node.get_node("AnimationPlayer")
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var a := {
		"node": node, "ap": ap, "geo": geo, "kind": kind, "k": KIND[kind], "id": "ganado_%d" % _uid,
		"pos": Vector3(spot.x, Land.ground(spot.x, spot.y), spot.y), "yaw": rng.randf() * TAU, "speed": 0.0,
		"state": "graze" if rng.randf() < .6 else "idle", "t": rng.randf_range(2.0, 9.0), "target": spot,
		"clip": "", "shadow": false, "acc": 0.0, "pitch": 0.0, "rng": rng, "scale": rng.randf_range(.93, 1.07),
		"tamed": false, "driven": 0.0, "scared": 0.0, "trust": 0, "leash": false, "milk": 0.0, "rock": h.def.rock, "home": Vector2.ZERO, "rope": null,
	}
	node.scale = Vector3.ONE * float(a.scale)
	h.animals.append(a)
	_play(a, a.state, 0.0)
	ap.seek(rng.randf() * ap.current_animation_length, true)
	_pose(a, 0.0)
	return true


func _crowded(h: Dictionary, q: Vector2, r: float) -> bool:
	for a: Dictionary in h.animals:
		if Vector2(a.pos.x, a.pos.z).distance_to(q) < r:
			return true
	return false


# ---------------------------------------------------------------- comportamiento
func _think_herd(h: Dictionary, player: Vector3, camera: Vector3, dt: float) -> void:
	var P = _world.P
	var sneaking: bool = P != null and P.sneak
	var running: bool = P != null and float(P.hs) > 4.5
	var hidden := P != null and BushCover.inside(_world, P.pos)
	var center := Vector3.ZERO
	for a: Dictionary in h.animals: center += a.pos
	center /= float(h.animals.size())
	# Depredadores cerca del rebaño (lobos, osos): pánico de todo el grupo.
	if _frame % 15 == 0:
		for o: Dictionary in _world.ents:
			if String(o.kind) in ["lobo", "oso", "lobo_corrupto"] and float(o.get("hp", 1.0)) > 0.0:
				var q: Vector3 = o.pos
				if Vector2(q.x - center.x, q.z - center.z).length() < 26.0:
					h.panic = 7.0
					h.threat = q
	h.panic = maxf(0.0, float(h.panic) - dt)
	for a: Dictionary in h.animals:
		var cam_d: float = camera.distance_to(a.pos)
		# Lejos: se piensa y se anima menos veces por segundo (se acumula el tiempo).
		var every := 1 if cam_d < ANIM_FULL else (3 if cam_d < ANIM_FAR else 8)
		a.acc = float(a.acc) + dt
		if (_frame + int(a.rng.seed % 7)) % every != 0:
			continue
		var step: float = a.acc
		a.acc = 0.0
		# Miedo al jugador: lo nota antes si corre, mucho después agachado o metido en la maleza.
		var k: Dictionary = a.k
		var fear: float = float(k.fear) * (1.35 if running else 1.0) * (.5 if sneaking else 1.0) * (.6 if hidden else 1.0)
		if sneaking and P != null and int(P.inv.get("bayas", 0)) > 0: fear *= .15 # agachado y con bayas se dejan acercar
		var pd := Vector2(player.x - a.pos.x, player.z - a.pos.z).length()
		if P != null and P.dead <= 0.0 and not P.fly:
			if pd < fear:
				h.panic = maxf(float(h.panic), 5.0 + a.rng.randf() * 2.0)
				h.threat = player
			elif pd < fear * 1.7 and a.state in ["graze", "idle"]:
				a.state = "alert"; a.t = 2.5
		if float(h.panic) > 0.0 and Vector2(h.threat.x - a.pos.x, h.threat.z - a.pos.z).length() < fear * 2.6 + 10.0:
			a.state = "flee"; a.t = 1.0
		_step(h, a, center, step)
		_pose(a, step)
		_animate(a, cam_d, step)


func _step(h: Dictionary, a: Dictionary, center: Vector3, dt: float) -> void:
	var k: Dictionary = a.k
	var rng: RandomNumberGenerator = a.rng
	var here := Vector2(a.pos.x, a.pos.z)
	var want := 0.0
	var dir := Vector2.ZERO
	a.t = float(a.t) - dt
	match String(a.state):
		"flee":
			var away := here - Vector2(h.threat.x, h.threat.z)
			dir = away.normalized() if away.length() > .01 else Vector2.from_angle(float(a.yaw))
			# cohesión con el rebaño y correa hacia su prado
			dir += (Vector2(center.x, center.z) - here).normalized() * .35
			var home_d := here.distance_to(h.home)
			if home_d > float(h.def.radius) * 2.6:
				dir += (h.home - here).normalized() * (home_d - float(h.def.radius) * 2.6) * .25
			dir = dir.normalized()
			want = float(k.run) * (1.0 if float(h.panic) > 1.5 else .55)
			if float(h.panic) <= 0.0:
				a.state = "walk"; a.target = _pick_target(h, a); a.t = 6.0
		"alert":
			want = 0.0
			var look := Vector2(_world.P.pos.x, _world.P.pos.z) - here
			if look.length() > .1:
				a.yaw = lerp_angle(float(a.yaw), atan2(-look.x, -look.y), 1.0 - exp(-dt * 2.0))
			if a.t <= 0.0:
				a.state = "graze" if rng.randf() < .6 else "idle"; a.t = rng.randf_range(4.0, 10.0)
		"walk":
			var to: Vector2 = (a.target as Vector2) - here
			if to.length() < .6 or a.t <= 0.0:
				a.state = "graze" if rng.randf() < .7 else "idle"
				a.t = rng.randf_range(6.0, 16.0) if a.state == "graze" else rng.randf_range(3.0, 7.0)
			else:
				dir = to.normalized()
				want = float(k.walk) * (.85 + .3 * sin(float(a.t)))
		_:
			if a.t <= 0.0:
				if rng.randf() < .55:
					a.state = "walk"; a.target = _pick_target(h, a); a.t = 14.0
				else:
					a.state = "graze" if a.state == "idle" else "idle"
					a.t = rng.randf_range(5.0, 14.0)
	# separación entre miembros
	for b: Dictionary in h.animals:
		if b == a: continue
		var off := here - Vector2(b.pos.x, b.pos.z)
		var min_d: float = (float(k.body) + float(b.k.body)) * 1.05
		if off.length() < min_d and off.length() > .001:
			dir += off.normalized() * (1.0 - off.length() / min_d) * 1.5
			if want < .3: want = maxf(want, .35)
	# no se meten en el jugador
	var pp := here - Vector2(_world.P.pos.x, _world.P.pos.z)
	if pp.length() < float(k.body) + .8:
		dir += pp.normalized() * 2.0
		want = maxf(want, float(k.walk))
	a.speed = move_toward(float(a.speed), want, dt * (6.0 if a.state == "flee" else 1.6))
	if dir.length() > .01 and float(a.speed) > .02:
		dir = dir.normalized()
		var goal_yaw := atan2(-dir.x, -dir.y) # frente -Z
		var turn: float = float(k.turn) * (1.6 if a.state == "flee" else 1.0)
		a.yaw = _turn_to(float(a.yaw), goal_yaw, turn * dt)
		var fwd := Vector2(-sin(float(a.yaw)), -cos(float(a.yaw)))
		var next := here + fwd * float(a.speed) * dt
		if walkable(next, h.def.rock) and not _world.cols.blocked(next.x, next.y, float(k.body) * .6):
			here = next
		else:
			# obstáculo o terreno imposible: gira y busca otra meta
			a.yaw = float(a.yaw) + (1.2 if rng.randf() < .5 else -1.2) * dt * 3.0
			if a.state == "walk": a.target = _pick_target(h, a)
			a.speed = float(a.speed) * .5
	a.pos = Vector3(here.x, Land.ground(here.x, here.y), here.y)


func _turn_to(from: float, to: float, max_step: float) -> float:
	var d := wrapf(to - from, -PI, PI)
	return from + clampf(d, -max_step, max_step)


func _pick_target(h: Dictionary, a: Dictionary) -> Vector2:
	var rng: RandomNumberGenerator = a.rng
	for tries in 10:
		var q: Vector2 = h.home + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, float(h.def.radius))
		if walkable(q, h.def.rock):
			return q
	return h.home


## Posa el cuerpo sobre la ladera: altura del suelo y cabeceo según la pendiente bajo las patas.
func _pose(a: Dictionary, dt: float) -> void:
	var len: float = float(a.k.len) * float(a.scale)
	var fwd := Vector2(-sin(float(a.yaw)), -cos(float(a.yaw)))
	var f: Vector2 = Vector2(a.pos.x, a.pos.z) + fwd * len
	var b: Vector2 = Vector2(a.pos.x, a.pos.z) - fwd * len
	var hf := Land.ground(f.x, f.y)
	var hb := Land.ground(b.x, b.y)
	var pitch := atan2(hf - hb, len * 2.0)
	a.pitch = lerpf(float(a.pitch), pitch, 1.0 if dt == 0.0 else 1.0 - exp(-dt * 6.0))
	var node: Node3D = a.node
	node.position = Vector3(a.pos.x, minf(hf, hb) * .5 + Land.ground(a.pos.x, a.pos.z) * .5 - .02, a.pos.z)
	node.rotation = Vector3(float(a.pitch), float(a.yaw), 0.0)


func _play(a: Dictionary, state: String, blend: float) -> void:
	var clip := {"graze": "graze", "idle": "idle", "alert": "alert", "walk": "walk", "flee": "run"}.get(state, "idle") as String
	if a.speed < .25 and clip in ["walk", "run"]:
		clip = "idle"
	if clip != a.clip:
		a.clip = clip
		(a.ap as AnimationPlayer).play(clip, blend)


func _animate(a: Dictionary, cam_d: float, dt: float) -> void:
	var ap: AnimationPlayer = a.ap
	var k: Dictionary = a.k
	_play(a, a.state, .35)
	var sc := 1.0
	if a.clip == "walk": sc = clampf(float(a.speed) / float(k.walk_clip), .5, 1.6)
	elif a.clip == "run": sc = clampf(float(a.speed) / float(k.run_clip), .6, 1.5)
	ap.speed_scale = sc
	if cam_d < ANIM_FAR:
		ap.advance(dt)
	var shadow := cam_d < SHADOW_DISTANCE
	if shadow != a.shadow:
		a.shadow = shadow
		for g: GeometryInstance3D in a.geo:
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# ---------------------------------------------------------------- consultas
## Animales cargados: [id, posición, radio] (los usan los arbustos para abrirse a su paso).
func actors() -> Array:
	var out: Array = []
	for h: Dictionary in _herds:
		for a: Dictionary in h.animals:
			out.append([a.id, a.pos, float(a.k.body) * .7])
	for a: Dictionary in _own:
		out.append([a.id, a.pos, float(a.k.body) * .7])
	return out


func herd_states() -> Array:
	var out: Array = []
	for h: Dictionary in _herds:
		var st := {}
		for a: Dictionary in h.animals: st[a.state] = int(st.get(a.state, 0)) + 1
		out.append({"label": h.def.label, "home": h.home, "animals": h.animals.size(), "panic": h.panic, "states": st})
	return out


func herd_home(index: int) -> Vector2:
	return _herds[index].home if index < _herds.size() else Vector2.INF


## Tomas para tests/capture_claude_review.gd.
func review_spots() -> Array:
	var out: Array = []
	var names := ["vacas_pastando", "ovejas_rebano", "cabras_ladera"]
	for i in _herds.size():
		var home: Vector2 = _herds[i].home
		var side := Vector2(1, .4).normalized()
		var player := home + side * 40.0
		var camp := home + side * 9.0 + Vector2(0, 3)
		out.append({"name": names[i], "player": player, "cam": Vector3(camp.x, Land.ground(camp.x, camp.y) + 2.4, camp.y), "at": Vector3(home.x, Land.ground(home.x, home.y) + .6, home.y), "wait": 160})
	if _herds.size() > 1:
		var home: Vector2 = _herds[1].home
		var start := home + Vector2(-26, 6)
		var camp := home + Vector2(-4, 14)
		out.append({"name": "rebano_huyendo", "player": start, "walk": home + Vector2(4, -2), "walk_frames": 200,
			"cam": Vector3(camp.x, Land.ground(camp.x, camp.y) + 4.0, camp.y), "at": Vector3(home.x + 6, Land.ground(home.x, home.y) + .5, home.y - 4), "wait": 140})
	return out


# ---------------------------------------------------------------- ganadería: domar, ordeñar, atar
func _inv():
	return load("res://scripts/sim/inventory_ops.gd")


func _nearest(pos: Vector3, r: float) -> Dictionary:
	var best := {}
	var bd := r
	for h: Dictionary in _herds:
		for a: Dictionary in h.animals:
			var d := Vector2(a.pos.x - pos.x, a.pos.z - pos.z).length()
			if d < bd:
				bd = d; best = {"a": a, "h": h}
	for a: Dictionary in _own:
		var d := Vector2(a.pos.x - pos.x, a.pos.z - pos.z).length()
		if d < bd:
			bd = d; best = {"a": a, "h": null}
	return best


func _label(a: Dictionary) -> String:
	var u: Dictionary = HUSB[a.kind]
	return "%s %s" % [u.art, u.name]


## Texto del aviso de interacción ("" si no hay ningún animal cerca).
func prompt() -> String:
	if _world == null or _world.P == null or _world.P.dead > 0.0:
		return ""
	var P = _world.P
	var n := _nearest(P.pos, REACH)
	var bayas := int(P.inv.get("bayas", 0))
	if n.is_empty():
		var far := _nearest(P.pos, 11.0)
		if not far.is_empty() and not far.a.tamed and bayas > 0:
			return "Agáchate [Z] y acércate despacio para domar %s" % _label(far.a) if not P.sneak else "Acércate despacio con las bayas…"
		return ""
	var a: Dictionary = n.a
	var u: Dictionary = HUSB[a.kind]
	if not a.tamed:
		if bayas < 1:
			return "Necesitas bayas para domar %s" % _label(a)
		return "[E] Dar bayas a %s (%d/%d)" % [_label(a), int(a.trust), int(u.feed)]
	var parts: Array[String] = []
	if int(u.milk) > 0:
		if float(a.milk) < 1.0:
			parts.append("sin leche por ahora")
		elif int(P.inv.get("cubo", 0)) > 0:
			parts.append("[E] Ordeñar")
		else:
			parts.append("Necesitas un cubo para ordeñar")
	if not _my_wolves().is_empty():
		parts.append("[,] %s" % ("Dejar de pastorear" if _herding > 0.0 else "Pastorear con tu lobo"))
	if a.leash:
		parts.append("[H] Soltar la cuerda")
	elif int(P.inv.get("cuerda", 0)) > 0:
		parts.append("[H] Atar con la cuerda")
	else:
		parts.append("Necesitas una cuerda para llevarla")
	return " · ".join(parts)


## E o H pulsada: devuelve true si se ha usado (para que la tecla no haga nada más).
func key(code: int) -> bool:
	if _world == null or _world.P == null or _world.P.dead > 0.0:
		return false
	var P = _world.P
	if code == KEY_COMMA:
		return _toggle_herding()
	var n := _nearest(P.pos, REACH)
	if n.is_empty():
		return false
	var a: Dictionary = n.a
	var u: Dictionary = HUSB[a.kind]
	var inv = _inv()
	if code == KEY_E:
		if not a.tamed:
			if not inv.remove(P, "bayas", 1):
				_world.msg("Necesitas bayas para domar %s" % _label(a))
				return true
			a.trust = int(a.trust) + 1
			_world.fx({"k": "burst", "p": a.pos + Vector3(0, float(u.neck), 0), "c": "#e0365f"})
			if int(a.trust) >= int(u.feed):
				_tame(a, n.h)
			else:
				_world.msg("%s te mira con confianza (%d/%d)" % [_label(a).capitalize(), int(a.trust), int(u.feed)])
			return true
		if int(u.milk) > 0:
			if float(a.milk) < 1.0:
				_world.msg("%s no tiene leche ahora: vuelve en un rato" % _label(a).capitalize())
			elif not inv.remove(P, "cubo", 1):
				_world.msg("Necesitas un cubo para ordeñar (fabrícalo con madera)")
			else:
				a.milk = float(a.milk) - 1.0
				inv.add(P, "cubo_leche", 1)
				_world.fx({"k": "burst", "p": a.pos + Vector3(0, .6, 0), "c": "#f4f1e6"})
				_world.msg("Ordeñas %s: +1 cubo de leche (quedan %d)" % [_label(a), int(floor(float(a.milk)))])
			return true
		return false
	if code == KEY_H and a.tamed:
		if a.leash:
			_release(a)
			_world.msg("Sueltas a %s: se queda pastando aquí" % _label(a))
		elif int(P.inv.get("cuerda", 0)) < 1:
			_world.msg("Necesitas una cuerda para atar %s (fabrícala con cuero)" % _label(a))
		else:
			a.leash = true
			a.state = "walk"
			_rope_make(a)
			_world.msg("Atas una cuerda al cuello de %s: te seguirá. [H] para soltarla" % _label(a))
		return true
	return false


func _tame(a: Dictionary, h) -> void:
	if h != null:
		(h.animals as Array).erase(a)
	a.tamed = true
	a.home = Vector2(a.pos.x, a.pos.z)
	a.milk = float(HUSB[a.kind].milk)
	a.state = "idle"
	a.t = 3.0
	_own.append(a)
	_world.msg("¡Has domado %s! Ordéñala con un cubo (E) o átala con una cuerda (H)" % _label(a))


func _release(a: Dictionary) -> void:
	a.leash = false
	a.home = Vector2(a.pos.x, a.pos.z)
	a.state = "graze"
	a.t = 8.0
	if a.rope != null:
		(a.rope as Node3D).queue_free()
		a.rope = null


func _think_own(a: Dictionary, player: Vector3, camera: Vector3, dt: float) -> void:
	var node: Node3D = a.node
	var cam_d := camera.distance_to(a.pos)
	var active: bool = a.leash or cam_d < UNLOAD_DISTANCE
	node.visible = active and visible
	if not active:
		return
	var k: Dictionary = a.k
	var u: Dictionary = HUSB[a.kind]
	var rng: RandomNumberGenerator = a.rng
	if int(u.milk) > 0:
		a.milk = minf(float(u.milk), float(a.milk) + dt / float(u.every))
	var here := Vector2(a.pos.x, a.pos.z)
	var want := 0.0
	var dir := Vector2.ZERO
	var pp := Vector2(player.x, player.z)
	a.t = float(a.t) - dt
	a.driven = maxf(0.0, float(a.driven) - dt)
	a.scared = maxf(0.0, float(a.scared) - dt)
	if float(a.scared) > 0.0 and not a.leash: # huye del depredador que le persigue (a.threat)
		var away := here - Vector2(a.threat.x, a.threat.z)
		dir = away.normalized() if away.length() > .01 else Vector2.from_angle(float(a.yaw))
		want = float(k.run)
		a.state = "flee"
	elif float(a.driven) > 0.0 and not a.leash: # el lobo pastor la empuja hacia ti
		var to_p := pp - here
		if to_p.length() > 5.5:
			dir = to_p.normalized()
			want = float(k.walk) * 1.5
			a.state = "walk"
		else:
			a.driven = 0.0
			a.state = "idle"
			a.t = 6.0
			a.home = here
	elif a.leash:
		var d := here.distance_to(pp)
		if d > ROPE_MAX:
			_release(a)
			_world.msg("Se suelta la cuerda: te has alejado demasiado")
			return
		if d > 3.3:
			dir = (pp - here).normalized()
			want = clampf((d - 2.4) * 1.3, float(k.walk), float(k.run) * .9)
			a.state = "flee" if want > float(k.walk) * 1.7 else "walk"
		else:
			a.state = "idle"
			var look := pp - here
			if look.length() > .1:
				a.yaw = lerp_angle(float(a.yaw), atan2(-look.x, -look.y), 1.0 - exp(-dt * 2.0))
	else:
		match String(a.state):
			"walk":
				var to: Vector2 = (a.target as Vector2) - here
				if to.length() < .6 or a.t <= 0.0:
					a.state = "graze" if rng.randf() < .7 else "idle"
					a.t = rng.randf_range(6.0, 14.0)
				else:
					dir = to.normalized()
					want = float(k.walk) * .8
			_:
				if a.t <= 0.0:
					if rng.randf() < .45:
						a.state = "walk"
						a.t = 12.0
						a.target = _own_target(a)
					else:
						a.state = "graze" if a.state == "idle" else "idle"
						a.t = rng.randf_range(5.0, 12.0)
	# no se meten en el jugador ni unos en otros
	var off := here - pp
	if off.length() < float(k.body) + .8 and off.length() > .001:
		dir += off.normalized() * 2.0
		want = maxf(want, float(k.walk))
	a.speed = move_toward(float(a.speed), want, dt * 2.5)
	if dir.length() > .01 and float(a.speed) > .02:
		dir = _avoid(here, dir.normalized(), a)
		a.yaw = _turn_to(float(a.yaw), atan2(-dir.x, -dir.y), float(k.turn) * dt * (1.5 if a.state == "flee" else 1.0))
		var fwd := Vector2(-sin(float(a.yaw)), -cos(float(a.yaw)))
		var next := here + fwd * float(a.speed) * dt
		if walkable(next, a.rock) and not _world.cols.blocked(next.x, next.y, float(k.body) * .6):
			here = next
		else:
			a.yaw = float(a.yaw) + 3.0 * dt
			a.speed = float(a.speed) * .5
			if a.state == "walk": a.target = _own_target(a)
	a.pos = Vector3(here.x, Land.ground(here.x, here.y), here.y)
	_pose(a, dt)
	_animate(a, cam_d, dt)
	if a.leash:
		_rope_update(a)


func _own_target(a: Dictionary) -> Vector2:
	var rng: RandomNumberGenerator = a.rng
	for tries in 10:
		var q: Vector2 = (a.home as Vector2) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 7.0)
		if walkable(q, a.rock):
			return q
	return a.home


# La cuerda: ROPE_SEGS cilindros finos que cuelgan en curva entre la mano y el cuello.
func _rope_make(a: Dictionary) -> void:
	var rope := Node3D.new()
	rope.name = "Cuerda"
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(.62, .5, .3)
	mat.roughness = 1.0
	var cyl := CylinderMesh.new()
	cyl.top_radius = .022
	cyl.bottom_radius = .022
	cyl.height = 1.0
	cyl.radial_segments = 5
	cyl.rings = 1
	cyl.material = mat
	for i in ROPE_SEGS:
		var m := MeshInstance3D.new()
		m.mesh = cyl
		m.set_meta("no_toon", true)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rope.add_child(m)
	# Lazo alrededor del cuello: un aro de cuerda (toro) con nudo, orientado según el eje del cuello.
	var r: float = float(HUSB[a.kind].ring[2])
	var tor := TorusMesh.new()
	tor.inner_radius = r - .022
	tor.outer_radius = r + .022
	tor.rings = 20
	tor.ring_segments = 6
	tor.material = mat
	var loop := MeshInstance3D.new()
	loop.name = "Lazo"
	loop.mesh = tor
	loop.set_meta("no_toon", true)
	loop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rope.add_child(loop)
	var knot := MeshInstance3D.new()
	knot.name = "Nudo"
	var ball := SphereMesh.new()
	ball.radius = .055
	ball.height = .11
	ball.material = mat
	knot.mesh = ball
	knot.set_meta("no_toon", true)
	rope.add_child(knot)
	add_child(rope)
	a.rope = rope


func _rope_update(a: Dictionary) -> void:
	var rope: Node3D = a.rope
	if rope == null:
		return
	var P = _world.P
	var hand: Vector3 = _hand_point(P.pos)
	var ring: Array = HUSB[a.kind].ring
	var body: Node3D = a.node
	var center: Vector3 = body.transform * Vector3(0, float(ring[1]), -float(a.k.len) * float(ring[0]))
	var axis: Vector3 = (body.transform.basis * Vector3(0, sin(deg_to_rad(42.0)), -cos(deg_to_rad(42.0)))).normalized()
	# El lazo se ajusta al cuello de verdad: entre los huesos «cuello» y «cabeza» del esqueleto (sigue al cuello al pastar o alzar la cabeza).
	if not a.has("sk"):
		var found: Array = body.find_children("*", "Skeleton3D", true, false)
		a.sk = found[0] if not found.is_empty() else null
	var sk: Skeleton3D = a.sk
	if sk != null:
		var bn := sk.find_bone("cuello")
		var bh := sk.find_bone("cabeza")
		if bn >= 0 and bh >= 0:
			var pn: Vector3 = (sk.global_transform * sk.get_bone_global_pose(bn)).origin
			var ph: Vector3 = (sk.global_transform * sk.get_bone_global_pose(bh)).origin
			if pn.distance_to(ph) > .05:
				center = pn.lerp(ph, .42)
				axis = (ph - pn).normalized()
	var rr: float = float(ring[2]) * float(a.scale)
	# aro perpendicular al eje del cuello (el toro de Godot gira alrededor de su Y)
	var rx := axis.cross(Vector3.RIGHT if absf(axis.dot(Vector3.RIGHT)) < .95 else Vector3.FORWARD).normalized()
	var rz := rx.cross(axis)
	var loop: Node3D = rope.get_node("Lazo")
	loop.transform = Transform3D(Basis(rx, axis, rz).scaled_local(Vector3.ONE * float(a.scale)), center)
	var down := (Vector3.DOWN - axis * axis.dot(Vector3.DOWN)).normalized()
	var neck: Vector3 = center + down * rr
	(rope.get_node("Nudo") as Node3D).position = neck
	var sag := maxf(0.0, 4.6 - hand.distance_to(neck)) * .22 # floja si está cerca, tensa si está lejos
	var prev := hand
	for i in ROPE_SEGS:
		var t := float(i + 1) / float(ROPE_SEGS)
		var q := hand.lerp(neck, t) + Vector3(0, -sag * 4.0 * t * (1.0 - t), 0)
		var seg := q - prev
		var len := maxf(seg.length(), .001)
		var y := seg / len
		var x := y.cross(Vector3.RIGHT if absf(y.dot(Vector3.RIGHT)) < .95 else Vector3.FORWARD).normalized()
		var z := x.cross(y)
		(rope.get_child(i) as Node3D).transform = Transform3D(Basis(x, y * len, z), (prev + q) * .5)
		prev = q


var _elf_skel: Skeleton3D
var _elf_hand := -1

## Donde se agarra la cuerda: la mano derecha de la elfa (hueso Hand.R) si juegas con ella; si no, a la altura de la cintura.
func _hand_point(fallback: Vector3) -> Vector3:
	var elf = _game.get("planta_elf") if _game != null else null
	if elf != null and elf.visible and elf.get("loaded") and elf.get("selected"):
		if _elf_skel == null or not is_instance_valid(_elf_skel):
			var found: Array = elf.raiz.find_children("*", "Skeleton3D", true, false)
			_elf_skel = found[0] if not found.is_empty() else null
			_elf_hand = _elf_skel.find_bone("Hand.R") if _elf_skel != null else -1
		if _elf_skel != null and _elf_hand >= 0:
			var bone: Transform3D = _elf_skel.global_transform * _elf_skel.get_bone_global_pose(_elf_hand)
			return bone.origin + bone.basis.y.normalized() * .07 # palma, un poco más allá de la muñeca
	return fallback + Vector3(0, 1.0, 0)


# ---------------------------------------------------------------- lobos pastores y guardianes
# Un lobo domado (carne, E; ver animal_taming.gd) defiende al ganado domado de lobos, osos y bichos
# que se acerquen y, con [,], reúne al que se ha quedado atrás y lo empuja hacia ti.
# Usa las órdenes de mascota de pet_orders.gd (esp = quédate en un punto, atq = ataca a ese enemigo).
const THREATS := ["lobo", "lobo_corrupto", "oso", "arana", "escorpion"]
const GUARD_R := 32.0 # amenaza a esta distancia de un animal domado: los lobos van a por ella
const HERD_TIME := 90.0

var _herding := 0.0
var _guard_acc := 0.0
var _last_msg := ""


func _my_wolves() -> Array:
	var out: Array = []
	if _world == null or _world.P == null:
		return out
	var ids := {}
	for p in _world.P.pets:
		ids[String(p.id)] = true
	for o: Dictionary in _world.ents:
		if o.kind == "lobo" and o.get("tame", false) and ids.has(String(o.id)) and not o.get("dead", false) and not o.get("gone", false):
			out.append(o)
	return out


func _toggle_herding() -> bool:
	if _own.is_empty():
		return false
	var wolves := _my_wolves()
	if wolves.is_empty():
		_world.msg("Para pastorear necesitas un lobo domado (dale carne tras debilitarlo)")
		return true
	if _herding > 0.0:
		_herding = 0.0
		_world.msg("Dejas de pastorear: tus lobos vuelven contigo")
	else:
		_herding = HERD_TIME
		_world.msg("Tus lobos reúnen el ganado y lo llevan hacia ti")
	return true


func _own_loose() -> Array:
	var out: Array = []
	for a: Dictionary in _own:
		if not a.leash:
			out.append(a)
	return out


func _guard_tick(player: Vector3, dt: float) -> void:
	_guard_acc += dt
	if _guard_acc < .4:
		return
	var step := _guard_acc
	_guard_acc = 0.0
	_herding = maxf(0.0, _herding - step)
	var wolves := _my_wolves()
	if wolves.is_empty() or _own.is_empty():
		for a: Dictionary in _own:
			a.driven = 0.0
		return
	# 1) Amenazas cerca de algún animal domado (o atado): defensa; el ganado huye de ellas.
	var threat = null
	var best := GUARD_R
	for o: Dictionary in _world.ents:
		if not (o.kind in THREATS) or o.get("tame", false) or o.get("dead", false) or o.get("gone", false):
			continue
		for a: Dictionary in _own:
			var d := Vector2(o.pos.x - a.pos.x, o.pos.z - a.pos.z).length()
			if d < best:
				best = d; threat = o
			if d < 18.0 and not a.leash:
				a.scared = 3.0
				a.threat = o.pos
	for w in wolves:
		if threat != null:
			if not w.get("guard", false):
				w.guard = true
				w.guard_prev = (w.get("pord", {"o": "seg", "tid": "", "hx": w.pos.x, "hz": w.pos.z}) as Dictionary).duplicate()
				if _last_msg != "def":
					_last_msg = "def"
					_world.msg("Tu lobo defiende al ganado")
			w.pord = {"o": "atq", "tid": String(threat.id), "hx": w.pos.x, "hz": w.pos.z}
		elif w.get("guard", false):
			w.guard = false
			w.pord = w.get("guard_prev", {"o": "seg", "tid": "", "hx": w.pos.x, "hz": w.pos.z})
			_last_msg = ""
	if threat != null:
		return
	# 2) Pastoreo: cada lobo se pone detrás de un animal rezagado y lo empuja hacia el jugador.
	if _herding <= 0.0:
		for w in wolves:
			if w.get("herd_prev", null) != null:
				w.pord = w.herd_prev
				w.herd_prev = null
		return
	var strays: Array = []
	for a: Dictionary in _own_loose():
		var dp := Vector2(a.pos.x - player.x, a.pos.z - player.z).length()
		if dp > 7.0 and dp < 140.0:
			strays.append([dp, a])
	strays.sort_custom(func(x, y): return x[0] > y[0])
	if strays.is_empty():
		_herding = 0.0
		for w in wolves:
			if w.get("herd_prev", null) != null:
				w.pord = w.herd_prev
				w.herd_prev = null
		_world.msg("El ganado está reunido")
		return
	var i := 0
	for w in wolves:
		var a: Dictionary = strays[i % strays.size()][1]
		i += 1
		if w.get("herd_prev", null) == null:
			w.herd_prev = (w.get("pord", {"o": "seg", "tid": "", "hx": w.pos.x, "hz": w.pos.z}) as Dictionary).duplicate()
		var away := Vector2(a.pos.x - player.x, a.pos.z - player.z).normalized()
		var spot := Vector2(a.pos.x, a.pos.z) + away * 4.5 # detrás del animal, visto desde ti
		w.pord = {"o": "esp", "tid": "", "hx": spot.x, "hz": spot.y}
		if Vector2(w.pos.x - a.pos.x, w.pos.z - a.pos.z).length() < 10.0:
			a.driven = 2.5


## Rodea casas, vallas y arbustos: prueba el rumbo pedido y, si choca a poca distancia, giros crecientes a un lado y a otro.
func _avoid(here: Vector2, dir: Vector2, a: Dictionary) -> Vector2:
	var look: float = float(a.k.body) + 1.6
	for deg in [0.0, 30.0, -30.0, 60.0, -60.0, 90.0, -90.0, 130.0, -130.0]:
		var d := dir.rotated(deg_to_rad(deg))
		var q := here + d * look
		if walkable(q, a.rock) and not _world.cols.blocked(q.x, q.y, float(a.k.body) * .6):
			return d
	return dir
