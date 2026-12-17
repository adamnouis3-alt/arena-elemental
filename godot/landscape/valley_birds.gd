extends Node3D
## Aves del valle con los rigs de vuelo ya revisados (eagle_flight.glb y crow_flight.glb, vía
## avian_flight_model.gd: idle, takeoff, fly, glide, land):
## - Águilas reales que ciclan en térmicas sobre el valle: planean casi siempre, aletean a ratos,
##   se ladean en el giro y suben y bajan con la térmica.
## - Un bando de cornejas que busca comida en el prado (saltitos, picotazos, se giran); si el jugador
##   se acerca despegan todas, vuelan en bando, dan una vuelta y se posan en otro sitio del prado.
## El águila posada del Mirador de la Umbría (valley_trail_eagle.gd) y la corneja del tocón siguen igual.
## Lejos: menos fotogramas de animación, sin sombras y recorte por distancia de cada malla.
const Land := preload("res://landscape/valley_data.gd")
const Whole := preload("res://landscape/avian_flight_model.gd")
const Livestock := preload("res://landscape/valley_livestock.gd")
const BushCover := preload("res://scripts/sim/bush_cover.gd")
const EAGLE := "res://assets/fauna_valle/eagle_flight.glb"
const CROW := "res://assets/fauna_valle/crow_flight.glb"
const BASE_FLAG := "--aves-valle-base"
# Térmicas: centro, radio, altura sobre el suelo, número de águilas.
const THERMALS := [
	[Vector2(70., 300.), 46., 58., 2],
	[Vector2(520., -170.), 55., 70., 1],
]
const CROW_FIELD := Vector2(-6., 362.) # prado junto a la salida, al oeste de la Pradera de la Loma
const CROWS := 7
const CROW_SCALE := .78 # el rig mide ~1,3 m de envergadura: corneja real ~0,95 m
const CROW_FEAR := 13.0
const LOAD_DISTANCE := 260.0
const SHADOW_DISTANCE := 26.0

var _world
var _eagles: Array[Dictionary] = []
var _crows: Array[Dictionary] = []
var _flock := {"state": "ground", "t": 0.0, "home": CROW_FIELD, "target": CROW_FIELD, "leader": Vector3.ZERO, "lvel": Vector3.ZERO, "rest": 40.0}
var _frame := 0
var _clock := 0.0
var _rng := RandomNumberGenerator.new()


static func enabled() -> bool:
	return not OS.get_cmdline_user_args().has(BASE_FLAG)


static func install(game: Node3D) -> Node3D:
	if not enabled():
		return null
	var layer := new()
	layer.name = "AvesDelValle"
	layer._world = game.world
	layer._rng.seed = 77131
	game.add_child(layer)
	layer._build()
	return layer


func _build() -> void:
	var n := 0
	for th: Array in THERMALS:
		for i in int(th[3]):
			var holder := Node3D.new()
			holder.name = "AguilaReal_%d" % n
			add_child(holder)
			var rig: Node3D = Whole.create(EAGLE, holder, 420., 30.)
			if rig == null:
				holder.queue_free(); continue
			_cast(rig, false)
			_eagles.append({"node": holder, "rig": rig, "center": th[0], "r": float(th[1]) * (1.0 + .28 * i), "alt": float(th[2]) + 9.0 * i,
				"ang": _rng.randf() * TAU, "dir": 1.0 if (n % 2 == 0) else -1.0, "v": 10.5 + _rng.randf() * 2.0,
				"flap": 0.0, "next_flap": _rng.randf_range(8.0, 20.0), "acc": 0.0, "roll": 0.0, "clip": ""})
			n += 1
	if not Livestock.walkable(CROW_FIELD, false):
		_flock.home = Livestock._find_home(CROW_FIELD, false)
	_flock.target = _flock.home
	for i in CROWS:
		var holder := Node3D.new()
		holder.name = "Corneja_%d" % i
		add_child(holder)
		var rig: Node3D = Whole.create(CROW, holder, 120., 8.)
		if rig == null:
			holder.queue_free(); continue
		holder.scale = Vector3.ONE * CROW_SCALE * _rng.randf_range(.94, 1.06)
		_cast(rig, false)
		var spot: Vector2 = _flock.home + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(.5, 5.5)
		var c := {"node": holder, "rig": rig, "pos": Vector3(spot.x, Land.ground(spot.x, spot.y), spot.y), "yaw": _rng.randf() * TAU,
			"act": "idle", "t": _rng.randf_range(.5, 3.0), "hop_from": Vector3.ZERO, "hop_to": Vector3.ZERO, "peck": 0.0,
			"vel": Vector3.ZERO, "off": Vector3(_rng.randf_range(-4, 4), _rng.randf_range(-1.5, 1.5), _rng.randf_range(-4, 4)),
			"delay": 0.0, "clip": "", "acc": 0.0, "shadow": false, "air": false, "land_spot": spot, "lt": 0.0,
			"neck": rig.skeleton.find_bone("neck"), "head": rig.skeleton.find_bone("head")}
		_crows.append(c)
		_play(c, "idle", 0.0)
		rig.player.seek(_rng.randf() * rig.player.current_animation_length, true)
	print("VALLE_AVES aguilas=", _eagles.size(), " cornejas=", _crows.size(), " prado=", _flock.home)


