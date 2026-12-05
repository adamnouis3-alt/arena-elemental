## Spells (mundo.html ~1306-1425, setEl ~1818): SP mana/cooldown with the staff cost factor, refusal
## messages, damage of each element on an "oso" (lvl 1, común) in front of the player, a scaled case
## (lvl 5 + astral staff), knockback/lift and the hielo slow status. Mob AI is off (adm.noai) so the
## target stays put and the expected area damage can be recomputed from the effect's hit point.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const World := preload("res://scripts/sim/world.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Spells := preload("res://scripts/sim/spells.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")

const DT := 1.0 / 60.0


## Flat, dry spot (x, z, heading) outside the plaza with 40 m of flat ground ahead.
func flat_spot(h) -> Vector3:
	for i in 400:
		var a := i * 0.7
		var r := 50.0 + i * 0.5
		var x := sin(a) * r
		var z := cos(a) * r
		var good := Terrain.ground(x, z) > 1.0
		for k in 16:
			var px := x + sin(a) * k * 2.5
			var pz := z + cos(a) * k * 2.5
			if Terrain.slope_at(px, pz) > 0.35 or Terrain.ground(px, pz) < 1.0 or Terrain.biome(px, pz) != "pradera":
				good = false
		if good:
			return Vector3(x, z, a)
	h.ok(false, "found a flat spot")
	return Vector3(60, 0, 0)


func new_world(spot: Vector3) -> Object:
	var w = World.new()
	w.spawning = false
	w.day_t = 0.3
	w.P.adm.noai = true
	w.P.pos = Vector3(spot.x, Terrain.ground(spot.x, spot.y), spot.y)
	w.P.yaw = spot.z
	w.P.face = spot.z
	w.P.hand = "baculo"
	return w


func el_index(e: String) -> int:
	return Ref.t("KEYS").find(e)


## Spawn an oso `dist` m ahead of the player and pick the pitch whose aim ray passes closest to it.
func target_ahead(w, dist: float) -> Dictionary:
	var P = w.P
	var f := Vector3(sin(P.yaw), 0, cos(P.yaw))
	var p: Vector3 = P.pos + f * dist
	var o: Dictionary = Mobs.mk_mob(w, "oso", p.x, p.z, null, {"lvl": 1, "rar": 0})
	var c := Combat.g_center(o)
	var best := 1e9
	var bp := 0.18
	for k in 121:
		P.pitch = -0.5 + k * 0.01
		var d := Spells.aim_point(w).distance_to(c)
		if d < best:
			best = d
			bp = P.pitch
	P.pitch = bp
	return o


func events_of(w, k: String, e: String = "") -> Array:
	var a: Array = []
	for ev in w.events:
		if ev.k == k and (e == "" or ev.get("e", "") == e):
			a.append(ev)
	return a


func run_for(w, secs: float) -> void:
	for i in int(secs * 60):
		w.sim(DT)


func area_dmg(base: float, c: Vector3, p: Vector3, r: float, orr: float, mul: float) -> float:
	var R := r + orr * 0.7
	var d := c.distance_to(p)
	if d >= R:
		return -1.0
	return JS.js_round(base * (1 - 0.35 * JS.clampf_js(d / R, 0, 1)) * mul)


func run(h) -> void:
	var spot := flat_spot(h)
	_test_costs(h, spot)
	_test_refusals(h, spot)
	_test_set_el(h, spot)
	_test_damage(h, spot)
	h.finished = true


