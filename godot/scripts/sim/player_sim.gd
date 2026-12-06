## Player movement/survival: port of updatePlayer, jumpPress, setFly, dash, die, respawn
## (mundo.html ~1793-1814 and ~1939-1996). Animation/visual parts are left to the scene layer.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Pets := preload("res://scripts/sim/pets.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Duel := preload("res://scripts/sim/duel.gd")

static var _last_space := -1e9
const SNEAK_SPD := 0.5 # sneaking (P.sneak, key N): half walking speed
## Mobility (not in the reference; the reference speeds, jump, dash and stamina costs are unchanged):
const TURN_RATE := 11.0 # rad/s: while running on the ground the heading swings toward the input (no snap)
const TURN_MIN_HS := 2.0 # below this speed (or reversing) the reference's direct lerp applies
const ROLL_T := 0.5 # dodge roll after a ground dash (C): visual roll + momentum
const ROLL_IFRAME := 0.3 # i-frames from the start of a ground roll (the dash's .2 s, a bit longer)
const SLIDE_SLOPE := 1.0 # terrain steeper than this (rise/run ≈ 45°) slides you down unless you climb
const SLIDE_ACC := 14.0
const SLIDE_MAX := 12.0
const LAND_VY := 5.0 # landing faster than this (m/s down) dips the body (land_t / land_k)
const LAND_T := 0.3
const MANTLE_MAX := 1.6 # ledge height (above the ground you jumped from) you can pull yourself onto
const MANTLE_T := 0.45
const MANTLE_ST := 6.0


## Toggles sneaking (npc_ai.gd: much harder to see and hear).
static func toggle_sneak(w) -> void:
	var P = w.P
	if P.dead > 0 or P.fly or P.swim or P.mount != null or String(P.cap) == "ko" or String(P.cap) == "drag":
		P.sneak = false
		return
	P.sneak = not P.sneak
	w.msg("Te agachas: sigilo" if P.sneak else "Dejas de agacharte")


## wishDir(): [forward, strafe] from input
static func wish_dir(w) -> Array:
	if not w.playing or w.ui_open or w.P.stun > 0: # stun: guard broken (duel.gd)
		return [0.0, 0.0]
	return [float(w.input.fw), float(w.input.st)]


