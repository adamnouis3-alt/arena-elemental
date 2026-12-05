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
	if P.dead > 0:
		P.atk = null
		Duel.reset_player(P)
		P.dead -= dt
		P.hs = 0
		if P.dead <= 0:
			respawn(w)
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
			speed = (10.0 if want_run else 5.4) * P.spd_mul() * atk_mul * Duel.move_mul(P)
			if P.chan != null: # cargando un hechizo (spells.gd): media velocidad
				speed *= 0.5
		P.climb = false
		if wl > 0.1 and P.on_ground and not P.swim:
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
		if P.dash_t <= 0:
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
	var p2: Vector2 = w.cols.push_out_xz(pos.x, pos.z, 0.38)
	p2 = w.cols.push_boxes_xz(p2.x, p2.y, 0.38, pos.y, 1.8)
	pos.x = JS.clampf_js(p2.x, -Terrain.HALF + 10, Terrain.HALF - 10)
	pos.z = JS.clampf_js(p2.y, -Terrain.HALF + 10, Terrain.HALF - 10)
	pos.y = minf(pos.y, 190)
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
	w.fx({"k": "dash", "p": P.pos})


## function damagePlayer(d,kx=0,kz=0)
## Returns the guard outcome (duel.gd): "" (ignored), "hit", "parry", "perfect", "block" or "break".
## Runs on co-op clients too (coop.gd "dmg"), so a client's own guard works there.
static func damage_player(w, d: float, kx: float = 0, kz: float = 0) -> String:
	var P = w.P
	if P.dead > 0 or P.dash_t > 0 or P.adm.god or load("res://scripts/sim/civs.gd").in_safe(w, P.pos.x, P.pos.z): # mercado: zona neutral
		return ""
	var Sp = load("res://scripts/sim/spells.gd") # escudo elemental: absorbe antes que nada
	if P.shield != null:
		if P.shield.e == "tierra": # muro de piedra: no te empujan
			kx = 0
			kz = 0
		d = Sp.absorb(w, d)
		if d <= 0:
			return ""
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
