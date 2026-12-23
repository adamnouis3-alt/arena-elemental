## Player movement/survival: port of updatePlayer, jumpPress, setFly, dash, die, respawn
## (mundo.html ~1793-1814 and ~1939-1996). Animation/visual parts are left to the scene layer.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const WaterMotion := preload("res://landscape/water_motion.gd")
const Pets := preload("res://scripts/sim/pets.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Duel := preload("res://scripts/sim/duel.gd")
const Freerun := preload("res://scripts/sim/freerun.gd") # Espacio esprint / carrera libre, Mayús agacharse

static var _last_space := -1e9
const SNEAK_SPD := 0.65 # sneaking (P.sneak, Z held / N toggles: freerun.gd): share of the walking speed
## Mobility (not in the reference; the reference speeds, jump, dash and stamina costs are unchanged):
## Turning: the heading swings toward the input (wider arcs the faster you go), you slow down into a sharp turn,
## and the body turns after it easing in and out (never a snap).
const TURN_RATE := 3.2 # rad/s of heading when walking: slow enough to step round (90° in half a second)
const TURN_RATE_RUN := 3.0 # rad/s at full sprint: an arc, not a pivot
const TURN_RATE_MOUNT := Vector2(8.0, 5.5) # mounted: walking and sprinting, as before
const TURN_MIN_HS := 0.35 # below this speed the reference's direct lerp applies
const ELFA_TURN := 1.8 # la elfa del vestido gira 1,8× más deprisa y se frena menos al girar
const TURN_SLOW := 0.4 # share of the speed lost turning right around
const BRAKE_RUN := 5.0 # 1/s: slowing from a sprint (10, the reference, otherwise)
const BODY_SPRING := 16.0 # 1/s: how fast the body catches up with the heading
const BODY_SPRING_MOUNT := 8.0
const BODY_RATE := 10.0 # rad/s at most
const ROLL_T := 0.5 # dodge roll after a ground dash (C): visual roll + momentum
const ROLL_IFRAME := 0.3 # i-frames from the start of a ground roll (the dash's .2 s, a bit longer)
const SLIDE_SLOPE := 1.0 # terrain steeper than this (rise/run ≈ 45°) slides you down unless you climb
const SLIDE_ACC := 14.0
const SLIDE_MAX := 12.0
const GLIDE_PRESS := 1.8 # m/s kept into a face you are pushing on (below TURN_MIN_HS); a jump can still mantle
const LAND_VY := 5.0 # landing faster than this (m/s down) dips the body (land_t / land_k)
const LAND_T := 0.3
const MANTLE_MAX := 1.6 # ledge height (above the ground you jumped from) you can pull yourself onto
const MANTLE_T := 0.45
const MANTLE_ST := 6.0
## Física (física de todo, no está en la referencia):
const STEP := 0.35 # escalón que se sube andando (rocas bajas, bordes de postes): collision.gd stand_at
const FALL_SAFE := 15.0 # m/s de caída sin daño (≈ 5 m); más rápido duele (también al acabarse el maná volando)
const FALL_K := 4.0 # daño por cada m/s por encima de FALL_SAFE (rodar al caer esprintando lo reduce a la mitad)
const WADE_DEPTH := 0.9 # agua por la que se camina (y < 0): frena hasta WADE_MUL a esa profundidad
const WADE_MUL := 0.55
const Flight := preload("res://scripts/sim/flight.gd") # volar solo con Botas de levitación o el Hechizo de vuelo
const JUMP_BUF := 0.15 # Espacio pulsado justo antes de aterrizar: salta al tocar el suelo (s)
## Anime Dash (C): impulso corto y muy rápido con el cuerpo lanzado hacia delante; sustituye a la voltereta.
## Invulnerable mientras dura (dash_t), choca con paredes y criaturas y vuelve a la carrera sin frenazo.
const DASH_T := 0.2 # duración y velocidades de la referencia (tests/test_movement.gd): 4,4 m en el suelo
const DASH_SPD := 22.0
const DASH_AIR_SPD := 22.0
const DASH_FLY_SPD := 30.0
const DASH_EXIT := 0.35 # último tramo del dash (fracción) en que la velocidad baja a la de movimiento
const SUBSTEP := 0.3 # m: a más velocidad el movimiento se divide en pasos así de cortos (no atraviesa paredes finas)
const BODY_R := 0.38
## Acrobacias aéreas: probabilidad al saltar corriendo, en el doble salto y extra al encadenar (tras un dash o
## un aterrizaje). Usan su propio generador, nunca el del mundo (el cooperativo genera el mismo mundo con él).
## Acrobacias de salto: solo en el doble salto (las más vistosas son del vuelo, FTRICKS).
const TRICK_DBL_P := 0.4
const TRICK_CHAIN_P := 0.25
const TRICKS := ["giro_lateral", "voltereta", "estela"]
## Acrobacias de vuelo (clips ft_* de tools/blender/hero_moves.py) y su duración en s. Solo giran el modelo: la
## posición, la cámara y las colisiones siguen igual. Salen al dar turbo, al cambiar mucho de rumbo y de vez en
## cuando al volar rápido, nunca dos iguales seguidas y con una pausa entre ellas.
const FTRICKS := {"barrel": 1.0, "drill": 1.1, "flip": 0.9, "turn": 0.9, "impulse": 0.8}
const FTRICK_CD := 3.5 # s mínimos entre dos acrobacias de vuelo
const FTRICK_EVERY := [7.0, 13.0] # s volando rápido hasta la siguiente acrobacia espontánea
const FTURN_ANG := 1.9 # rad de cambio de rumbo (en ~0,3 s) que dispara el giro acrobático
const FLY_TAKEOFF := 0.6 # s del despegue (fly_takeoff)
static var _last_ftrick := ""
static var _trng := RandomNumberGenerator.new()
static var _last_trick := ""


## Toggles sneaking (npc_ai.gd: much harder to see and hear). Key N; Shift holds it (freerun.gd).
static func toggle_sneak(w) -> void:
	Freerun.toggle_crouch(w)


## wishDir(): [forward, strafe] from input
static func wish_dir(w) -> Array:
	if not w.playing or w.ui_open or w.P.stun > 0: # stun: guard broken (duel.gd)
		return [0.0, 0.0]
	return [float(w.input.fw), float(w.input.st)]


## Moderate inclines only: bias speed by the grade along the actual travel
## direction, not max slope (which penalizes moving across a hillside).
static func elfa_incline_multiplier(rise: float, run: float) -> float:
	if run<=0.001: return 1.0
	return 1.0 - .20 * smoothstep(.16,.78,rise/run)


## Ground-only velocity for the dressed elf. Native cruise speeds are passed
## in as targets; this just shapes the first/last part of a step and cornering.
static func elfa_ground_velocity(previous: Vector2, requested: Vector2, dt: float) -> Vector2:
	var speed := previous.length()
	var target := requested.length()
	if target < .025:
		return previous.move_toward(Vector2.ZERO, (10.4 + minf(speed, 4.0)*2.65)*dt)
	var axis := requested / target
	var along := previous.dot(axis)
	var side := previous - axis*along
	var ahead := along
	# Brake along the old heading before a reversal; don't rotate existing
	# momentum around the avatar as though the feet were on ice.
	if along < -.03:
		var brake := 16.8 + minf(speed, 4.0)*1.95
		ahead = move_toward(along, 0., brake*dt)
		if ahead == 0.0:
			var rem := maxf(dt-absf(along)/brake,0.0)
			ahead = minf(target, (8.4+3.1*target)*rem)
	else:
		var acc := (8.4 + 3.1*target) if target > along else (12.7 + minf(speed, 4.0)*2.45)
		ahead = move_toward(along, target, dt*acc)
	side = side.move_toward(Vector2.ZERO, (15.8 + minf(speed, 4.0)*2.05)*dt)
	var result := axis*ahead + side
	var cap := maxf(target, speed)
	if result.length() > cap:
		result = result.normalized()*cap
	return result


static func aurora_ground_velocity(previous: Vector2, requested: Vector2, yaw: float, dt: float) -> Vector2:
	var speed := previous.length()
	var target := requested.length()
	if target < .025:
		return previous.move_toward(Vector2.ZERO, (12.0 + 2.8 * speed) * dt)
	var wanted := atan2(requested.x, requested.y)
	var heading := atan2(previous.x, previous.y) if speed > .08 else yaw
	var error := angle_difference(heading, wanted)
	# Carry speed through gentle curves and shorten the step on tight corners.
	# Starting in a new direction gives immediate input at a pivoting pace.
	var turn_rate := lerpf(12.0, 7.5, smoothstep(1.0, 4.35, speed))
	var turn := clampf(error, -turn_rate * dt, turn_rate * dt)
	var tight := smoothstep(.40, 2.10, absf(error))
	var pace := lerpf(target, minf(target, .30), tight)
	var rate := (11.0 + 2.6 * target) if pace >= speed else (13.0 + 3.2 * speed)
	var next_speed := move_toward(speed, pace, rate * dt)
	return Vector2(sin(heading + turn), cos(heading + turn)) * next_speed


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
	P.adash_t = maxf(0, P.adash_t - dt)
	P.chain_t = maxf(0, P.chain_t - dt)
	if P.trick != "":
		P.trick_t += dt
		if P.trick_t >= P.trick_dur:
			P.trick = ""
	Freerun.timers(P, dt)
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
	Flight.tick(w, dt) # hechizo de vuelo, botas quitadas en el aire: caída lenta
	P.set_meta("jbuf", maxf(0.0, float(P.get_meta("jbuf", 0.0)) - dt))
	if load("res://scripts/sim/capture.gd").player_tick(w, dt): # knocked out / dragged: no action
		P.mantle = null
		return
	if load("res://scripts/sim/afflictions.gd").player_tick(w, dt): # pinned / knocked down / grabbed by a creature
		return
	if P.mantle != null:
		if P.mantle.has("pts"): # free-run vault / mantle / climb (freerun.gd)
			Freerun.move_tick(w, dt)
		else:
			_mantle_tick(w, dt)
		Duel.tick_player(w, dt)
		Combat.update_atk(w, dt)
		return
	var loma = w.get_meta("loma_nav") if w.has_meta("loma_nav") else null
	if is_instance_valid(loma) and (loma.rest_tick() or loma.ladder_tick(dt)): return
	var wd := wish_dir(w)
	var fw: float = wd[0]
	var st: float = wd[1]
	var a: float = P.yaw
	var wx := sin(a) * fw - cos(a) * st
	var wz := cos(a) * fw + sin(a) * st
	var wl := JS.hypot(wx, wz)
	var dx := wx / wl if wl > 1 else wx
	var dz := wz / wl if wl > 1 else wz
	P.want_yaw = atan2(dx, dz) if wl > 0.1 else P.face # where the player asks to go: head and shoulders lead
	var dx_in := dx # stick, before the momentum turn bends it (wall glide must follow the stick)
	var dz_in := dz
	var hv := Vector2(P.vel.x, P.vel.z)
	# Horse4 steers its heading and its travel together. The old second
	# body spring could leave the horse facing sideways through the arc.
	var horse4_mounted: bool = P.mount != null and P.mount.id == "horse4_aurora_playtest"
	var horse_steering: bool = horse4_mounted and not OS.get_cmdline_user_args().has("--caballo-giro-base")
	var horse_turn_error := 0.0
	if horse_steering:
		if wl > .1 and P.on_ground and not P.fly and not P.swim:
			horse_turn_error = wrapf(P.want_yaw - P.vis_rot, -PI, PI)
			var rate_limit := minf(1.95, 10.5 / maxf(hv.length(), .1))
			var target_rate := clampf(horse_turn_error * 5.0, -rate_limit, rate_limit)
			P.turn_v = clampf(move_toward(float(P.turn_v), target_rate, 8.5 * dt), -rate_limit, rate_limit)
			P.vis_rot = wrapf(P.vis_rot + P.turn_v * dt, -PI, PI)
		else:
			P.turn_v = 0.0
		dx = sin(P.vis_rot) * minf(wl, 1.)
		dz = cos(P.vis_rot) * minf(wl, 1.)
	var controllable_elf: bool = float(w.input.get("elf_stride",0.0)) > 0.0 and w.playing and not w.ui_open and P.on_ground and not P.slide and not P.fly and not P.swim and P.mount == null and P.cam != "1p" and P.atk == null and P.chan == null and not P.grd and P.face_t <= 0.0 and P.roll_t <= 0.0 and not P.climb
	var aurora_ground: bool = controllable_elf and bool(w.input.get("aurora_ground", false)) and P.dash_t <= 0.0
	var aurora_steered := false
	if not horse_steering and not controllable_elf and wl > 0.1 and P.on_ground and not P.slide and not P.fly and not P.swim and P.dash_t <= 0 and hv.length() > TURN_MIN_HS:
		# swing the heading toward the input at TURN_RATE, including a full reversal: skidding through 0
		# there made a 180° turn feel like the character had stopped and stopped answering
		var cur := hv.angle()
		var want := Vector2(dx, dz).angle()
		var da := wrapf(want - cur, -PI, PI)
		var rates := Vector2(TURN_RATE, TURN_RATE_RUN) if P.mount == null else TURN_RATE_MOUNT
		var base := lerpf(rates.x, rates.y, smoothstep(WALK_SPD, RUN_SPD, hv.length()))
		var elfa_k := 1.0 if float(w.input.get("elf_stride", 0.0)) <= 0.0 else ELFA_TURN # la elfa gira más ágil
		var mx := Freerun.turn_rate(P, base * elfa_k) * dt * (1.0 if P.mount == null else 0.7)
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
	Freerun.crouch_tick(w, ctl) # Z held: crouch (freerun.gd)
	if ctl and shift and wl > 0.1 and P.st > 2 and Freerun.try_move(w, dx, dz): # sprinting into an obstacle: vault / climb
		Duel.tick_player(w, dt)
		Combat.update_atk(w, dt)
		return
	var g0: float = Terrain.ground(P.pos.x, P.pos.z)
	var water: WaterMotion = w.get_meta("valley_water") if Terrain.valley and w.has_meta("valley_water") else null
	var water_y := WaterMotion.NO_SURFACE
	if water != null and not P.fly:
		water_y = water.surface_at(Vector2(P.pos.x,P.pos.z),g0)
	if w.cols.ice_at(P.pos.x, P.pos.z, P.pos.y) != -INF: # hielo grueso: se anda por encima (weather.gd)
		water_y = WaterMotion.NO_SURFACE
	var in_water: bool = water_y != WaterMotion.NO_SURFACE and P.pos.y < water_y
	if water == null:
		in_water = g0 < -0.9 and P.pos.y < 0. and w.cols.ice_y == -INF
		P.swim = not P.fly and in_water and P.pos.y < -0.6
	else:
		P.swim = in_water and P.pos.y < water_y-.6
	if P.swim and P.mount != null:
		Pets.dismount(w)
		w.msg("Tu montura no nada")
	var want_run := false
	var vel: Vector3 = P.vel
	var move_spd := 0.0 # commanded horizontal speed this tick (0 while flying); wall glide uses it
	if P.fly:
		var pt: float = P.pitch - 0.18
		var cp := cos(pt)
		var spt := sin(pt)
		var boost: bool = shift and P.mp > 1 and wl > 0.1 # Mayús held while moving: turbo (Space rises)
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
		_fly_feel(w, P, dt, boost, Vector2(vel.x, vel.z))
		if not Flight.spell_on(P): # con el Hechizo de vuelo no se gasta maná
			P.mp -= (9.0 if boost else 4.0) * dt * (0.6 if P.bonus.fly else 1.0) * (1.0 - P.skv("ala") * 0.08) # Alas ligeras
		if P.mp <= 0 and not Flight.spell_on(P):
			P.mp = 0
			P.fly = false
			w.msg("Sin maná: dejas de volar")
		P.climb = false
	else:
		P.fly_t = 0.0
		P.fbrk = 0.0
		P.ftrick = ""
		# Horse4 has no separate endurance mechanic yet. Galloping must
		# not silently inherit Aurora's on-foot exhaustion state.
		want_run = shift and wl > 0.1 and not P.swim and not in_water and (horse4_mounted or P.st > 2.)
		if not horse4_mounted:
			want_run = Freerun.winded(P, want_run, shift and wl > 0.1)
		var speed: float
		if P.swim:
			speed = 3.4
		elif P.mount != null:
			var M: Dictionary = Ref.mount(P.mount.kind)
			speed = float(M.run) if want_run else float(M.spd)
			if horse_steering:
				# Ease down into tight corners/U-turns, keeping a walking
				# step underneath the turn instead of pivoting in idle.
				var tight := smoothstep(.16, 1.65, absf(horse_turn_error))
				speed = lerpf(speed, minf(speed, 1.85), tight)
		else:
			var atk_mul := 1.0
			if P.atk != null:
				atk_mul = 0.4 if (P.atk.w == "mandoble" or P.atk.w == "hacha") else 0.75
			if want_run or P.swim or P.fly or P.mount != null:
				Freerun.stand(P) # running / swimming / riding ends the sneak
			var fr_mul := Freerun.sprint_mul(P, dt, want_run) # a held sprint builds momentum (freerun.gd)
			speed = (RUN_SPD * fr_mul if want_run else (WALK_SPD * SNEAK_SPD if P.sneak else WALK_SPD)) * P.spd_mul() * atk_mul * Duel.move_mul(P)
			var elf_stride := float(w.input.get("elf_stride",0.0)) # la elfa del vestido (elf_preview/avatar.gd): su paso por animación
			if ctl and elf_stride > 0.0 and not P.fly and P.cam != "1p":
				speed = (0.81 if P.sneak else elf_stride) * P.spd_mul() * atk_mul * Duel.move_mul(P)
			if P.chan != null: # cargando un hechizo (spells.gd): media velocidad
				speed *= 0.5
		# turn first, then go: a body still facing elsewhere (sharp turn, setting off backwards) moves slower
		if not controllable_elf and wl > 0.1 and P.on_ground and P.mount == null and not P.swim and P.cam != "1p" and P.face_t <= 0:
			var off := absf(JS.wrap_a(atan2(dx_in, dz_in) - P.vis_rot))
			speed *= 1.0 - TURN_SLOW * (0.4 if float(w.input.get("elf_stride", 0.0)) > 0.0 else 1.0) * smoothstep(PI / 3.0, PI, off)
		if not P.swim and P.on_ground and P.pos.y < 0.0 and g0 < 0.0: # vadeando: el agua frena las piernas
			speed *= wade_mul(-P.pos.y)
		P.climb = false
		if wl > 0.1 and P.on_ground and not P.swim and w.cols.cave_at(P.pos.x, P.pos.z, P.pos.y) == null: # not in a dungeon (dungeons.gd)
			var nx: float = P.pos.x + dx * 0.6
			var nz: float = P.pos.z + dz * 0.6
			var g1 := Terrain.ground(nx, nz)
			var sl := Terrain.slope_at(nx, nz)
			if controllable_elf and not in_water and P.dash_t<=0.0 and absf(P.pos.y-g0)<.24:
				speed *= elfa_incline_multiplier(g1-g0, Vector2(dx,dz).length()*.6)
			if sl > 1.15 and g1 > g0 + 0.05 and g1 >= P.pos.y - 0.1:
				if P.st > 1 and P.mount == null and not P.fr_tired:
					P.climb = true
					speed = 2.6
					P.st -= 14 * dt
				else:
					speed = 0
					if P.mount == null:
						P.fr_tired = true # out of breath on the climb: rest to Freerun.FR_REST (no 0 / 2.6 stutter)
		move_spd = speed
		P.slide = false
		if want_run and not P.climb and Freerun.try_leap(w, dx, dz): # sprinting off an edge over a gap: leap
			vel = P.vel
		var sdn := Vector2.ZERO
		if P.on_ground and not P.climb and not P.swim and P.mount == null and P.dash_t <= 0:
			sdn = _slide_dir(w, P, dx, dz)
			P.slide = sdn != Vector2.ZERO
		if P.slide:
			# sliding down a steep slope: gravity along the fall line, little control, no stamina regen trick
			var sl0 := Terrain.slope_at(P.pos.x, P.pos.z)
			var acc := SLIDE_ACC * minf(1.0, 0.35 + (sl0 - SLIDE_SLOPE))
			# the stick steers toward 0.6 of the move speed (it used to accumulate every frame, so walking across a
			# steep patch shot you sideways at SLIDE_MAX) and gravity pulls down the fall line (terminal acc / 1.5)
			var ks := minf(1, dt * 1.5)
			vel.x = JS.lerp_js(vel.x, dx * speed * 0.6, ks) + sdn.x * acc * dt
			vel.z = JS.lerp_js(vel.z, dz * speed * 0.6, ks) + sdn.y * acc * dt
			var hl := JS.hypot(vel.x, vel.z)
			if hl > SLIDE_MAX:
				vel.x *= SLIDE_MAX / hl
				vel.z *= SLIDE_MAX / hl
		elif P.dash_t <= 0:
			var grip := 10.0
			if Vector2(vel.x, vel.z).length() > maxf(speed, WALK_SPD) + 1.0:
				grip = BRAKE_RUN # coming off a sprint the stride runs out instead of stopping dead
			var k2 := minf(1, dt * (grip if (P.on_ground or P.swim) else 2.5))
			var current := Vector2.ZERO
			if water != null and in_water:
				if P.swim: current = water.current(Vector2(P.pos.x,P.pos.z),water_y,water_y-g0)
				# El agarre en el agua sube con la profundidad sumergida.
				k2 = 1.-exp(-dt*lerpf(4.,7.,smoothstep(0.,1.3,water_y-P.pos.y)))
			if horse_steering and not P.swim and not in_water:
				if P.on_ground:
					var was_speed := Vector2(vel.x, vel.z).length()
					var goal := speed * minf(wl, 1.) if wl > .1 else 0.
					var rate := (9.0 if wl > .1 else 12.0) if goal < was_speed else 8.0
					var pace := move_toward(was_speed, goal, rate * dt)
					vel.x = sin(P.vis_rot) * pace
					vel.z = cos(P.vis_rot) * pace
			elif controllable_elf and not in_water and not P.climb and not P.swim:
				var previous := Vector2(vel.x, vel.z)
				var requested := Vector2(dx_in, dz_in) * speed
				var next_vel := aurora_ground_velocity(previous, requested, P.vis_rot, dt) if aurora_ground else elfa_ground_velocity(previous, requested, dt)
				aurora_steered = aurora_ground
				vel.x = next_vel.x
				vel.z = next_vel.y
			else:
				vel.x = JS.lerp_js(vel.x, dx * speed + current.x, k2)
				vel.z = JS.lerp_js(vel.z, dz * speed + current.y, k2)
		elif P.adash_t > 0:
			vel = _dash_vel(P, vel, speed if wl > 0.1 else 0.0)
		if P.swim and water != null:
			var float_y := water_y-(.65 if up else .76)
			var rise := clampf((float_y-P.pos.y)*3.,-2.,3.)
			vel.y = lerpf(vel.y,rise,1.-exp(-dt*5.))
		elif P.swim:
			# Space held rises to the surface and stays there
			vel.y = JS.lerp_js(vel.y, 3.0 if up and P.pos.y < -0.7 else (-0.75 - P.pos.y) * 3, minf(1, dt * 4))
		else:
			vel.y -= (8.0 if P.dash_t > 0 else 22.0) * dt
			vel.y = Flight.feather(P, vel.y) # caída lenta al perder el vuelo en el aire
		if P.climb:
			vel.y = maxf(vel.y, 0)
	if want_run and not P.climb and not horse4_mounted:
		P.st = maxf(0, P.st - (6.0 if P.mount != null else 16.0) * dt)
	elif not P.climb and P.dash_t <= 0 and not P.grd: # no regen behind a raised guard (duel.gd)
		P.st = minf(P.mst(), P.st + (22.0 if P.on_ground else 10.0) * dt * (1.0 + P.skv("agu") * 0.15)) # Aguante
	var pos: Vector3 = P.pos + vel * dt
	var want_xz := Vector2(pos.x, pos.z)
	var hstep := Vector2(vel.x, vel.z).length() * dt
	if hstep > SUBSTEP: # rápido (dash, caída lateral, montura): colisión en pasos cortos
		pos = _sweep(w, P, vel * dt, ceili(hstep / SUBSTEP))
	var hit = _dash_hit(w, P, pos) if P.adash_t > 0 else null
	if hit != null:
		pos = hit
		vel.x *= 0.15
		vel.z *= 0.15
	# pos.y: dungeon walls underground (dungeons.gd) and collider heights (collision.gd: flying over a camp or
	# the hill town is free; the body is taller on a mount)
	# en el suelo, los círculos que no pasan de STEP por encima de los pies se suben andando (stand_at abajo)
	var stp := STEP if P.on_ground and not P.fly else 0.0
	var p2: Vector2 = w.cols.push_out_xz(pos.x, pos.z, 0.38, pos.y + stp, (1.8 if P.mount == null else 2.6) - stp)
	p2 = _push_boxes_swept(w, Vector2(P.pos.x, P.pos.z), p2, pos.y)
	pos.x = JS.clampf_js(p2.x, -Terrain.half_x() + 10, Terrain.half_x() - 10)
	pos.z = JS.clampf_js(p2.y, -Terrain.half_z() + 10, Terrain.half_z() - 10)
	pos.y = minf(pos.y, 190)
	if not P.fly and w.cols.ledge_blocked(pos.x, pos.z, pos.y) and _try_mantle(w, dx, dz, pos):
		return # jumping into a low ledge (<= MANTLE_MAX): pull up onto it (_mantle_tick)
	if not P.fly and w.cols.ledge_blocked(pos.x, pos.z, pos.y): # terrace face: slide along it, up to the lip
		var yb := pos.y
		var x_free: bool = not w.cols.ledge_blocked(pos.x, P.pos.z, yb)
		var z_free: bool = not w.cols.ledge_blocked(P.pos.x, pos.z, yb)
		if x_free:
			pos.z = _free_coord(w, pos.x, P.pos.z, pos.z, yb, true)
		elif z_free:
			pos.x = _free_coord(w, pos.z, P.pos.x, pos.x, yb, false)
		else:
			# corner: both axes enter the face. Stop at the lip, not a full step short
			# (a short step would never reach it, and the jump mantle would miss).
			var lip := _free_step(w, P.pos, pos)
			pos.x = lip.x
			pos.z = lip.y
	# a rock, post or terrace face used to keep the full into-wall velocity: the body ran in place, and a
	# graze crawled. Drop the into-wall part; an angled push flows along the surface at the run speed.
	if not P.fly and not P.swim and not P.slide and P.dash_t <= 0:
		vel = _glide(vel, want_xz, Vector2(pos.x, pos.z), dx if horse_steering else dx_in, dz if horse_steering else dz_in, move_spd)
		if horse_steering and P.on_ground:
			var nose := Vector2(sin(P.vis_rot), cos(P.vis_rot))
			var onward := maxf(0., Vector2(vel.x, vel.z).dot(nose))
			vel.x = nose.x * onward
			vel.z = nose.y * onward
	if is_instance_valid(loma) and not P.fly and P.mount==null:
		var ceiling:float=loma.ceiling_y(P.pos,pos,1.8)
		if ceiling<INF:
			pos.y=minf(pos.y,ceiling)
			vel.y=minf(vel.y,0.)
	var g: float = w.cols.stand_at(pos.x, pos.z, pos.y) if w.cols.has_method("stand_at") else w.ground_at(pos.x, pos.z, pos.y) # cimas de rocas y postes
	if water != null and not P.fly:
		vel = water.contact(w,P.pos,pos,vel,g,water_y,P.swim)
	if P.fly:
		P.fly_h = pos.y - g
		if pos.y <= g:
			pos.y = g
			if not up and vel.y <= 0.5:
				P.fly = false
				P.on_ground = true
				vel.y = 0
				P.jumps = 0
	else:
		var was: bool = P.on_ground
		# La tolerancia de aterrizaje no debe anular los primeros milímetros de flotación.
		var rising_in_water: bool = P.swim and vel.y > 0.0 and pos.y >= g
		if (pos.y <= g + 0.02 and not rising_in_water) or (P.on_ground and pos.y - g < 0.35 and vel.y <= 0):
			pos.y = g
			var impact := -vel.y
			var rolled := false
			if not was and not P.swim and vel.y < -LAND_VY:
				rolled = Freerun.drop_roll(w, vel, shift) # sprinting: roll out
				if not rolled:
					# landing: body dip (visual), harder falls dip more
					P.land_k = clampf((-vel.y - LAND_VY) / 14.0 + 0.25, 0.25, 1.0)
					P.land_t = LAND_T * (0.7 + 0.6 * P.land_k)
					w.fx({"k": "land", "p": pos, "f": P.land_k})
			if not was and not P.swim and pos.y > -0.3 and not Flight.feathered(P): # caer al agua no duele
				fall_damage(w, impact, rolled)
			if not was:
				P.trick = "" # la acrobacia nunca sigue en el suelo
				P.chain_t = maxf(P.chain_t, 0.35) if P.air_t > 0.3 else P.chain_t
				P.air_t = 0.0
			P.leap_t = 0.0
			vel.y = 0
			P.on_ground = true
			P.jumps = 0
			if not was and float(P.get_meta("jbuf", 0.0)) > 0.0 and P.mount == null and not P.swim:
				# salto guardado: Espacio pulsado un instante antes de tocar el suelo
				P.set_meta("jbuf", 0.0)
				vel.y = 7.8
				P.on_ground = false
		else:
			P.on_ground = false
			P.air_t += dt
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
	if horse_steering:
		P.face = P.vis_rot
	elif aurora_steered:
		if hs > .08:
			var heading := atan2(P.vel.x, P.vel.z)
			P.vis_rot += clampf(angle_difference(P.vis_rot, heading), -12.0 * dt, 12.0 * dt)
		P.face = P.vis_rot
		P.turn_v = 0.0
	elif P.cam == "1p" or P.face_t > 0:
		if P.face_t <= 0:
			P.face = P.yaw
	elif hs > 0.5:
		P.face = atan2(P.vel.x, P.vel.z)
	elif P.fly:
		P.face = P.yaw
	if not horse_steering and not aurora_steered: _turn_body(P, dt)
	Duel.tick_player(w, dt)
	Combat.update_atk(w, dt)


## Vadeo: multiplicador de velocidad con el agua a `depth` m por encima de los pies (1 en seco, WADE_MUL hondo).
static func wade_mul(depth: float) -> float:
	return 1.0 - (1.0 - WADE_MUL) * clampf(depth / WADE_DEPTH, 0.0, 1.0)


## Daño por caída al aterrizar a `impact` m/s (hacia abajo). Devuelve el daño hecho (0 si no duele).
## Sin montura, sin modo dios; rodar al caer (Freerun.drop_roll) lo reduce a la mitad.
static func fall_damage(w, impact: float, rolled: bool = false) -> float:
	var P = w.P
	if impact <= FALL_SAFE or P.mount != null or P.adm.god or P.dead > 0:
		return 0.0
	if load("res://scripts/sim/civs.gd").in_safe(w, P.pos.x, P.pos.z): # mercado: zona neutral
		return 0.0
	# la armadura no amortigua el golpe contra el suelo; sin empuje ni bloqueo (no es un ataque)
	var d := (impact - FALL_SAFE) * FALL_K * (0.5 if rolled else 1.0)
	var hp0: float = P.hp
	P.hp = maxf(0, P.hp - d)
	P.hurt_t = 0.4
	w.fx({"k": "shake", "a": minf(0.8, 0.2 + d / 60.0)})
	load("res://scripts/sim/spells.gd").interrupt(w)
	if P.hp <= 0:
		die(w)
	elif impact > FALL_SAFE + 6:
		w.msg("¡Qué caída!")
	return hp0 - P.hp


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
		pick_trick(w, P, false)
		return
	if P.jumps == 0 and P.st >= 10:
		P.vel.y = 7.4
		P.jumps = 1
		P.st -= 10
		pick_trick(w, P, true)
		w.fx({"k": "doublejump", "p": P.pos, "trick": P.trick})
		return
	if Flight.can_fly(P):
		set_fly(w, true)
	else:
		P.set_meta("jbuf", JUMP_BUF) # sin botas ni hechizo no se vuela: se guarda el salto para el aterrizaje


static func set_fly(w, on: bool) -> void:
	var P = w.P
	if P.dead > 0:
		return
	if on and w.get_meta("oso_primordial_sellado",false):
		w.msg("No hay espacio para volar bajo la bóveda.")
		return
	if on:
		if P.fly or P.swim:
			return
		if not Flight.can_fly(P):
			w.msg(Flight.NEED_MSG)
			return
		if P.mp < 8 and not Flight.spell_on(P):
			w.msg("Necesitas maná para volar")
			return
		if P.mount != null:
			Pets.dismount(w)
		P.fly = true
		P.set_meta("fly_on", true) # flight.gd lo corta si se acaba el hechizo o te quitas las botas
		P.fly_t = 0.0
		P.ftrick = ""
		P.f_dir = Vector2.ZERO
		P.f_next = _trng.randf_range(4.0, 8.0)
		P.jumps = 2
		P.on_ground = false
		P.vel.y = maxf(P.vel.y, 5)
		if not P.fly_tip:
			P.fly_tip = true
			w.msg("¡Vuelas! Espacio sube · Mayús: turbo · Z baja")
	else:
		P.fly = false


## Cajas (muros de construcciones y de las casas de las ciudades) a lo largo del paso de este frame, en tramos de
## BOX_STEP m: la voltereta (22 m/s) a 30 o 20 fps avanza más de un metro por frame y, mirando solo el punto final,
## atravesaba un muro de 15 cm (informe del jugador en la casa de prueba de la planta 2).
const BOX_STEP := 0.12
static func _push_boxes_swept(w, from: Vector2, to: Vector2, y: float) -> Vector2:
	var d := to - from
	var n := int(ceil(d.length() / BOX_STEP))
	if n <= 1:
		return w.cols.push_boxes_xz(to.x, to.y, 0.38, y, 1.8)
	var cur := from
	for i in n:
		cur = w.cols.push_boxes_xz(cur.x + d.x / n, cur.y + d.y / n, 0.38, y, 1.8)
	return cur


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
	var air: bool = not (P.on_ground or P.coyote > 0) and not P.fly
	var sp := DASH_FLY_SPD if P.fly else (DASH_AIR_SPD if air else DASH_SPD)
	P.vel.x = dx * sp
	P.vel.z = dz * sp
	if air:
		P.vel.y = maxf(P.vel.y, 1.5) # impulso aéreo: casi horizontal, la gravedad baja a 8 mientras dura
	P.dash_t = DASH_T
	P.dash_cd = 0.7
	P.st -= 18
	P.face = atan2(dx, dz)
	P.vis_rot += JS.wrap_a(P.face - P.vis_rot) * 0.65 # el cuerpo encara el impulso casi al instante
	P.adash_t = DASH_T if P.mount == null else 0.0
	P.adash_dir = Vector2(dx, dz)
	P.adash_air = air
	P.roll_t = 0.0 # sin voltereta: el Anime Dash la sustituye
	P.trick = ""
	P.chain_t = 0.6
	Freerun.stand(P)
	w.fx({"k": "dash", "p": P.pos, "d": Vector3(dx, 0, dz), "air": air})


## Perfil de velocidad del Anime Dash: a tope casi todo el impulso y, en el último tramo (DASH_EXIT), baja con
## suavidad hasta la velocidad de movimiento que pide el jugador (0 si suelta): sin frenazo ni deslizamiento.
static func _dash_vel(P, vel: Vector3, exit_spd: float) -> Vector3:
	var k: float = P.adash_t / DASH_T # 1 → 0
	var top: float = DASH_FLY_SPD if P.fly else (DASH_AIR_SPD if P.adash_air else DASH_SPD)
	var s := top if k > DASH_EXIT else lerpf(exit_spd, top, JS.smooth(0.0, DASH_EXIT, k))
	vel.x = P.adash_dir.x * s
	vel.z = P.adash_dir.y * s
	return vel


## Segundos hasta tocar el suelo con la velocidad actual y gravedad 22: el suelo se mira donde caería en llano y
## se recalcula una vez con esa altura (cuesta arriba se cae antes, cuesta abajo después).
static func air_time(w, P) -> float:
	var vy: float = P.vel.y
	var t := maxf(0.05, 2.0 * vy / 22.0)
	for i in 2:
		var x: float = P.pos.x + P.vel.x * t
		var z: float = P.pos.z + P.vel.z * t
		var dh: float = w.ground_at(x, z, P.pos.y + 3.0) - float(P.pos.y) # altura del suelo de llegada sobre los pies
		var disc := vy * vy - 44.0 * dh
		if disc < 0.0:
			return 0.0 # no llega (un muro delante): sin acrobacia
		t = (vy + sqrt(disc)) / 22.0
	return t


## Movimiento horizontal en n pasos cortos, empujando fuera de los colisionadores en cada uno.
static func _sweep(w, P, d: Vector3, n: int) -> Vector3:
	n = clampi(n, 1, 12)
	var p: Vector3 = P.pos
	var bh := 1.8 if P.mount == null else 2.6
	for i in n:
		p += d / n
		var q: Vector2 = w.cols.push_out_xz(p.x, p.z, BODY_R, p.y, bh)
		q = w.cols.push_boxes_xz(q.x, q.y, BODY_R, p.y, 1.8)
		p.x = q.x
		p.z = q.y
	return p


## El dash se detiene contra una criatura viva (no la atraviesa): deja al héroe pegado a ella y corta el impulso.
## Devuelve la posición corregida, o null si no hay choque.
static func _dash_hit(w, P, pos: Vector3):
	for o in w.ents:
		if o.gone or o.dead or o.tame or o.get("ridden", false):
			continue
		var r: float = float(o.get("r", 0.6)) + BODY_R
		var dx: float = pos.x - o.pos.x
		var dz: float = pos.z - o.pos.z
		var d2 := dx * dx + dz * dz
		if d2 >= r * r or absf(pos.y - float(o.pos.y)) > 2.2:
			continue
		var d := sqrt(d2)
		var n: Vector2 = Vector2(dx, dz) / d if d > 0.001 else -P.adash_dir
		pos.x = o.pos.x + n.x * r
		pos.z = o.pos.z + n.y * r
		P.adash_t = minf(P.adash_t, DASH_T * DASH_EXIT * 0.3)
		w.fx({"k": "dashstop", "p": pos + Vector3(0, 1.0, 0)})
		return pos
	return null


## Acrobacia aérea ocasional al saltar (dbl: doble salto). Nunca la misma dos veces seguidas, y su duración se
## ajusta al tiempo en el aire previsto (air_time: con la altura del suelo donde va a caer) para acabar antes.
## Vuelo anime (aspecto): tiempo volando, frenada (desaceleración sin turbo), y cuándo empieza una acrobacia de vuelo.
## La aleatoriedad es cosmética (_trng), no la del mundo: no cambia nada del cooperativo.
static func _fly_feel(w, P, dt: float, boost: bool, hv: Vector2) -> void:
	P.fly_t += dt
	var hs := hv.length()
	var dec := (float(P.f_hs) - hs) / maxf(dt, 0.001)
	P.f_hs = hs
	var want_b := clampf((dec - 6.0) / 14.0, 0.0, 1.0) if hs > 2.0 else 0.0
	P.fbrk = move_toward(float(P.fbrk), want_b, dt * (6.0 if want_b > float(P.fbrk) else 2.5))
	P.f_cd = maxf(0.0, float(P.f_cd) - dt)
	if String(P.ftrick) != "":
		P.ftrick_t += dt
		if P.ftrick_t >= P.ftrick_dur:
			P.ftrick = ""
		P.f_boost = boost
		return
	var dir := hv / hs if hs > 0.5 else Vector2.ZERO
	var turned := 0.0
	if P.f_dir != Vector2.ZERO and dir != Vector2.ZERO:
		turned = absf(P.f_dir.angle_to(dir))
	P.f_dir = P.f_dir.lerp(dir, minf(1.0, dt * 3.0)).normalized() if P.f_dir != Vector2.ZERO else dir
	var ok: bool = P.f_cd <= 0.0 and P.fly_t > FLY_TAKEOFF + 0.3 and P.atk == null and P.cast_t <= 0 and P.cam != "1p" 		and float(P.fly_h) > 2.5
	if ok and boost and not P.f_boost and hs > 8.0 and _trng.randf() < 0.6: # arranque del turbo
		var bo := ["impulse", "flip"]
		bo.erase(_last_ftrick)
		start_ftrick(w, String(bo[_trng.randi() % bo.size()]))
	elif ok and turned > FTURN_ANG and hs > 7.0 and _last_ftrick != "turn" and _trng.randf() < 0.7: # cambio brusco de rumbo
		start_ftrick(w, "turn")
	else:
		if hs > 9.0:
			P.f_next -= dt
		if P.f_next <= 0.0:
			if ok and hs > 9.0:
				var opts := ["barrel", "drill"] if hs > 16.0 else ["barrel"]
				opts.erase(_last_ftrick)
				if not opts.is_empty():
					start_ftrick(w, String(opts[_trng.randi() % opts.size()]))
			P.f_next = _trng.randf_range(FTRICK_EVERY[0], FTRICK_EVERY[1])
	P.f_boost = boost


## Empieza la acrobacia de vuelo k (FTRICKS). También la usan las herramientas de capturas.
static func start_ftrick(_w, k: String) -> void:
	var P = _w.P
	if not FTRICKS.has(k) or not P.fly:
		return
	P.ftrick = k
	P.ftrick_t = 0.0
	P.ftrick_dur = float(FTRICKS[k])
	P.f_cd = FTRICK_CD + P.ftrick_dur
	_last_ftrick = k


static func pick_trick(w, P, dbl: bool) -> void:
	P.trick = ""
	if P.mount != null or P.swim or P.fly or P.cam == "1p":
		return
	if not dbl: # el salto normal no hace acrobacias (se reservan para el doble salto y el vuelo)
		return
	var p := TRICK_DBL_P
	if P.chain_t > 0:
		p += TRICK_CHAIN_P
	if _trng.randf() >= p:
		return
	var air := air_time(w, P)
	if air < 0.45:
		return
	var opts: Array = TRICKS.duplicate()
	opts.erase(_last_trick)
	var k: String = opts[_trng.randi() % opts.size()]
	P.trick = k
	P.trick_t = 0.0
	P.trick_dur = clampf(air * 0.8, 0.35, 0.95)
	_last_trick = k


## function damagePlayer(d,kx=0,kz=0)
## Returns the guard outcome (duel.gd): "" (ignored), "hit", "parry", "perfect", "block" or "break".
## Runs on co-op clients too (coop.gd "dmg"), so a client's own guard works there.
## Speeds on foot: walking by default, sprinting with Mayús held (before momentum, freerun.gd sprint_mul).
const WALK_SPD := 1.15
const RUN_SPD := 10.3


static func damage_player(w, d: float, kx: float = 0, kz: float = 0, e: String = "") -> String:
	var P = w.P
	if P.dead > 0 or P.dash_t > 0 or P.roll_t > ROLL_T - ROLL_IFRAME or P.adm.god or load("res://scripts/sim/civs.gd").in_safe(w, P.pos.x, P.pos.z): # mercado: zona neutral
		return ""
	if String(P.cap) == "jail" and float(P.esc_t) <= 0: # in a cell (capture.gd): left alone unless forcing the door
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
		d *= load("res://scripts/sim/weather_effects.gd").elem_mul(w, e) # clima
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
	if bool(w.get_meta("rng_hit", false)) and P.atk != null: # arrow / thrown hit mid-swing: hurts, no knock-up
		P.hurt_t = 0.2
		w.fx({"k": "shake", "a": 0.25})
		if P.hp <= 0:
			die(w)
		return res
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
	var x: float = f.x + 1.6 if f else (Terrain.Valley.START.x if Terrain.valley else 0.0)
	var z: float = f.z + 1.2 if f else (Terrain.Valley.START.y if Terrain.valley else 8.0)
	P.pos = Vector3(x, w.ground_at(x, z, (f.y if f else Terrain.PLAZA_Y) + 1), z)
	if f == null and Terrain.valley and w.has_meta("loma_spawn"):
		P.pos=w.get_meta("loma_spawn")
		P.pos.y=w.ground_at(P.pos.x,P.pos.z,P.pos.y+1.)
		P.yaw=PI*.5;P.face=P.yaw;P.vis_rot=P.yaw
	P.remove_meta("loma_ladder")
	P.remove_meta("loma_rest")
	P.remove_meta("loma_rest_exit")
	P.vel = Vector3.ZERO
	P.hp = JS.js_round(P.mhp() * 0.7)
	P.mp = P.mmp()
	P.food = maxf(P.food, 40)
	P.water = maxf(P.water, 40)
	P.dead = 0
	w.msg("Despiertas junto a tu hoguera" if f else ("Despiertas en el valle" if Terrain.valley else "Despiertas en el santuario"))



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
	# braced against something downhill (a rock, a wall, a landmark ledge): you rest on it and keep normal control
	# (the slide used to pin you there at SLIDE_MAX with no way out: the "stuck, doesn't respond" report)
	var bx: float = P.pos.x + d.x * 0.5
	var bz: float = P.pos.z + d.y * 0.5
	if w.cols.blocked(bx, bz, 0.38, P.pos.y + 0.05) or w.cols.ledge_blocked(bx, bz, P.pos.y) \
			or w.cols.push_boxes_xz(bx, bz, 0.38, P.pos.y, 1.8).distance_to(Vector2(bx, bz)) > 1e-3:
		return Vector2.ZERO
	return d


## Collision shaved the horizontal step (want → got). Drop the into-surface part of `vel` so the body does
## not sprint in place against a rock, post or terrace, and put back the along-surface part of the stick if
## the shave ate it (a graze used to crawl). Head-on keeps only GLIDE_PRESS into the face: enough for a jump
## to reach a ledge and mantle, not a full run. Letting go of the stick stops. The along-surface speed is the
## stick's own sideways part, not a boost, so you don't race off the end of a wall. Terrain slides and
## dashes are left alone.
static func _glide(vel: Vector3, want: Vector2, got: Vector2, dx: float, dz: float, move_spd: float) -> Vector3:
	var corr := want - got
	var clen := corr.length()
	if clen < 0.008:
		return vel
	var n_into := corr / clen
	var vh := Vector2(vel.x, vel.z)
	var into := vh.dot(n_into)
	if into <= 0.2:
		return vel
	var tangent := vh - n_into * into
	var wish := Vector2(dx, dz)
	var wl := wish.length()
	if wl >= 0.1 and move_spd >= 0.5:
		var wish_t := wish - n_into * wish.dot(n_into)
		var want_t := wish_t.length() / wl * move_spd
		if want_t > tangent.length() + 0.15 and wish_t.length() > 1e-4:
			tangent = wish_t / wish_t.length() * want_t
	var kept := minf(into, GLIDE_PRESS) if wl >= 0.1 else 0.0
	var slid := tangent + n_into * kept
	vel.x = slid.x
	vel.z = slid.y
	return vel


## Furthest value of one axis between a0 and a1 that stays off a ledge. fix_x: `fixed` is x, the axis is z.
static func _free_coord(w, fixed: float, a0: float, a1: float, y: float, fix_x: bool) -> float:
	var lo := 0.0
	var hi := 1.0
	var best := 0.0
	for _i in 8:
		var mid := (lo + hi) * 0.5
		var a := lerpf(a0, a1, mid)
		var blocked: bool = w.cols.ledge_blocked(fixed, a, y) if fix_x else w.cols.ledge_blocked(a, fixed, y)
		if blocked:
			hi = mid
		else:
			best = mid
			lo = mid
	return lerpf(a0, a1, best)


## Furthest point along frm → pos that stays off a ledge. Used when a corner blocks both axes.
static func _free_step(w, frm: Vector3, pos: Vector3) -> Vector2:
	var lo := 0.0
	var hi := 1.0
	var best := 0.0
	var y := pos.y
	for _i in 8:
		var mid := (lo + hi) * 0.5
		var p := frm.lerp(pos, mid)
		if w.cols.ledge_blocked(p.x, p.z, y):
			hi = mid
		else:
			best = mid
			lo = mid
	var out := frm.lerp(pos, best)
	return Vector2(out.x, out.z)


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
	if absf(float(w.cols.ledge_top(b.x, b.z)) - top) > 0.35 or w.cols.blocked(b.x, b.z, 0.3, top):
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


## The body turns after the heading on a critically damped spring (eases in and out); attacking, casting and
## first person keep the quick follow of the reference (the swing has to go where you aim).
static func _turn_body(P, dt: float) -> void:
	if P.cam == "1p" or P.face_t > 0:
		P.turn_v = 0.0
		P.vis_rot += JS.wrap_a(P.face - P.vis_rot) * minf(1, dt * 12.0)
		return
	var k := BODY_SPRING_MOUNT if P.mount != null else BODY_SPRING
	var x := JS.wrap_a(P.vis_rot - P.face)
	var tmp: float = (P.turn_v + k * x) * dt
	var e := exp(-k * dt)
	var step := clampf((x + tmp) * e - x, -BODY_RATE * dt, BODY_RATE * dt)
	P.turn_v = clampf((P.turn_v - k * tmp) * e, -BODY_RATE, BODY_RATE)
	P.vis_rot += step