static func update_player(w, dt: float, _t: float) -> void:
	var P = w.P
	P.hurt_t = maxf(0, P.hurt_t - dt)
	P.dash_cd = maxf(0, P.dash_cd - dt)
	P.gather_cd = maxf(0, P.gather_cd - dt)
	P.elix_t = maxf(0, P.elix_t - dt)
	P.dash_t = maxf(0, P.dash_t - dt)
	for e in P.cd:
		P.cd[e] = maxf(0, P.cd[e] - dt)
	P.face_t -= dt
	P.cast_t -= dt
	P.roll_t = maxf(0, P.roll_t - dt)
	P.land_t = maxf(0, P.land_t - dt)
	if P.dead > 0:
		P.mantle = null
		P.roll_t = 0
		P.slide = false
		P.atk = null
		Duel.reset_player(P)
		P.dead -= dt
		P.hs = 0
		if P.dead <= 0:
			respawn(w)
		return
	if load("res://scripts/sim/capture.gd").player_tick(w, dt): # knocked out / dragged: no action
		P.mantle = null
		return
	if load("res://scripts/sim/afflictions.gd").player_tick(w, dt): # pinned / knocked down / grabbed by a creature
		return
	if P.mantle != null:
		_mantle_tick(w, dt)
		Duel.tick_player(w, dt)
		Combat.update_atk(w, dt)
		return
	var wd := wish_dir(w)
	var fw: float = wd[0]
	var st: float = wd[1]
	var a: float = P.yaw
	var wx := sin(a) * fw - cos(a) * st
	var wz := cos(a) * fw + sin(a) * st
	var wl := JS.hypot(wx, wz)
	var dx := wx / wl if wl > 1 else wx
	var dz := wz / wl if wl > 1 else wz
	var hv := Vector2(P.vel.x, P.vel.z)
	if wl > 0.1 and P.on_ground and not P.fly and not P.swim and P.dash_t <= 0 and hv.length() > TURN_MIN_HS:
		# smoother turning: swing the heading toward the input at TURN_RATE (a reversal still skids through 0)
		var cur := hv.angle()
		var want := Vector2(dx, dz).angle()
		var da := wrapf(want - cur, -PI, PI)
		if absf(da) < 2.4:
			var mx := TURN_RATE * dt * (1.0 if P.mount == null else 0.7)
			var rot := clampf(da, -mx, mx)
			var ang := cur + rot
			var m := Vector2(dx, dz).length()
			dx = cos(ang) * m
			dz = sin(ang) * m
			hv = hv.rotated(rot) # carry the momentum round the turn
			P.vel.x = hv.x
			P.vel.z = hv.y
	var ctl: bool = w.playing and not w.ui_open
	var shift: bool = (ctl and w.input.run) or P.run
	var up: bool = ctl and w.input.up
	var down: bool = ctl and w.input.down
	var g0: float = Terrain.ground(P.pos.x, P.pos.z)
	P.swim = not P.fly and g0 < -0.9 and P.pos.y < -0.6
	if P.swim and P.mount != null:
		Pets.dismount(w)
		w.msg("Tu montura no nada")
	var want_run := false
	var vel: Vector3 = P.vel
	if P.fly:
		var pt: float = P.pitch - 0.18
		var cp := cos(pt)
		var spt := sin(pt)
		var boost: bool = shift and P.mp > 1
		var spd := 22.0 if boost else 12.0
		var vx := sin(a) * cp * fw - cos(a) * st
		var vy := -spt * fw + (1.0 if up else 0.0) - (1.0 if down else 0.0)
		var vz := cos(a) * cp * fw + sin(a) * st
		var l := JS.hypot3(vx, vy, vz)
		if l > 1:
			vx /= l
			vy /= l
			vz /= l
		var k := minf(1, dt * 3)
		if P.dash_t <= 0:
			vel.x = JS.lerp_js(vel.x, vx * spd, k)
			vel.z = JS.lerp_js(vel.z, vz * spd, k)
		vel.y = JS.lerp_js(vel.y, vy * spd * 0.8, k)
		P.mp -= (9.0 if boost else 4.0) * dt * (0.6 if P.bonus.fly else 1.0) * (1.0 - P.skv("ala") * 0.08) # Alas ligeras
		if P.mp <= 0:
			P.mp = 0
			P.fly = false
			w.msg("Sin maná: dejas de volar")
		P.climb = false
	else:
		want_run = shift and wl > 0.1 and P.st > 2 and not P.swim
		var speed: float
		if P.swim:
			speed = 3.4
		elif P.mount != null:
			var M: Dictionary = Ref.mount(P.mount.kind)
			speed = float(M.run) if want_run else float(M.spd)
		else:
			var atk_mul := 1.0
			if P.atk != null:
				atk_mul = 0.4 if (P.atk.w == "mandoble" or P.atk.w == "hacha") else 0.75
			if want_run or P.swim or P.fly or P.mount != null:
				P.sneak = false # running / swimming / riding ends the sneak
			speed = (10.0 if want_run else (5.4 * SNEAK_SPD if P.sneak else 5.4)) * P.spd_mul() * atk_mul * Duel.move_mul(P)
			if P.chan != null: # cargando un hechizo (spells.gd): media velocidad
				speed *= 0.5
		P.climb = false
		if wl > 0.1 and P.on_ground and not P.swim and w.cols.cave_at(P.pos.x, P.pos.z, P.pos.y) == null: # not in a dungeon (dungeons.gd)
			var nx: float = P.pos.x + dx * 0.6
			var nz: float = P.pos.z + dz * 0.6
			var g1 := Terrain.ground(nx, nz)
			var sl := Terrain.slope_at(nx, nz)
			if sl > 1.15 and g1 > g0 + 0.05 and g1 >= P.pos.y - 0.1:
				if P.st > 1 and P.mount == null:
					P.climb = true
					speed = 2.6
					P.st -= 14 * dt
				else:
					speed = 0
		P.slide = false
		var sdn := Vector2.ZERO
		if P.on_ground and not P.climb and not P.swim and P.mount == null and P.dash_t <= 0:
			sdn = _slide_dir(w, P, dx, dz)
			P.slide = sdn != Vector2.ZERO
		if P.slide:
			# sliding down a steep slope: gravity along the fall line, little control, no stamina regen trick
			var sl0 := Terrain.slope_at(P.pos.x, P.pos.z)
			var acc := SLIDE_ACC * minf(1.0, 0.35 + (sl0 - SLIDE_SLOPE))
			vel.x += sdn.x * acc * dt + dx * speed * 0.6 * dt
			vel.z += sdn.y * acc * dt + dz * speed * 0.6 * dt
			var hl := JS.hypot(vel.x, vel.z)
			if hl > SLIDE_MAX:
				vel.x *= SLIDE_MAX / hl
				vel.z *= SLIDE_MAX / hl
		elif P.dash_t <= 0:
			var k2 := minf(1, dt * (10.0 if (P.on_ground or P.swim) else 2.5))
			vel.x = JS.lerp_js(vel.x, dx * speed, k2)
			vel.z = JS.lerp_js(vel.z, dz * speed, k2)
		if P.swim:
			vel.y = JS.lerp_js(vel.y, 3.0 if up else (-0.75 - P.pos.y) * 3, minf(1, dt * 4))
		else:
			vel.y -= (8.0 if P.dash_t > 0 else 22.0) * dt
		if P.climb:
			vel.y = maxf(vel.y, 0)
	if want_run and not P.climb:
		P.st = maxf(0, P.st - (6.0 if P.mount != null else 16.0) * dt)
	elif not P.climb and P.dash_t <= 0 and not P.grd: # no regen behind a raised guard (duel.gd)
		P.st = minf(P.mst(), P.st + (22.0 if P.on_ground else 10.0) * dt * (1.0 + P.skv("agu") * 0.15)) # Aguante
	var pos: Vector3 = P.pos + vel * dt
	var p2: Vector2 = w.cols.push_out_xz(pos.x, pos.z, 0.38, pos.y) # pos.y: dungeon walls underground (dungeons.gd)
	p2 = w.cols.push_boxes_xz(p2.x, p2.y, 0.38, pos.y, 1.8)
	pos.x = JS.clampf_js(p2.x, -Terrain.HALF + 10, Terrain.HALF - 10)
	pos.z = JS.clampf_js(p2.y, -Terrain.HALF + 10, Terrain.HALF - 10)
	pos.y = minf(pos.y, 190)
	if not P.fly and w.cols.ledge_blocked(pos.x, pos.z, pos.y) and _try_mantle(w, dx, dz, pos):
		return # jumping into a low ledge (<= MANTLE_MAX): pull up onto it (_mantle_tick)
	if not P.fly and w.cols.ledge_blocked(pos.x, pos.z, pos.y): # terrace face: slide along it
		if not w.cols.ledge_blocked(pos.x, P.pos.z, pos.y):
			pos.z = P.pos.z
		elif not w.cols.ledge_blocked(P.pos.x, pos.z, pos.y):
			pos.x = P.pos.x
		else:
			pos.x = P.pos.x
			pos.z = P.pos.z
	var g: float = w.ground_at(pos.x, pos.z, pos.y)
	if P.fly:
		if pos.y <= g:
			pos.y = g
			if not up and vel.y <= 0.5:
				P.fly = false
				P.on_ground = true
				vel.y = 0
				P.jumps = 0
	else:
		var was: bool = P.on_ground
		if pos.y <= g + 0.02 or (P.on_ground and pos.y - g < 0.35 and vel.y <= 0):
			pos.y = g
			if not was and not P.swim and vel.y < -LAND_VY: # landing: body dip (visual), harder falls dip more
				P.land_k = clampf((-vel.y - LAND_VY) / 14.0 + 0.25, 0.25, 1.0)
				P.land_t = LAND_T * (0.7 + 0.6 * P.land_k)
			vel.y = 0
			P.on_ground = true
			P.jumps = 0
		else:
			P.on_ground = false
			if was and vel.y <= 0:
				P.coyote = 0.12
	P.pos = pos
	P.vel = vel
	P.coyote = maxf(0, P.coyote - dt)
	if P.swim:
		P.on_ground = false
	# supervivencia
	var exert := (1.5 if P.fly else 1.0) * (1.5 if want_run else 1.0)
	P.food = maxf(0, P.food - dt * 100.0 / 720.0 * exert)
	P.water = maxf(0, P.water - dt * 100.0 / 540.0 * exert)
	var warm := false
	for f in w.fires:
		if JS.hypot(f.x - P.pos.x, f.z - P.pos.z) < 4.5:
			warm = true
	if P.food <= 0 or P.water <= 0:
		P.hp -= 1.5 * dt
	elif P.food > 25 and P.water > 25:
		P.hp = minf(P.mhp(), P.hp + ((4.0 if warm else 1.5) + P.skv("reg") * 0.6) * dt) # Regeneración
	if not P.fly:
		P.mp = minf(P.mmp(), P.mp + 11 * dt * (2.0 if P.elix_t > 0 else 1.0) * (1.0 + P.skv("flu") * 0.12)) # Flujo
	if P.hp <= 0:
		die(w)
	var hs := JS.hypot(P.vel.x, P.vel.z)
	P.hs = hs
	# facing (mundo.html 1990): if(P.cam==='1p'||P.faceT>0){if(P.faceT<=0)P.face=P.yaw}else if(hs>.5)...
	# Parity fix: the first-person branch (face = yaw) was missing; 1p used the 3p velocity facing.
	if P.cam == "1p" or P.face_t > 0:
		if P.face_t <= 0:
			P.face = P.yaw
	elif hs > 0.5:
		P.face = atan2(P.vel.x, P.vel.z)
	elif P.fly:
		P.face = P.yaw
	P.vis_rot += JS.wrap_a(P.face - P.vis_rot) * minf(1, dt * (7.0 if P.mount != null else 12.0))
	Duel.tick_player(w, dt)
	Combat.update_atk(w, dt)