func _cast(rig: Node3D, on: bool) -> void:
	for m: MeshInstance3D in rig.find_children("*", "MeshInstance3D", true, false):
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _play(b: Dictionary, clip: String, blend: float) -> void:
	if b.clip == clip: return
	b.clip = clip
	var ap: AnimationPlayer = b.rig.player
	ap.play(clip, blend)


## Avanza la animación; lejos de la cámara, solo uno de cada `every` fotogramas (con el tiempo acumulado).
func _advance(b: Dictionary, dt: float, cam_d: float, speed: float = 1.0) -> void:
	var every := 1 if cam_d < 45.0 else (2 if cam_d < 120.0 else 4)
	b.acc = float(b.acc) + dt
	if _frame % every != 0: return
	(b.rig.player as AnimationPlayer).advance(float(b.acc) * speed)
	b.acc = 0.0


func update_view(player: Vector3, camera: Vector3, on: bool, dt: float) -> void:
	visible = on
	if not on: return
	_frame += 1
	_clock += dt
	for e in _eagles: _eagle(e, camera, dt)
	if Vector2(player.x, player.z).distance_to(_flock.home) < LOAD_DISTANCE or _flock.state != "ground":
		_crow_flock(player, camera, dt)


# ---------------------------------------------------------------- águilas
func _eagle(e: Dictionary, camera: Vector3, dt: float) -> void:
	var v: float = e.v
	var r: float = e.r
	# La térmica deriva despacio con el viento.
	var c: Vector2 = e.center + Vector2(sin(_clock * .011 + r), cos(_clock * .009 + r)) * 14.0
	var w: float = float(e.dir) * v / r
	e.ang = float(e.ang) + w * dt
	var p2 := c + Vector2(cos(e.ang), sin(e.ang)) * r * (1.0 + .08 * sin(_clock * .07 + r))
	var ground := Land.ground(p2.x, p2.y)
	var alt: float = maxf(ground, Land.ground(c.x, c.y)) + float(e.alt) + 9.0 * sin(_clock * .05 + r * .1)
	var holder: Node3D = e.node
	var prev := holder.position
	var pos := Vector3(p2.x, alt, p2.y)
	if prev == Vector3.ZERO: prev = pos - Vector3(-sin(e.ang), 0, cos(e.ang)) * float(e.dir) * v * dt
	var vel := (pos - prev) / maxf(dt, .001)
	holder.position = pos
	if vel.length() > .1:
		var yaw := atan2(vel.x, vel.z)
		var pitch := -asin(clampf(vel.y / vel.length(), -.5, .5))
		# Ladeo de un planeo en espiral: tan(alabeo) = v² / (g·r).
		var bank := atan(v * v / (9.8 * r))
		e.roll = lerpf(float(e.roll), -bank * signf(w), 1.0 - exp(-dt * 1.5))
		holder.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, float(e.roll))
	# Aletea unos segundos de vez en cuando (al ganar altura); el resto, planea.
	e.next_flap = float(e.next_flap) - dt
	if e.next_flap <= 0.0:
		e.flap = _rng.randf_range(2.0, 4.0)
		e.next_flap = _rng.randf_range(14.0, 30.0)
	e.flap = float(e.flap) - dt
	_play(e, "fly" if e.flap > 0.0 else "glide", .4)
	_advance(e, dt, camera.distance_to(pos), .9)