func _test_costs(h, spot: Vector3) -> void:
	var SP: Dictionary = Ref.t("SP")
	var STF: Dictionary = Ref.t("STF")
	for stf in ["aprendiz", "cetro", "astral"]:
		for e in Ref.t("KEYS"):
			for big in [false, true]:
				var w = new_world(spot)
				w.P.eq.baculo = stf
				Spells.set_el(w, el_index(e))
				var i := 1 if big else 0
				var cost := JS.js_round(float(SP[e].mp[i]) * float(STF[stf].cost))
				Spells.cast(w, big)
				var tag := "%s %s %s" % [e, "potente" if big else "normal", stf]
				h.near(w.P.mp, 100.0 - cost, 1e-9, "mana cost " + tag)
				h.near(w.P.cd[e], float(SP[e].cd[i]), 1e-9, "cooldown " + tag)
				h.near(w.P.cast_t, 0.32, 1e-9, "castT " + tag)
				h.ok(Spells.active(w).size() > 0, "effect spawned " + tag)
				# second cast while on cooldown: nothing happens
				var mp0: float = w.P.mp
				Spells.cast(w, big)
				h.near(w.P.mp, mp0, 1e-9, "no cast on cooldown " + tag)
	# a few literal values from SP x STF.cost
	var w2 = new_world(spot)
	w2.P.eq.baculo = "astral"
	Spells.set_el(w2, el_index("agua"))
	Spells.cast(w2, false)
	h.near(w2.P.mp, 100.0 - 13.0, 1e-9, "agua normal with astral costs round(16*.8)=13")
	# cooldown ticks down with the player update and casting works again
	run_for(w2, 0.65)
	h.near(w2.P.cd.agua, 0.0, 1e-9, "agua cooldown expired after .6 s")
	var mp1: float = w2.P.mp # (mana regenerates meanwhile)
	Spells.cast(w2, false)
	h.near(w2.P.mp, mp1 - 13.0, 1e-9, "second agua cast after cooldown")


func _test_refusals(h, spot: Vector3) -> void:
	var w = new_world(spot)
	w.P.hand = "arma"
	Spells.cast(w, false)
	h.eq(w.last_msg(), "Pulsa X para empuñar tu báculo: solo puedes usar magia con él", "refusal: staff not in hand")
	h.near(w.P.mp, 100.0, 1e-9, "no mana spent without staff in hand")
	# Combat.attack routes to melee when the weapon is in hand, to cast() with the staff
	w.P.hand = "baculo"
	w.P.eq.baculo = null
	Spells.cast(w, false)
	h.eq(w.last_msg(), "Necesitas un báculo para usar magia", "refusal: no staff equipped")
	w.P.eq.baculo = "aprendiz"
	w.P.mp = 5.0
	Spells.set_el(w, el_index("fuego"))
	Spells.cast(w, false)
	h.eq(w.last_msg(), "Te falta maná", "refusal: not enough mana")
	h.near(w.P.mp, 5.0, 1e-9, "mana untouched when refused")
	h.near(w.P.cd.fuego, 0.0, 1e-9, "no cooldown when refused")
	h.eq(Spells.active(w).size(), 0, "no effect when refused")
	w.P.mp = 100.0
	w.ui_open = true
	Spells.cast(w, false)
	h.near(w.P.mp, 100.0, 1e-9, "no cast while a UI is open")
	w.ui_open = false
	w.attack(false)
	h.near(w.P.mp, 82.0, 1e-9, "world.attack with staff in hand casts (fuego 18)")


func _test_set_el(h, spot: Vector3) -> void:
	var w = new_world(spot)
	Spells.set_el(w, -1)
	h.eq(w.P.el, 5, "setEl(-1) wraps to 5")
	Spells.set_el(w, 7)
	h.eq(w.P.el, 1, "setEl(7) wraps to 1")
	Spells.set_el(w, 3)
	h.eq(Ref.t("KEYS")[w.P.el], "aire", "setEl(3) is aire")


func _cast_at(h, spot: Vector3, e: String, big: bool, dist: float, lvl: int = 1, stf: String = "aprendiz") -> Array:
	var w = new_world(spot)
	w.P.lvl = lvl
	w.P.eq.baculo = stf
	var o := target_ahead(w, dist)
	Spells.set_el(w, el_index(e))
	w.events.clear()
	Spells.cast(w, big)
	h.ok(Spells.active(w).size() > 0, "%s cast spawned an effect" % e)
	run_for(w, 5.0)
	h.eq(Spells.active(w).size(), 0, "%s effects finished within 5 s" % e)
	return [w, o]