static func jump_press(w, now_ms: float = -1.0) -> void:
	var P = w.P
	if not w.playing or P.dead > 0:
		return
	var now: float = now_ms if now_ms >= 0 else w.T * 1000.0
	if P.fly:
		if now - _last_space < 320:
			set_fly(w, false)
			_last_space = -1e9
		else:
			_last_space = now
		return
	_last_space = now
	if P.swim:
		return
	if P.mount != null:
		if P.on_ground or P.coyote > 0:
			P.vel.y = float(Ref.mount(P.mount.kind).jump)
			P.on_ground = false
			P.coyote = 0
		return
	if P.on_ground or P.coyote > 0:
		P.vel.y = 7.8
		P.on_ground = false
		P.coyote = 0
		P.jumps = 0
		return
	if P.jumps == 0 and P.st >= 10:
		P.vel.y = 7.4
		P.jumps = 1
		P.st -= 10
		w.fx({"k": "doublejump", "p": P.pos})
		return
	set_fly(w, true)


static func set_fly(w, on: bool) -> void:
	var P = w.P
	if P.dead > 0:
		return
	if on:
		if P.fly or P.swim:
			return
		if P.mp < 8:
			w.msg("Necesitas maná para volar")
			return
		if P.mount != null:
			Pets.dismount(w)
		P.fly = true
		P.jumps = 2
		P.on_ground = false
		P.vel.y = maxf(P.vel.y, 5)
		if not P.fly_tip:
			P.fly_tip = true
			w.msg("¡Vuelas! Espacio sube · Z baja · Mayús turbo")
	else:
		P.fly = false