# ---------------------------------------------------------------- cornejas
func _crow_flock(player: Vector3, camera: Vector3, dt: float) -> void:
	var f := _flock
	f.t = float(f.t) + dt
	var P = _world.P
	var sneaking: bool = P != null and P.sneak
	var running: bool = P != null and float(P.hs) > 4.5
	var hidden: bool = P != null and BushCover.inside(_world, P.pos)
	var fear: float = CROW_FEAR * (1.5 if running else 1.0) * (.55 if sneaking else 1.0) * (.6 if hidden else 1.0)
	match String(f.state):
		"ground":
			var near := false
			for c in _crows:
				if Vector2(player.x - c.pos.x, player.z - c.pos.z).length() < fear and P != null and P.dead <= 0.0:
					near = true
			# a veces cambian de sitio solas
			if near or f.t > float(f.rest):
				_take_off(player, near)
		"air":
			var to: Vector3 = Vector3(f.target.x, Land.ground(f.target.x, f.target.y) + 14.0, f.target.y) - f.leader
			var flat := Vector2(to.x, to.z).length()
			var want: Vector3
			if f.t < 3.0:
				# primero suben y se alejan de quien las asustó
				var away := Vector3(f.leader.x - player.x, 0, f.leader.z - player.z).normalized()
				want = (away + Vector3.UP * .9).normalized() * 7.5
			elif f.t < 9.0 or flat > 18.0:
				want = to.normalized() * 9.0 + Vector3(sin(f.t * .8), 0, cos(f.t * .8)) * 2.5
			else:
				f.state = "landing"; f.t = 0.0
				for c in _crows: c.land_spot = _land_spot(f.target)
				want = Vector3.ZERO
			f.lvel = (f.lvel as Vector3).lerp(want, 1.0 - exp(-dt * 1.2))
			f.leader = f.leader + f.lvel * dt
		"landing":
			var all_down := true
			for c in _crows:
				if c.air: all_down = false
			if all_down:
				f.state = "ground"; f.t = 0.0; f.home = f.target; f.rest = _rng.randf_range(45.0, 90.0)
	for c in _crows:
		var cam_d := camera.distance_to(c.pos)
		if c.air: _crow_air(c, dt)
		else: _crow_ground(c, player, dt)
		_crow_pose(c, dt)
		_advance(c, dt, cam_d)
		_crow_peck(c)
		var shadow := cam_d < SHADOW_DISTANCE
		if shadow != c.shadow:
			c.shadow = shadow
			_cast(c.rig, shadow)


func _take_off(player: Vector3, scared: bool) -> void:
	var f := _flock
	f.state = "air"; f.t = 0.0
	var mid := Vector3.ZERO
	for c in _crows: mid += c.pos
	mid /= float(maxi(1, _crows.size()))
	f.leader = mid + Vector3.UP * 1.0
	f.lvel = Vector3.ZERO
	# nuevo prado: lejos del jugador, a 40-70 m
	var away := Vector2(mid.x - player.x, mid.z - player.z).normalized() if scared else Vector2.from_angle(_rng.randf() * TAU)
	var best: Vector2 = _flock.home
	for tries in 16:
		var q := Vector2(mid.x, mid.z) + away.rotated(_rng.randf_range(-.9, .9)) * _rng.randf_range(40.0, 70.0)
		if Livestock.walkable(q, false) and not _world.cols.blocked(q.x, q.y, 2.0):
			best = q; break
	f.target = best
	for c in _crows:
		c.air = true
		c.delay = _rng.randf_range(0.0, .45) if scared else _rng.randf_range(0.0, 1.5)
		c.lt = 0.0
		c.vel = Vector3.ZERO
		c.peck = 0.0