func _test_damage(h, spot: Vector3) -> void:
	var c: Vector3
	# ---- agua: direct 22 (42 potente), knockback d2*13, lift 3
	var r := _cast_at(h, spot, "agua", false, 7.0)
	var w = r[0]
	var o: Dictionary = r[1]
	var fl := events_of(w, "floater", "agua")
	h.eq(fl.size(), 1, "agua hits once")
	if fl.size():
		h.near(fl[0].n, 22.0, 1e-9, "agua damage lvl 1")
	h.near(o.hp, 170.0 - 22.0, 1e-9, "oso hp after agua")
	var f := Vector3(sin(w.P.yaw), 0, cos(w.P.yaw))
	h.near(Vector2(o.kx, o.kz).length(), 13.0, 1e-6, "agua knockback 13")
	h.ok(Vector2(o.kx, o.kz).dot(Vector2(f.x, f.z)) > 12.0, "agua pushes away from the player")
	h.near(o.vy, 3.0, 1e-9, "agua lift 3")
	r = _cast_at(h, spot, "agua", true, 7.0)
	fl = events_of(r[0], "floater", "agua")
	h.ok(fl.size() == 1 and is_equal_approx(fl[0].n, 42.0), "agua potente damage 42")
	# ---- scaled: lvl 5 (lvMul 1.24) x astral (mul 1.65)
	r = _cast_at(h, spot, "agua", false, 7.0, 5, "astral")
	w = r[0]
	fl = events_of(w, "floater", "agua")
	var mul: float = w.P.p_mul()
	h.near(mul, 1.24 * 1.65, 1e-9, "pMul lvl 5 astral")
	h.ok(fl.size() == 1 and is_equal_approx(fl[0].n, JS.js_round(22.0 * mul)), "agua scaled damage round(22*pMul)=45")

	# ---- fuego: explosion r 3.4, 26 dmg with hurtArea falloff, push 8
	r = _cast_at(h, spot, "fuego", false, 8.0)
	w = r[0]
	o = r[1]
	var ex := events_of(w, "explode", "fuego")
	fl = events_of(w, "floater", "fuego")
	h.eq(ex.size(), 1, "fuego explodes once")
	h.eq(fl.size(), 1, "fuego hits once")
	if ex.size() and fl.size():
		c = Combat.g_center(o)
		var exp_f := area_dmg(26.0, c, ex[0].p, 3.4, o.r, 1.0)
		h.ok(exp_f > 0, "fuego explosion reaches the oso")
		h.near(fl[0].n, exp_f, 1e-9, "fuego damage lvl 1 (26 with falloff)")
		h.ok(fl[0].n >= 17.0 and fl[0].n <= 26.0, "fuego damage within 26*[.65,1]")
	h.ok(Vector2(o.kx, o.kz).length() > 0.0, "fuego pushes")
	r = _cast_at(h, spot, "fuego", true, 8.0, 5, "astral")
	w = r[0]
	o = r[1]
	ex = events_of(w, "explode", "fuego")
	fl = events_of(w, "floater", "fuego")
	if ex.size() and fl.size():
		h.near(fl[0].n, area_dmg(55.0, Combat.g_center(o), ex[0].p, 5.5, o.r, w.P.p_mul()), 1e-9, "fuego potente scaled damage")
	else:
		h.ok(false, "fuego potente scaled hit")

	# ---- tierra: spikes, 24 with falloff, each creature once (hitSet), lift 7
	r = _cast_at(h, spot, "tierra", false, 7.0)
	w = r[0]
	o = r[1]
	fl = events_of(w, "floater", "tierra")
	h.eq(fl.size(), 1, "tierra hits the oso once (hit set)")
	var spikes := events_of(w, "spike")
	h.eq(spikes.size(), 11, "tierra normal raises 11 spikes")
	c = Combat.g_center(o)
	var exp_t := -1.0
	for s in spikes:
		var p := Vector3(s.x, Terrain.ground(s.x, s.z) + 1.3, s.z)
		exp_t = area_dmg(24.0, c, p, 1.9 * float(s.s), o.r, 1.0)
		if exp_t > 0:
			break
	if fl.size():
		h.near(fl[0].n, exp_t, 1e-9, "tierra damage lvl 1 (24 with falloff)")
	h.near(o.vy, 7.0, 1e-9, "tierra lift 7")
	r = _cast_at(h, spot, "tierra", true, 7.0)
	h.eq(events_of(r[0], "spike").size(), 48, "tierra potente raises 16x3 spikes")
	h.eq(events_of(r[0], "floater", "tierra").size(), 1, "tierra potente still hits once")

	# ---- aire: tornado ticks of 5 every .22 s, pulls in, lifts 5 when on the ground
	r = _cast_at(h, spot, "aire", false, 7.0)
	w = r[0]
	o = r[1]
	fl = events_of(w, "floater", "aire")
	h.ok(fl.size() >= 3, "aire ticks several times (%d)" % fl.size())
	var all5 := true
	for e in fl:
		all5 = all5 and is_equal_approx(e.n, 5.0)
	h.ok(all5, "aire tick damage 5")
	h.near(o.hp, 170.0 - 5.0 * fl.size(), 1e-9, "oso hp after aire")
	h.near(o.vy, 5.0, 1e-9, "aire lift 5")
	r = _cast_at(h, spot, "aire", true, 7.0)
	fl = events_of(r[0], "floater", "aire")
	h.ok(fl.size() >= 3 and is_equal_approx(fl[0].n, 8.0), "aire potente tick damage 8")

	# ---- rayo: strike at the aim point, 34 in r 3.6 with falloff, push 6, lift 4
	r = _cast_at(h, spot, "rayo", false, 9.0)
	w = r[0]
	o = r[1]
	var st := events_of(w, "strike")
	fl = events_of(w, "floater", "rayo")
	h.eq(st.size(), 1, "rayo strikes once")
	h.eq(fl.size(), 1, "rayo hits once")
	if st.size() and fl.size():
		var e_r := area_dmg(34.0, Combat.g_center(o), st[0].p + Vector3(0, 1.5, 0), 3.6, o.r, 1.0)
		h.near(fl[0].n, e_r, 1e-9, "rayo damage lvl 1 (34 with falloff)")
	h.near(o.vy, 4.0, 1e-9, "rayo lift 4")
	r = _cast_at(h, spot, "rayo", true, 9.0)
	h.eq(events_of(r[0], "strike").size(), 4, "rayo potente strikes 4 spots")

	# ---- hielo: 3 spears of 13 (7 of 15 potente), slow status 3 s
	r = _cast_at(h, spot, "hielo", false, 8.0)
	w = r[0]
	o = r[1]
	fl = events_of(w, "floater", "hielo")
	h.ok(fl.size() >= 1 and fl.size() <= 3, "hielo spears hit (%d)" % fl.size())
	var all13 := true
	for e in fl:
		all13 = all13 and is_equal_approx(e.n, 13.0)
	h.ok(all13, "hielo spear damage 13")
	h.near(o.hp, 170.0 - 13.0 * fl.size(), 1e-9, "oso hp after hielo")
	h.near(o.slow, 3.0, 1e-9, "hielo applies slow 3")
	r = _cast_at(h, spot, "hielo", true, 8.0)
	fl = events_of(r[0], "floater", "hielo")
	h.ok(fl.size() >= 1 and fl.size() <= 7 and is_equal_approx(fl[0].n, 15.0), "hielo potente spear damage 15")
	# non-hielo spells do not slow
	r = _cast_at(h, spot, "agua", false, 7.0)
	h.near(r[1].slow, 0.0, 1e-9, "agua does not slow")