static func dash(w) -> void:
	var P = w.P
	if not w.playing or w.ui_open or P.dead > 0 or P.dash_cd > 0 or P.st < 18 or P.swim:
		return
	var wd := wish_dir(w)
	var fw: float = wd[0]
	var st: float = wd[1]
	var a: float = P.yaw
	var dx := sin(a) * fw - cos(a) * st
	var dz := cos(a) * fw + sin(a) * st
	var l := JS.hypot(dx, dz)
	if l < 0.1:
		dx = sin(P.face)
		dz = cos(P.face)
		l = 1
	dx /= l
	dz /= l
	var sp := 30.0 if P.fly else 22.0
	P.vel.x = dx * sp
	P.vel.z = dz * sp
	if not P.on_ground and not P.fly:
		P.vel.y = maxf(P.vel.y, 1.5)
	P.dash_t = 0.2
	P.dash_cd = 0.7
	P.st -= 18
	P.face = atan2(dx, dz)
	P.roll_t = ROLL_T if (P.on_ground or P.coyote > 0) and not P.fly and P.mount == null else 0.0 # C: dodge roll
	P.sneak = false
	w.fx({"k": "dash", "p": P.pos})


## function damagePlayer(d,kx=0,kz=0)
## Returns the guard outcome (duel.gd): "" (ignored), "hit", "parry", "perfect", "block" or "break".
## Runs on co-op clients too (coop.gd "dmg"), so a client's own guard works there.
static func damage_player(w, d: float, kx: float = 0, kz: float = 0, e: String = "") -> String:
	var P = w.P
	if P.dead > 0 or P.dash_t > 0 or P.roll_t > ROLL_T - ROLL_IFRAME or P.adm.god or load("res://scripts/sim/civs.gd").in_safe(w, P.pos.x, P.pos.z): # mercado: zona neutral
		return ""
	var Sp = load("res://scripts/sim/spells.gd") # escudo elemental: absorbe antes que nada
	if P.shield != null:
		if P.shield.e == "tierra": # muro de piedra: no te empujan
			kx = 0
			kz = 0
		d = Sp.absorb(w, d)
		if d <= 0:
			return ""
	if e != "": # golpe elemental: resistencia de la armadura (elf_gear.gd, EQUIP.res)
		d *= 1.0 - load("res://scripts/sim/elf_gear.gd").resist(P, e)
	var g: Dictionary = Duel.guard_hit(w, d, kx, kz)
	var res: String = g.res
	if res == "parry" or res == "perfect":
		P.vel.x += kx * float(g.k)
		P.vel.z += kz * float(g.k)
		return res
	if res == "block":
		P.hp = maxf(0, P.hp - d * float(g.d) * (1 - P.armor_k()))
		P.vel.x += kx * float(g.k)
		P.vel.z += kz * float(g.k)
		P.hurt_t = 0.2
		w.fx({"k": "shake", "a": 0.2})
		Sp.interrupt(w) # un golpe corta la carga del hechizo
		if P.hp <= 0:
			die(w)
		return res
	P.hp = maxf(0, P.hp - d * (1 - P.armor_k()))
	P.vel.x += kx
	P.vel.z += kz
	if not P.fly:
		P.vel.y = maxf(P.vel.y, 2.5)
		P.on_ground = false
	P.hurt_t = 0.6
	w.fx({"k": "shake", "a": 0.4})
	Sp.interrupt(w)
	if P.hp <= 0:
		die(w)
	return res