func _land_spot(center: Vector2) -> Vector2:
	for tries in 8:
		var q := center + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(.6, 6.0)
		if Livestock.walkable(q, false): return q
	return center


func _crow_air(c: Dictionary, dt: float) -> void:
	var f := _flock
	c.lt = float(c.lt) + dt
	if c.lt < c.delay:
		return
	var t: float = float(c.lt) - float(c.delay)
	if f.state == "landing":
		var spot: Vector2 = c.land_spot
		var g := Land.ground(spot.x, spot.y)
		var to: Vector3 = Vector3(spot.x, g, spot.y) - (c.pos as Vector3)
		var dist: float = to.length()
		if dist < .25:
			c.air = false; c.pos = Vector3(spot.x, g, spot.y); c.vel = Vector3.ZERO
			c.act = "idle"; c.t = _rng.randf_range(.8, 2.5)
			_play(c, "idle", .25)
			return
		var sp := clampf(dist * 1.1, 1.2, 8.0)
		c.vel = (c.vel as Vector3).lerp(to.normalized() * sp, 1.0 - exp(-dt * 2.5))
		_play(c, "land" if dist < 3.0 else "glide", .2)
	else:
		if t < .9:
			_play(c, "takeoff", .1)
		else:
			# en bando: cada una sigue su hueco alrededor del guía, con algo de vaivén
			var slot: Vector3 = f.leader + (c.off as Vector3).rotated(Vector3.UP, f.t * .3) + Vector3(0, sin(f.t * 2.0 + c.off.x) * .6, 0)
			var to: Vector3 = slot - (c.pos as Vector3)
			c.vel = (c.vel as Vector3).lerp(to * 1.6 + f.lvel, 1.0 - exp(-dt * 2.2))
			var climbing: bool = c.vel.y > .5 or fposmod(f.t + c.off.z, 4.0) < 2.6
			_play(c, "fly" if climbing else "glide", .2)
		if t < .9:
			c.vel = (c.vel as Vector3).lerp(Vector3(0, 3.2, 0) + (c.pos - Vector3(_world.P.pos.x, c.pos.y, _world.P.pos.z)).normalized() * 2.5, 1.0 - exp(-dt * 4.0))
	c.pos = c.pos + c.vel * dt
	var floor := Land.ground(c.pos.x, c.pos.z)
	if c.pos.y < floor and f.state != "landing": c.pos.y = floor + .05


## Picotear, dar saltitos y girarse; con el clip idle de fondo (alas plegadas).
func _crow_ground(c: Dictionary, player: Vector3, dt: float) -> void:
	c.t = float(c.t) - dt
	match String(c.act):
		"hop":
			var k := clampf(1.0 - float(c.t) / .32, 0.0, 1.0)
			var p: Vector3 = (c.hop_from as Vector3).lerp(c.hop_to, k)
			p.y = Land.ground(p.x, p.z) + sin(k * PI) * .11
			c.pos = p
			if c.t <= 0.0:
				c.act = "idle"; c.t = _rng.randf_range(.3, 1.4)
		"peck":
			c.peck = clampf(float(c.peck) + dt * 4.0, 0.0, 999.0)
			if c.t <= 0.0:
				c.act = "idle"; c.t = _rng.randf_range(.4, 1.6); c.peck = 0.0
		_:
			if c.t <= 0.0:
				var roll := _rng.randf()
				if roll < .45:
					c.act = "peck"; c.t = _rng.randf_range(.6, 1.8); c.peck = 0.0
				elif roll < .85:
					# saltito: hacia delante o de lado; sin alejarse del bando
					var home: Vector2 = _flock.home
					var dir := Vector2(sin(c.yaw), cos(c.yaw)).rotated(_rng.randf_range(-1.0, 1.0))
					if Vector2(c.pos.x, c.pos.z).distance_to(home) > 6.0:
						dir = (home - Vector2(c.pos.x, c.pos.z)).normalized()
					var to := Vector2(c.pos.x, c.pos.z) + dir * _rng.randf_range(.25, .5)
					c.yaw = atan2(dir.x, dir.y)
					c.act = "hop"; c.t = .32; c.hop_from = c.pos; c.hop_to = Vector3(to.x, 0, to.y)
				else:
					c.yaw = float(c.yaw) + _rng.randf_range(-1.6, 1.6)
					c.act = "idle"; c.t = _rng.randf_range(.5, 1.5)
	c.pos.y = Land.ground(c.pos.x, c.pos.z) + (sin(clampf(1.0 - float(c.t) / .32, 0., 1.) * PI) * .11 if c.act == "hop" else 0.0)


func _crow_pose(c: Dictionary, dt: float) -> void:
	var holder: Node3D = c.node
	holder.position = c.pos
	if c.air and (c.vel as Vector3).length() > .3:
		var v: Vector3 = c.vel
		var yaw := atan2(v.x, v.z)
		c.yaw = lerp_angle(float(c.yaw), yaw, 1.0 - exp(-dt * 5.0))
		var pitch := -asin(clampf(v.y / v.length(), -.6, .6)) * .6
		holder.basis = (Basis(Vector3.UP, float(c.yaw)) * Basis(Vector3.RIGHT, pitch)).scaled(holder.scale)
	else:
		holder.basis = Basis(Vector3.UP, float(c.yaw)).scaled(holder.scale)


## Picotazo: el cuello y la cabeza bajan al suelo y vuelven (encima del clip).
func _crow_peck(c: Dictionary) -> void:
	if c.air or c.act != "peck" or int(c.neck) < 0: return
	var sk: Skeleton3D = c.rig.skeleton
	var dip := maxf(0.0, sin(float(c.peck) * PI * 1.6))
	sk.set_bone_pose_rotation(c.neck, sk.get_bone_pose_rotation(c.neck) * Quaternion(Vector3.RIGHT, .9 * dip))
	if int(c.head) >= 0:
		sk.set_bone_pose_rotation(c.head, sk.get_bone_pose_rotation(c.head) * Quaternion(Vector3.RIGHT, .5 * dip))


# ---------------------------------------------------------------- revisión
func flock_state() -> Dictionary:
	var air := 0
	for c in _crows:
		if c.air: air += 1
	return {"estado": _flock.state, "en_el_aire": air, "cornejas": _crows.size(), "prado": _flock.home, "aguilas": _eagles.size()}


func review_spots() -> Array:
	var home: Vector2 = _flock.home
	return [
		{"name": "cornejas_suelo", "player": home + Vector2(30, 20), "wait": 120, "kind": "crow"},
		{"name": "cornejas_despegando", "player": home + Vector2(16, 10), "walk": home, "wait": 75, "kind": "crow"},
		{"name": "cornejas_bandada", "player": home + Vector2(20, 14), "wait": 150, "kind": "crow_air"},
		{"name": "aguila_planeando", "player": THERMALS[0][0] + Vector2(10, 10), "wait": 90, "kind": "eagle"},
		{"name": "aguila_cerca", "player": THERMALS[0][0] + Vector2(10, 10), "wait": 30, "kind": "eagle_close"},
	]


func review_view(spot: Dictionary) -> Array:
	match String(spot.kind):
		"eagle", "eagle_close":
			var e: Dictionary = _eagles[0]
			var p: Vector3 = e.node.position
			if spot.kind == "eagle_close":
				var back: Vector3 = -(e.node.basis.z.normalized())
				return [p + back * 7.0 + Vector3.UP * 2.0 + e.node.basis.x.normalized() * 3.0, p]
			# Desde el suelo, a un lado del jugador, mirando a la térmica.
			var side: Vector2 = spot.player + Vector2(-6, 4)
			var g: Vector3 = Vector3(side.x, Land.ground(side.x, side.y) + 2.5, side.y)
			return [g + (p - g).normalized() * maxf(0.0, (p - g).length() - 38.0), p]
		_:
			var mid := Vector3.ZERO
			for c in _crows: mid += c.pos
			mid /= float(maxi(1, _crows.size()))
			if spot.kind == "crow_air":
				return [mid + Vector3(9, -3, 9), mid]
			return [mid + Vector3(5.5, 2.2, 4.5), mid + Vector3(0, .3, 0)]