static func die(w) -> void:
	var P = w.P
	if P.dead > 0:
		return
	if P.mount != null:
		Pets.dismount(w)
	P.dead = 4
	P.hp = 0
	P.fly = false
	w.msg("Has caído…")


static func respawn(w) -> void:
	var P = w.P
	var f = null
	if P.spawn != null:
		for ff in w.fires:
			if JS.hypot(ff.x - P.spawn[0], ff.z - P.spawn[2]) < 0.6:
				f = ff
				break
	var x: float = f.x + 1.6 if f else 0.0
	var z: float = f.z + 1.2 if f else 8.0
	P.pos = Vector3(x, w.ground_at(x, z, (f.y if f else Terrain.PLAZA_Y) + 1), z)
	P.vel = Vector3.ZERO
	P.hp = JS.js_round(P.mhp() * 0.7)
	P.mp = P.mmp()
	P.food = maxf(P.food, 40)
	P.water = maxf(P.water, 40)
	P.dead = 0
	w.msg("Despiertas junto a tu hoguera" if f else "Despiertas en el santuario")



## Downhill direction (unit, xz) when the ground under the player is steeper than SLIDE_SLOPE and the
## player is not pushing up it; Vector2.ZERO otherwise. Only on bare terrain (not on built / landmark floors).
static func _slide_dir(w, P, dx: float, dz: float) -> Vector2:
	var sl := Terrain.slope_at(P.pos.x, P.pos.z)
	if sl <= SLIDE_SLOPE:
		return Vector2.ZERO
	var tg := Terrain.ground(P.pos.x, P.pos.z)
	if w.ground_at(P.pos.x, P.pos.z, P.pos.y) > tg + 0.05 or P.pos.y > tg + 0.4:
		return Vector2.ZERO
	var e := 0.5
	var gx := Terrain.ground(P.pos.x + e, P.pos.z) - Terrain.ground(P.pos.x - e, P.pos.z)
	var gz := Terrain.ground(P.pos.x, P.pos.z + e) - Terrain.ground(P.pos.x, P.pos.z - e)
	var d := Vector2(-gx, -gz)
	if d.length() < 1e-4:
		return Vector2.ZERO
	d = d.normalized()
	if Vector2(dx, dz).dot(-d) > 0.3: # pushing uphill: the climb rule (or the wall) applies instead
		return Vector2.ZERO
	return d


## Starts a mantle when an airborne player runs into a landmark ledge (Collision.ledge_blocked) no higher
## than MANTLE_MAX above the ground they left, facing it (wish direction). Costs MANTLE_ST stamina.
static func _try_mantle(w, dx: float, dz: float, pos: Vector3) -> bool:
	var P = w.P
	if P.on_ground or P.fly or P.swim or P.mount != null or P.dead > 0 or P.vel.y < -7.0 or P.st < MANTLE_ST:
		return false
	var l := JS.hypot(dx, dz)
	if l < 0.1:
		return false
	dx /= l
	dz /= l
	var top: float = w.cols.ledge_top(pos.x, pos.z)
	if top < -1e8:
		return false
	var base: float = w.ground_at(P.pos.x, P.pos.z, P.pos.y)
	if top - base > MANTLE_MAX + 0.04 or top - P.pos.y > MANTLE_MAX + 0.04: # a few cm of slack for uneven ground
		return false
	# the edge must be ahead of the player (facing it), not beside
	var ahead: float = w.cols.ledge_top(P.pos.x + dx * 0.7, P.pos.z + dz * 0.7)
	if absf(ahead - top) > 0.35:
		return false
	var b := Vector3(P.pos.x + dx * 0.75, top, P.pos.z + dz * 0.75)
	if absf(float(w.cols.ledge_top(b.x, b.z)) - top) > 0.35 or w.cols.blocked(b.x, b.z, 0.3):
		return false
	P.mantle = {"t": 0.0, "dur": MANTLE_T, "a": P.pos, "b": b}
	P.vel = Vector3.ZERO
	P.st -= MANTLE_ST
	P.face = atan2(dx, dz)
	P.roll_t = 0
	P.slide = false
	w.fx({"k": "mantle", "p": b})
	return true


## Mantle in progress: hands on the edge, body rises first, then the legs swing over onto the ledge.
static func _mantle_tick(w, dt: float) -> void:
	var P = w.P
	var M: Dictionary = P.mantle
	M.t = float(M.t) + dt
	var k := clampf(float(M.t) / float(M.dur), 0.0, 1.0)
	var a: Vector3 = M.a
	var b: Vector3 = M.b
	var ky := JS.smooth(0.0, 0.65, k)
	var kx := JS.smooth(0.3, 1.0, k)
	P.pos = Vector3(lerpf(a.x, b.x, kx), lerpf(a.y, b.y, ky), lerpf(a.z, b.z, kx))
	P.vel = Vector3.ZERO
	P.hs = 0.0
	P.on_ground = false
	P.vis_rot += JS.wrap_a(P.face - P.vis_rot) * minf(1, dt * 12.0)
	if k >= 1.0:
		P.pos = b
		P.on_ground = true
		P.jumps = 0
		P.coyote = 0
		P.mantle = null
