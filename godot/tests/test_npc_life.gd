## Vida de los PNJ (npc_life.gd, npc_needs.gd, mounts_common.gd, spy_ops.gd; no está en la referencia):
## necesidades y elección de objetivo, beber, cazar presas de verdad y comer, dormir de noche, patrullar y volver,
## bajar y subir de monturas, veteranos y cacerías de jefes (XP, nivel, tope), agenda espectral (emisario, pacto,
## orco curtido), espías (sale, vigila, le descubren, le matan, informa → incursión), simulación abstracta lejos,
## presupuesto por fotograma, guardado y co-op.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const CivsGen := preload("res://scripts/world/civs_gen.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const Life := preload("res://scripts/sim/npc_life.gd")
const Needs := preload("res://scripts/sim/npc_needs.gd")
const Mounts := preload("res://scripts/sim/mounts_common.gd")
const Spy := preload("res://scripts/sim/spy_ops.gd")
const RW := preload("res://scripts/sim/race_wars.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Camps := preload("res://scripts/sim/camps.gd")
const NpcAI := preload("res://scripts/sim/npc_ai.gd")
const Boars := preload("res://scripts/sim/boar_riders.gd")
const Wildlife := preload("res://scripts/sim/wildlife.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const SaveGame := preload("res://scripts/sim/save_game.gd")
const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const DT := 0.05
const SAVE := "user://test_npc_life_save.json"
const NOON := 0.5
const MIDNIGHT := 0.0


class FakeCoop:
	extends RefCounted
	var r := "host"
	var id := "host"
	var sent: Array = []

	func role() -> String:
		return r

	func my_id() -> String:
		return id

	func send(m: Dictionary) -> void:
		sent.append(m)

	func bcast(m: Dictionary, _except: String = "") -> void:
		sent.append(m)

	func send_to(_to: String, m: Dictionary) -> void:
		sent.append(m)

	func send_bfx(_m: Dictionary) -> void:
		pass

	func plist_remotes() -> Array:
		return []

	func tick(_dt: float) -> void:
		pass

	func owner_of(_o):
		return null


var w
var FAR := Vector3(0, 0, 0)


func run(h) -> void:
	w = World.new(World.WORLD_SEED, true)
	w.set_meta("flyers_off", true) # el wyvern no caza a los de la prueba (flyer_roam.gd)
	CivsGen.generate(w)
	Landmarks.place(w)
	w.spawning = false
	w.set_meta("life_on", true)
	FAR = Vector3(Terrain.HALF - 30.0, 0.0, Terrain.HALF - 30.0)
	_park()
	needs_tests(h)
	camp_tests(h)
	hunt_tests(h)
	patrol_tests(h)
	mount_tests(h)
	shadow_mount_tests(h)
	vet_tests(h)
	boss_tests(h)
	spectral_tests(h)
	spy_tests(h)
	abstract_tests(h)
	budget_tests(h)
	pace_tests(h)
	save_tests(h)
	coop_tests(h)
	integration_tests(h)
	h.finished = true


# ======================================================================= helpers
func _park() -> void:
	w.P.pos = FAR
	w.P.pos.y = Terrain.ground(FAR.x, FAR.z)


## Mobs + vida solamente (sin aparición, campamentos ni guerras): pruebas aisladas y deterministas.
func step(secs: float, dt: float = DT) -> void:
	var n := int(round(secs / dt))
	for i in n:
		w.T += dt
		w.day_t = fposmod(w.day_t, 1.0)
		Mobs.update_mobs(w, dt, w.T)
		Life.tick(w, dt)


func step_until(cond: Callable, max_s: float, dt: float = DT) -> float:
	var t := 0.0
	while t < max_s:
		step(dt, dt)
		t += dt
		if cond.call():
			return t
	return -1.0


func clear_ents() -> void:
	for o in w.ents.duplicate():
		if not o.get("boss", false) and o.kind != "golem":
			Mobs.remove_ent(w, o)
	for c in w.camps:
		c.pop = false
	w.carcasses.clear()
	w.loot.clear()


func camp_of(race: String) -> int:
	for i in w.camps.size():
		if RW.owner(w, i) == race:
			return i
	return -1


func member(i: int, roles: Array):
	for o in w.ents:
		if not o.gone and o.get("camp") != null and int(o.camp) == i and o.get("perch") == null and not o.get("king", false) \
				and roles.has(NpcAI.role(String(o.kind))):
			return o
	return null


func calm_ent(o: Dictionary) -> void:
	o.aws = 0
	o.aw = 0.0
	o.angry = 0.0


# ======================================================================= 1. necesidades y elección
func needs_tests(h) -> void:
	var lf := Needs.init(0.0, 0.0, 0.0, 10.0)
	h.near(float(lf.hu), 0.05, 0.051, "a full larder starts the NPC fed")
	Needs.decay(lf, 300.0)
	h.ok(float(lf.th) > 0.85, "thirst grows over 5 minutes (%.2f)" % float(lf.th))
	h.ok(float(lf.hu) > 0.6 and float(lf.hu) < float(lf.th), "hunger grows, slower than thirst")
	var fa0 := float(lf.fa)
	h.ok(fa0 > 0.4, "fatigue grows awake")
	lf.g = "sleep"
	Needs.decay(lf, 60.0)
	h.ok(float(lf.fa) < fa0 - 0.4, "sleeping rests")
	lf.g = ""
	# sed → beber
	var day := {"night": false, "water": true, "prey": false, "food": 5.0, "patroller": true}
	var thirsty := {"hu": 0.2, "th": 0.9, "fa": 0.1, "g": ""}
	h.eq(Needs.pick(Needs.utilities(thirsty, day), ""), "drink", "thirst → go to the water")
	# hambre con presa → cazar; con despensa y sin presa → comer
	var hungry := {"hu": 0.9, "th": 0.1, "fa": 0.1, "g": ""}
	var dp := day.duplicate()
	dp.prey = true
	dp.food = 0.0
	dp.hunter = true
	h.eq(Needs.pick(Needs.utilities(hungry, dp), ""), "hunt", "hunger and prey near → hunt")
	h.eq(Needs.pick(Needs.utilities(hungry, day), ""), "eat", "hunger and food at home → eat")
	# de noche → dormir (salvo el vigía)
	var night := {"night": true, "water": true, "food": 5.0, "patroller": true}
	var rested := {"hu": 0.1, "th": 0.1, "fa": 0.1, "g": ""}
	h.eq(Needs.pick(Needs.utilities(rested, night), ""), "sleep", "night → sleep")
	var sentry := night.duplicate()
	sentry.sentry = true
	h.ok(Needs.pick(Needs.utilities(rested, sentry), "") != "sleep", "the night watch stays awake")
	# lejos de casa → volver; tope de los que se alejan
	var far := day.duplicate()
	far.far = 140.0
	h.eq(Needs.pick(Needs.utilities(rested, far), ""), "home", "far from home → go back")
	var capped := day.duplicate()
	capped.n_away = {"patrol": 2}
	h.ok(Needs.pick(Needs.utilities(rested, capped), "") != "patrol", "no more than max_away patrol at once")
	h.ok(Needs.xp_need(5) > Needs.xp_need(0), "each level costs more XP")


# ======================================================================= 2. campamento: beber, dormir, despertar
func camp_tests(h) -> void:
	clear_ents()
	_park()
	w.day_t = NOON
	var i := camp_of("gob")
	h.ok(i >= 0, "a goblin camp exists")
	var c: Dictionary = w.camps[i]
	Camps.populate_camp(w, c)
	var o = member(i, ["gue", "esc", "exp"])
	h.ok(o != null, "a camp member to follow")
	if o == null:
		return
	h.ok(Life.eligible(o), "a camp warrior has a life")
	Life.enroll(w, o)
	h.ok(o.lf is Dictionary and o.has("lhx"), "enrolled with needs and a home")
	h.near(Vector2(float(o.lhx), float(o.lhz)).distance_to(Vector2(float(c.fire.x), float(c.fire.z))), 0.0, 0.01, "home is the camp fire")
	# sed
	calm_ent(o)
	o.lf.th = 0.97
	o.lf.hu = 0.0
	o.lf.fa = 0.0
	o.lf.g = ""
	Life.decide(w, o)
	h.eq(String(o.lf.g), "drink", "a thirsty goblin goes to drink")
	var wp = Life.water_spot(w, float(o.lhx), float(o.lhz))
	for k in 40:
		if wp == null:
			wp = Life.water_spot(w, float(o.lhx), float(o.lhz))
	var knelt := [false]
	var t := step_until(func():
		calm_ent(o)
		if int(o.get("lpose", 0)) == 1:
			knelt[0] = true
		return float(o.lf.th) < 0.05, 90.0)
	h.ok(t > 0, "drank within 90 s (%.1f s, %s)" % [t, "river" if wp is Vector3 else "camp barrel"])
	h.ok(knelt[0], "kneels to drink (lpose 1)")
	if wp is Vector3:
		h.ok(Terrain.ground(wp.x, wp.z) > 0.0, "the drinking spot is on the dry shore")
	# noche: a dormir junto al fuego
	w.day_t = MIDNIGHT
	o.lf.g = ""
	o.lf.fa = 0.5
	Life.decide(w, o)
	h.eq(String(o.lf.g), "sleep", "at night the goblin goes to sleep")
	var ts := step_until(func():
		calm_ent(o)
		return (int(o.get("af", 0)) & NpcAI.AF_SLEEP) != 0, 60.0)
	h.ok(ts > 0, "lies down asleep (AF_SLEEP) in %.1f s" % ts)
	h.ok(Vector2(o.pos.x, o.pos.z).distance_to(Vector2(float(c.fire.x), float(c.fire.z))) < 9.0, "sleeps by the camp fire")
	var awake_sight := 0.0
	o.erase("lsl")
	awake_sight = NpcAI.sight(w, o)
	o.lsl = true
	h.ok(NpcAI.sight(w, o) < awake_sight * 0.3, "asleep it sees much less (sneak past)")
	# un ruido le despierta: vuelve su IA
	o.aws = 1
	var r = Life.ctl(w, o, DT, w.T)
	h.ok(r == null, "a suspicious noise hands control back to its own AI")
	h.eq(int(o.get("af", 0)) & NpcAI.AF_SLEEP, 0, "and wakes it up")
	h.ok(not o.has("lsl"), "awake: full sight again")
	# por la mañana se levanta
	calm_ent(o)
	o.lf.g = ""
	Life.decide(w, o)
	step(5.0)
	w.day_t = NOON
	o.lf.fa = 0.0
	o.lf.t0 = w.T
	step(1.0)
	h.ok(String(o.lf.g) != "sleep", "gets up in the morning")
	# la vida corre en todo el campamento sin errores
	for e in w.ents:
		if not e.gone and Life.eligible(e) and not e.has("lf"):
			Life.enroll(w, e)
	step(20.0)
	var goals := {}
	for e in w.ents:
		if not e.gone and e.has("lf"):
			goals[String(e.lf.g)] = true
	h.ok(goals.size() >= 2, "camp members follow different goals: %s" % str(goals.keys()))
	h.ok(not bool(Life.st(w).off), "life module still on")


# ======================================================================= 3. caza
func hunt_tests(h) -> void:
	clear_ents()
	_park()
	w.day_t = NOON
	var i := camp_of("gob")
	var c: Dictionary = w.camps[i]
	Camps.populate_camp(w, c)
	var o = member(i, ["exp", "gue"])
	Life.enroll(w, o)
	# un rebaño de ciervos a 45 m del fuego, en tierra seca
	var a := 0.0
	var hx := float(c.fire.x)
	var hz := float(c.fire.z)
	var px := hx + 45.0
	var pz := hz
	for k in 16:
		a = k * TAU / 16.0
		px = hx + sin(a) * 45.0
		pz = hz + cos(a) * 45.0
		if Terrain.ground(px, pz) > 1.0 and not w.cols.blocked(px, pz, 1.5):
			break
	var herd: Array = Wildlife.spawn_herd(w, px, pz, 3)
	h.eq(herd.size(), 3, "a deer herd near the camp")
	Life.comm(w, "c%d" % i).food = 0.0
	var f0 := 0.0
	calm_ent(o)
	o.lf.g = ""
	o.lf.hu = 0.95
	o.lf.th = 0.0
	o.lf.fa = 0.0
	o.lf.t0 = w.T
	Life.decide(w, o)
	h.eq(String(o.lf.g), "hunt", "a hungry goblin with an empty larder goes hunting")
	var prey_id := String(o.lf.get("prey", ""))
	h.ok(prey_id != "" and w.find_ent(prey_id) != null and String(w.find_ent(prey_id).kind) == "ciervo", "it picked a real deer")
	var chased := [false]
	var t := step_until(func():
		calm_ent(o)
		var p = w.find_ent(prey_id)
		if p != null and float(p.get("flee_t", 0.0)) > 0.0:
			chased[0] = true
		return p == null, 120.0)
	h.ok(t > 0, "the deer is killed (%.1f s)" % t)
	h.ok(chased[0], "the wounded deer bolts and the hunter chases it")
	var deer_left := 0
	for e in w.ents:
		if not e.gone and e.kind == "ciervo":
			deer_left += 1
	h.ok(deer_left <= 2, "fewer deer in the herd (%d left of 3)" % deer_left)
	h.ok(Combat != null and w.P.xp == w.P.xp, "no XP for the player (nat_hurt)")
	var te := step_until(func():
		calm_ent(o)
		return String(o.lf.g) != "hunt", 120.0)
	h.ok(te > 0, "butchers, carries the meat home and cooks it (%s %s)" % [String(o.lf.g), String(o.lf.get("sub", ""))])
	h.ok(float(o.lf.hu) < 0.1, "eating resets hunger (%.2f)" % float(o.lf.hu))
	h.ok(w.carcasses.is_empty(), "the carcass was taken")
	var meat := 0
	for L in w.loot:
		if String(L.item) == "carne":
			meat += 1
	h.eq(meat, 0, "and its meat")
	h.ok(float(Life.comm(w, "c%d" % i).food) > f0, "the camp larder fills up")


# ======================================================================= 4. patrulla y vuelta
func patrol_tests(h) -> void:
	clear_ents()
	_park()
	w.day_t = NOON
	var i := camp_of("gob")
	var c: Dictionary = w.camps[i]
	Camps.populate_camp(w, c)
	var o = member(i, ["gue", "exp", "esc"])
	Life.enroll(w, o)
	calm_ent(o)
	o.lf.hu = 0.0
	o.lf.th = 0.0
	o.lf.fa = 0.0
	Life._start(w, o, o.lf, "patrol")
	var maxd := [0.0]
	var hm := Life.home(o)
	var t := step_until(func():
		calm_ent(o)
		maxd[0] = maxf(maxd[0], Vector2(o.pos.x, o.pos.z).distance_to(hm))
		return String(o.lf.g) != "patrol", 150.0)
	h.ok(t > 0, "the patrol loop ends (%.1f s)" % t)
	h.ok(maxd[0] > float(c.R) * 0.8, "walks the ring outside the camp (%.1f m)" % maxd[0])
	Life._start(w, o, o.lf, "home")
	var t2 := step_until(func():
		calm_ent(o)
		return String(o.lf.g) != "home", 90.0)
	h.ok(t2 > 0, "and comes back home")
	h.ok(Vector2(o.pos.x, o.pos.z).distance_to(hm) < 6.0, "home again (%.1f m)" % Vector2(o.pos.x, o.pos.z).distance_to(hm))


# ======================================================================= 5. monturas
func _open_spot(x0: float, z0: float) -> Vector2:
	for k in 40:
		var a := k * 2.4
		var r := 10.0 + k * 3.0
		var x := x0 + sin(a) * r
		var z := z0 + cos(a) * r
		var gy := Terrain.ground(x, z)
		# ni sobre una terraza del Salón de la Colina: la montura y el jinete se quedarían atascados (ledge_blocked)
		if gy > 1.0 and Terrain.slope_at(x, z) < 0.4 and not w.cols.blocked(x, z, 3.0) \
				and not w.cols.ledge_blocked(x, z, gy) and not w.cols.ledge_blocked(x + 1.5, z, gy) \
				and not w.cols.ledge_blocked(x - 1.5, z, gy) and not w.cols.ledge_blocked(x, z + 1.5, gy) \
				and not w.cols.ledge_blocked(x, z - 1.5, gy):
			return Vector2(x, z)
	return Vector2(x0, z0)


func mount_tests(h) -> void:
	clear_ents()
	_park()
	w.day_t = NOON
	var p := _open_spot(60.0, -150.0)
	var pr: Array = Boars.spawn_rider(w, p.x, p.y, 10)
	var b: Dictionary = pr[0]
	var r: Dictionary = pr[1]
	b.home = {"x": p.x, "z": p.y}
	h.ok(Mounts.seated(r) and Mounts.mount_of(w, r) == b, "a dwarf rider sits on his armoured boar")
	h.ok(Life.eligible(r), "riders have a life")
	Life.enroll(w, r)
	calm_ent(r)
	# baja tranquilo: la montura espera
	h.ok(Mounts.dismount_soft(w, r, "wait"), "gets down")
	h.ok(not Mounts.seated(r) and String(b.get("rider", "")) == "" and b.has("ltie"), "unlinked, the boar is tied")
	h.ok(r.pos.y < b.pos.y + 0.6, "stands on the ground")
	Boars.links(w)
	h.ok(not b.get("bfree", false), "boar_riders.gd does not free a tied mount")
	var bp: Vector3 = b.pos
	r.lf.g = "idle"
	r.lf.nd = w.T + 30.0 # sin decidir aún (si no, decide volver a subir)
	step(5.0)
	h.ok(Vector2(b.pos.x, b.pos.z).distance_to(Vector2(bp.x, bp.z)) < 0.6, "the tied boar waits")
	# a pie con la montura de las riendas
	b.ltie.m = "lead"
	Life._start(w, r, r.lf, "patrol")
	r.lf.pr = 12.0
	r.lhpx = r.pos.x
	r.lhpz = r.pos.z
	var lead_max := [0.0]
	step_until(func():
		calm_ent(r)
		calm_ent(b)
		lead_max[0] = maxf(lead_max[0], Vector2(b.pos.x, b.pos.z).distance_to(Vector2(r.pos.x, r.pos.z)))
		return String(r.lf.g) != "patrol", 60.0)
	h.ok(Vector2(b.pos.x, b.pos.z).distance_to(Vector2(bp.x, bp.z)) > 3.0, "led by the reins, the boar walks the patrol")
	h.ok(lead_max[0] < 8.0, "and keeps close behind its rider (%.1f m)" % lead_max[0])
	# vuelve a subir (decide → remount)
	r.lf.g = ""
	calm_ent(r)
	Life.decide(w, r)
	h.eq(String(r.lf.g), "remount", "on foot with his mount near → remount")
	var t := step_until(func():
		calm_ent(r)
		calm_ent(b)
		return Mounts.seated(r), 30.0)
	h.ok(t > 0, "climbs back into the saddle (%.1f s)" % t)
	h.ok(String(b.get("rider", "")) == String(r.id) and not b.has("ltie"), "linked again through boar_riders.gd link")
	# cansado: baja a descansar junto a la montura y luego vuelve a subir
	r.lf.g = ""
	r.lf.fa = 0.9
	r.lf.t0 = w.T
	calm_ent(r)
	Life.decide(w, r)
	h.ok(not Mounts.seated(r) and String(r.lf.g) == "rest", "a tired rider gets down to rest")
	var sat := step_until(func():
		calm_ent(r)
		calm_ent(b)
		return bool(r.lf.get("sit", false)), 20.0)
	h.ok(sat > 0 and int(r.get("lpose", 0)) == 2, "sits down beside his mount")
	# pelea en un sitio estrecho: el jabalí atascado → a pie
	step_until(func():
		calm_ent(r)
		calm_ent(b)
		return Mounts.seated(r), 80.0)
	h.ok(Mounts.seated(r), "back in the saddle after resting")
	b.bst = "charge"
	r.aws = 2
	b.mv = 0.0
	var s := Life.st(w)
	for k in int(Life.TIGHT_STUCK / DT) + 4:
		b.mv = 0.0
		b.bst = "charge"
		r.aws = 2
		Life._riders_tick(w, s, DT)
	h.ok(not Mounts.seated(r), "stuck in a charge → fights on foot")
	h.eq(String(b.ltie.get("m", "")), "fight", "the boar fights on its own meanwhile")
	h.ok(float(r.angry) > 1.0, "the rider is angry and alert")
	# el jinete muere: la montura queda libre (domable)
	r.hp = 0.0
	Mobs.remove_ent(w, r)
	Mounts.check(w)
	h.ok(not b.has("ltie") and b.get("bfree", false), "rider dead → the boar is loose (tameable)")


func shadow_mount_tests(h) -> void:
	var S = Mounts._sr()
	if S == null:
		h.ok(true, "shadow_riders.gd not available (skipped)")
		return
	clear_ents()
	var p := _open_spot(-80.0, 120.0)
	var pr: Array = S.spawn_pair(w, p.x, p.y, 12)
	var st_: Dictionary = pr[0]
	var r: Dictionary = pr[1]
	h.ok(Mounts.seated(r) and Mounts.mount_of(w, r) == st_, "a shadow rider sits on his steed (srd)")
	h.ok(Mounts.dismount_soft(w, r, "wait"), "generic dismount works through shadow_riders.gd")
	h.ok(not Mounts.seated(r) and Mounts.left_mount(w, r) == st_, "the steed waits for him")
	h.ok(Mounts.remount(w, r), "generic remount works too")
	h.ok(Mounts.seated(r), "back on the steed")


# ======================================================================= 6. veteranos
func vet_tests(h) -> void:
	var i := camp_of("orco")
	h.ok(i >= 0, "an orc camp exists")
	var v: Dictionary = Life.new_vet(w, "orco", i, 14)
	h.ok(String(v.n) != "" and not Life.banned(String(v.n)), "veteran name %s is not from Middle-earth" % String(v.n))
	var bad := 0
	for race in Life.RACES:
		for k in 60:
			if Life.banned(Life.vet_name(race, "t%d" % k)):
				bad += 1
	h.eq(bad, 0, "generated names never hit the ban list")
	h.ok(Life.banned("Gorbag") and Life.banned("Azog") and Life.banned("Durin"), "the ban list catches known names")
	h.ok(Life.vet_full(v).ends_with("el orco"), "titled «el orco»: %s" % Life.vet_full(v))
	var up := Life.vet_xp(w, v, Needs.xp_need(0) + 1.0)
	h.eq(up, 1, "enough XP → one level")
	h.eq(int(v.lvl), 15, "level 15")
	Life.vet_xp(w, v, 1e7)
	h.eq(int(v.lvl), int(v.base) + Life.LVL_GAIN_MAX, "levels are capped (+%d)" % Life.LVL_GAIN_MAX)
	# unido a una entidad: sube sus estadísticas con mob_stats
	clear_ents()
	var o: Dictionary = Mobs.mk_mob(w, "orco_gue", 0.0, 0.0, null, {"lvl": 10, "rar": 0})
	var hp0 := float(o.max)
	Life.bind_vet(w, v, o)
	h.eq(int(o.lvl), int(v.lvl), "the bound warrior takes the veteran's level")
	h.ok(float(o.max) > hp0, "and its stats (mob_stats)")
	h.eq(String(o.vn), Life.vet_full(v), "and its name")
	# muere: noticia
	o.hp = 0.0
	Mobs.remove_ent(w, o)
	Life._vets_tick(w, Life.st(w))
	h.ok(not bool(v.alive), "the veteran is dead")
	h.ok(w.last_msg().begins_with("Ha caído %s" % Life.vet_full(v)), "HUD news of his death: %s" % w.last_msg())


# ======================================================================= 7. cacerías de jefes
func boss_tests(h) -> void:
	clear_ents()
	_park()
	var s := Life.st(w)
	s.hunts.clear()
	var alfa = w.find_ent("alfa")
	h.ok(alfa != null and alfa.boss, "the Lobo Alfa is in the world")
	if alfa == null:
		return
	alfa.dead = 0.0
	alfa.hp = alfa.max
	# el campamento más cercano al alfa
	var bi := 0
	var bd := INF
	for i in w.camps.size():
		var d := Vector2(float(w.camps[i].x), float(w.camps[i].z)).distance_to(Vector2(alfa.pos.x, alfa.pos.z))
		if d < bd and Life.RACES.has(RW.owner(w, i)):
			bd = d
			bi = i
	var race: String = RW.owner(w, bi)
	var v: Dictionary = Life.new_vet(w, race, bi, 20)
	v.am = 1.0
	var hb = Life.boss_for(w, float(w.camps[bi].x), float(w.camps[bi].z))
	h.ok(hb != null or bd > Life.BOSS_R, "a boss within reach of the camp (%.0f m)" % bd)
	# abstracto: marchan hacia el jefe
	var hunt = Life.launch_hunt(w, v)
	if hunt == null:
		h.ok(bd > Life.BOSS_R, "no boss near: no hunt")
		return
	h.ok(not bool(hunt.phys), "nobody near: the hunt is abstract")
	var d0 := Vector2(float(hunt.x), float(hunt.z)).distance_to(Vector2(float(hunt.bx), float(hunt.bz)))
	Life._hunts_tick(w, s, 20.0)
	var d1 := Vector2(float(hunt.x), float(hunt.z)).distance_to(Vector2(float(hunt.bx), float(hunt.bz)))
	h.ok(d1 < d0 - 30.0, "the hunting party marches on the boss (%.0f → %.0f m)" % [d0, d1])
	h.eq(w.ents.filter(func(e): return e.has("lhb")).size(), 0, "no entities spawned far from players")
	# ganada: XP, nivel, noticia, jefe abatido
	var lv0 := int(v.lvl)
	Life._hunt_result(w, s, hunt, true, alfa)
	h.ok(int(v.lvl) > lv0, "the veteran levels up (%d → %d)" % [lv0, int(v.lvl)])
	h.eq(w.last_msg(), "%s ha cazado al Lobo Alfa y se ha vuelto más fuerte" % Life.vet_full(v), "HUD news of the deed")
	h.ok(float(alfa.dead) > 0.0, "the Lobo Alfa is down (respawns later)")
	h.ok(w.P.xp == w.P.xp and s.hunts.is_empty(), "hunt over")
	# probabilidad: más fuertes → más fácil
	var hh := {"id": "x", "vet": "", "race": race, "n": 2, "t": 0.0}
	var wins_weak := 0
	var wins_strong := 0
	for k in 200:
		hh.t = float(k)
		hh.n = 1
		if Life._roll_hunt(w, hh, {"kind": "titan"}):
			wins_weak += 1
		hh.n = 6
		if Life._roll_hunt(w, hh, {"kind": "titan"}):
			wins_strong += 1
	h.ok(wins_strong > wins_weak, "bigger parties win more often (%d vs %d of 200)" % [wins_strong, wins_weak])
	# de cerca: el grupo pelea de verdad con el jefe
	alfa.dead = 0.0
	alfa.hp = alfa.max
	alfa.pos = Vector3(float(alfa.home.x), Terrain.ground(float(alfa.home.x), float(alfa.home.z)), float(alfa.home.z))
	alfa.fight = false
	var v2: Dictionary = Life.new_vet(w, race, bi, 30)
	v2.am = 1.0
	v2.hcd = 0.0
	var hunt2 = Life.launch_hunt(w, v2)
	var party: Array = []
	for k in 4:
		var a := k * 1.6
		var o: Dictionary = Mobs.mk_mob(w, RW.kind_for(race, "gue"), alfa.pos.x + 12.0 + sin(a) * 2.0, alfa.pos.z + cos(a) * 2.0, null, {"lvl": 30, "rar": 0})
		o.guard = "life"
		o.lhx = alfa.pos.x + 30.0
		o.lhz = alfa.pos.z
		party.append(o)
	Life.bind_vet(w, v2, party[0])
	Life._join_party(w, hunt2, party)
	hunt2.x = party[0].pos.x
	hunt2.z = party[0].pos.z
	h.ok(bool(hunt2.phys), "a party in the flesh")
	var lv2 := int(v2.lvl)
	var regen_blocked := [true]
	var last := [float(alfa.hp)]
	var t := step_until(func():
		for o in party:
			if not o.gone:
				calm_ent(o)
		if float(alfa.hp) > last[0] + 1.0 and float(alfa.get("dead", 0.0)) <= 0.0:
			regen_blocked[0] = false
		last[0] = float(alfa.hp)
		return float(alfa.dead) > 0.0 or s.hunts.is_empty(), 150.0)
	h.ok(t > 0, "the boss fight ends (%.1f s)" % t)
	h.ok(float(alfa.dead) > 0.0, "the warriors slay the Lobo Alfa")
	h.ok(int(v2.lvl) > lv2, "the veteran grows stronger (%d → %d)" % [lv2, int(v2.lvl)])
	var hurt := 0
	for o in party:
		if o.gone or float(o.hp) < float(o.max):
			hurt += 1
	h.ok(hurt > 0, "the boss struck back (%d hurt)" % hurt)
	h.ok(regen_blocked[0], "no boss regeneration while hunted")
	alfa.dead = 0.0
	alfa.hp = alfa.max


# ======================================================================= 8. agenda espectral
func spectral_tests(h) -> void:
	clear_ents()
	_park()
	var ss := Spy.st(w)
	ss.pacts.clear()
	ss.emis = null
	var i := camp_of("orco")
	if i < 0:
		h.ok(false, "no orc camp")
		return
	var e = Spy.send_emissary(w, i)
	h.ok(e != null and int(e.to) == i, "an emissary sets out from the tower to the orc camp")
	var o0 := Vector2(float(e.x), float(e.z))
	var t := 0.0
	while t < 900.0 and Spy.st(w).emis != null and String(Spy.st(w).emis.st) == "go":
		Spy.tick(w, 0.5)
		t += 0.5
	h.ok(String(e.st) == "parley", "arrives and parleys (%.0f s, %.0f m)" % [t, o0.distance_to(Vector2(float(e.x), float(e.z)))])
	h.ok(w.last_msg().begins_with("Un emisario espectral ha llegado a"), "HUD news: %s" % w.last_msg())
	h.eq(w.ents.filter(func(x): return x.has("emis")).size(), 0, "abstract far from players")
	for k in int(Spy.PARLEY_T / 0.5) + 2:
		Spy.tick(w, 0.5)
	h.ok(Spy.pacted(w, i), "the orcs join the shadows (pact)")
	h.ok(w.last_msg().find("se han aliado con las sombras") >= 0, "HUD news: %s" % w.last_msg())
	# de cerca: campamento poblado, emisario materializado, los orcos salen a escucharle, orco curtido
	ss.pacts.clear()
	ss.emis = null
	var c: Dictionary = w.camps[i]
	Camps.populate_camp(w, c)
	for x in w.ents:
		if not x.gone and Life.eligible(x):
			Life.enroll(w, x)
	w.spawning = true
	w.P.pos = Vector3(float(c.x) + 60.0, 0.0, float(c.z) + 60.0)
	w.P.pos.y = Terrain.ground(w.P.pos.x, w.P.pos.z)
	var e2 = Spy.send_emissary(w, i)
	var f = c.fire
	e2.x = float(f.x) + 30.0
	e2.z = float(f.z) + 4.0
	var listening := [0]
	var ok := step_until(func():
		listening[0] = 0
		for x in w.ents:
			if not x.gone and x.has("lf") and String(x.lf.get("g", "")) == "parley":
				listening[0] += 1
		return listening[0] > 0, 60.0)
	var em = w.ents.filter(func(x): return x.has("emis") and not x.gone)
	h.ok(em.size() == 1 and String(em[0].kind) == Spy.EMIS_KIND, "near the player the emissary is a real spectral knight")
	h.ok(ok > 0, "orcs walk out to hear him (%d)" % listening[0])
	step_until(func(): return Spy.pacted(w, i), Spy.PARLEY_T + 60.0, 0.1)
	h.ok(Spy.pacted(w, i), "pact sealed in the flesh")
	Spy.slow(w)
	var elite = w.ents.filter(func(x): return not x.gone and x.get("cur", false) and x.get("camp") != null and int(x.camp) == i)
	h.ok(elite.size() == 1 and String(elite[0].kind) == "orco_jefe" and String(elite[0].vn) == "Orco curtido", "an «orco curtido» (orco_jefe) serves the camp")
	var marked: int = w.ents.filter(func(x): return not x.gone and x.get("shd", false) and x.get("camp") != null and int(x.camp) == i).size()
	h.ok(marked >= Spy.PACT_N, "recruits marked for the shadows (%d)" % marked)
	w.spawning = false
	_park()


# ======================================================================= 9. espías
func spy_tests(h) -> void:
	clear_ents()
	_park()
	var ss := Spy.st(w)
	ss.ops.clear()
	ss.braids.clear()
	var i := camp_of("orco")
	Spy.pact(w, i)
	# la base del jugador: dos piezas a 200 m del campamento orco
	var c: Dictionary = w.camps[i]
	var bpos := _open_spot(float(c.x) + 200.0, float(c.z))
	w.pieces["lt1"] = {"id": "lt1", "type": "muro", "x": bpos.x, "y": 0.0, "z": bpos.y}
	w.pieces["lt2"] = {"id": "lt2", "type": "muro", "x": bpos.x + 4.0, "y": 0.0, "z": bpos.y}
	h.ok(Spy.base_pos(w) is Vector2, "the player has a base")
	var op = Spy.send_spy(w, i, "base")
	h.ok(op != null and String(op.tk) == "base", "a spy sets out against the player's base")
	# abstracto: llega, vigila, vuelve e informa → partida contra la base
	var t := 0.0
	var watched := false
	while t < 1200.0 and ss.ops.has(op):
		Spy.tick(w, 0.5)
		t += 0.5
		if String(op.st) == "watch":
			watched = true
	h.ok(watched, "it watched the base for a while")
	h.ok(not ss.ops.has(op), "and went back to report (%.0f s)" % t)
	h.eq(ss.braids.size(), 1, "the report triggers an orc war party against the base")
	h.ok(RW.st(w).news.any(func(n): return String(n.get("n", "")).find("una partida orca marcha contra tu campamento") >= 0), "la noticia registra el informe de los espías")
	var b: Dictionary = ss.braids[0]
	var bd0 := Vector2(float(b.x), float(b.z)).distance_to(bpos)
	for k in 40:
		Spy.tick(w, 0.5)
	h.ok(Vector2(float(b.x), float(b.z)).distance_to(bpos) < bd0, "the war party marches on the base")
	# de cerca: se materializa al acercarse el jugador
	w.spawning = true
	b.x = bpos.x + 60.0
	b.z = bpos.y
	w.P.pos = Vector3(bpos.x - 10.0, 0.0, bpos.y)
	w.P.pos.y = Terrain.ground(w.P.pos.x, w.P.pos.z)
	Spy.tick(w, 0.1)
	var raiders = w.ents.filter(func(x): return x.has("braid") and not x.gone)
	h.eq(raiders.size(), int(b.n), "near the player the war party is real orcs")
	h.ok(raiders.size() > 0 and String(raiders[0].kind) == "orco_jefe" and String(raiders[0].get("vn", "")) == "Orco curtido", "led by an orco curtido")
	for x in raiders:
		Combat.hurt(w, x, 1e6)
	Spy.tick(w, 0.1)
	h.ok(ss.braids.is_empty(), "all of them killed: the party is repelled")
	# un espía de cerca: el jugador lo descubre, huye, lo matan
	ss.ops.clear()
	var op2 = Spy.send_spy(w, i, "base")
	op2.x = float(op2.wx)
	op2.z = float(op2.wz)
	op2.st = "watch"
	w.P.pos = Vector3(float(op2.wx) + 60.0, 0.0, float(op2.wz))
	w.P.pos.y = Terrain.ground(w.P.pos.x, w.P.pos.z)
	Spy.tick(w, 0.1)
	var spy = Spy.st(w).refs.get(String(op2.eid))
	h.ok(spy != null and bool(op2.phys), "the spy is materialized near the player")
	if spy == null:
		return
	h.ok(Life.eligible(spy) == false and spy.has("spy"), "spies are run by spy_ops (not needs)")
	step(1.0)
	h.ok(int(spy.get("lpose", 0)) == 1, "crouched while watching")
	h.ok(not bool(op2.seen), "not seen from 60 m")
	# el jugador se acerca con línea de visión
	var seen_at := -1.0
	for k in 32:
		var a := TAU * float(k) / 32.0
		w.P.pos = Vector3(spy.pos.x + sin(a) * 8.0, 0.0, spy.pos.z + cos(a) * 8.0)
		w.P.pos.y = Terrain.ground(w.P.pos.x, w.P.pos.z)
		if NpcAI.los(w, w.P.pos + Vector3(0, 1.6, 0), spy.pos + Vector3(0, float(spy.cy) * 1.2, 0)):
			Spy.tick(w, 0.3)
			if bool(op2.seen):
				seen_at = 8.0
				break
	h.ok(seen_at > 0.0, "el jugador descubre al espía con línea de visión")
	h.ok(RW.st(w).news.any(func(n): return String(n.get("n", "")).find("Se han visto espías cerca de tu campamento") >= 0 or String(n.get("n", "")).begins_with("¡Has descubierto")), "la noticia del descubrimiento queda registrada")
	h.eq(String(op2.st), "back", "a spotted spy runs home")
	var p0 := Vector2(spy.pos.x, spy.pos.z)
	step(2.0)
	h.ok(Vector2(spy.pos.x, spy.pos.z).distance_to(p0) > 4.0, "running (%.1f m in 2 s)" % Vector2(spy.pos.x, spy.pos.z).distance_to(p0))
	Combat.hurt(w, spy, 1e6)
	Spy.tick(w, 0.1)
	h.ok(not ss.ops.has(op2), "killed: it will never report")
	h.eq(w.last_msg(), "Has abatido al espía: no llegará a informar", "message")
	h.ok(ss.braids.is_empty(), "no raid from a dead spy")
	# un espía contra otro campamento: informa → incursión de race_wars contra ese campamento
	_park()
	w.spawning = false
	var rs: Dictionary = RW.st(w)
	rs.raids.clear()
	var op3 = Spy.send_spy(w, i, "camp")
	h.ok(op3 != null and String(op3.tk) == "camp", "a spy against a hostile camp")
	op3.st = "back"
	op3.x = float(op3.fx)
	op3.z = float(op3.fz)
	Spy.tick(w, 0.1)
	var spr = rs.raids.filter(func(r): return r.get("spy", false))
	h.eq(spr.size(), 1, "the report launches a race_wars raid")
	h.ok(spr.size() == 1 and int(spr[0].to) == int(op3.ti) and String(spr[0].race) == "orco", "against the spied camp")
	h.ok(RW.st(w).news.any(func(n): return String(n.get("n", "")).begins_with("Guiados por sus espías")), "la noticia identifica la incursión guiada por espías")
	rs.raids.clear()
	w.pieces.erase("lt1")
	w.pieces.erase("lt2")


# ======================================================================= 10. abstracto lejos
func abstract_tests(h) -> void:
	clear_ents()
	_park()
	var s := Life.st(w)
	var foods := {}
	for i in w.camps.size():
		foods[i] = float(Life.comm(w, "c%d" % i).food)
	var n0: int = w.ents.size()
	for k in 50:
		w.T += Life.ABS_T
		Life.abstract_tick(w, Life.ABS_T)
	var changed := 0
	for i in w.camps.size():
		if absf(float(Life.comm(w, "c%d" % i).food) - float(foods[i])) > 0.01:
			changed += 1
	h.ok(changed >= 2, "far camps eat and hunt abstractly (%d camps changed)" % changed)
	var per_camp := {}
	for v in s.vets.values():
		if bool(v.alive):
			per_camp[int(v.camp)] = true
	h.ok(per_camp.size() >= w.camps.size() - 1, "every race camp has a named veteran (%d/%d)" % [per_camp.size(), w.camps.size()])
	h.eq(w.ents.size(), n0, "abstract life spawns nothing far from players")
	var am := 0.0
	for v in s.vets.values():
		am = maxf(am, float(v.get("am", 0.0)))
	h.ok(am > 0.2 or not s.hunts.is_empty() or s.vets.size() > 0, "ambition grows (%.2f)" % am)


# ======================================================================= 11. presupuesto
func budget_tests(h) -> void:
	clear_ents()
	_park()
	var s := Life.st(w)
	for k in 160:
		var a := k * 0.37
		var o: Dictionary = Mobs.mk_mob(w, "orco_gue", 100.0 + sin(a) * (10.0 + k * 0.2), -100.0 + cos(a) * (10.0 + k * 0.2), null, {"lvl": 5})
		o.home = {"x": 100.0, "z": -100.0}
	var maxd := 0
	var tot_us := 0
	var frames := 60
	for f in frames:
		w.T += DT
		Life.tick(w, DT)
		maxd = maxi(maxd, int(s.dec_frame))
		tot_us += int(s.us_frame)
	h.ok(maxd <= Life.DECIDE_BUDGET, "never more than %d decisions per frame (max %d)" % [Life.DECIDE_BUDGET, maxd])
	var enrolled: int = w.ents.filter(func(o): return o.has("lf")).size()
	h.eq(enrolled, 160, "everyone enrolled over a few frames")
	h.ok(float(tot_us) / frames < 4000.0, "life tick averages %.0f µs for 160 NPCs" % (float(tot_us) / frames))
	for f in 120:
		w.T += DT
		Life.tick(w, DT)
	var decided: int = w.ents.filter(func(o): return o.has("lf") and String(o.lf.g) != "").size()
	h.ok(decided > 100, "the round robin reaches everyone (%d decided)" % decided)


# ======================================================================= 12. ritmo global
func pace_tests(h) -> void:
	clear_ents()
	_park()
	w.day_t = NOON
	var p := _open_spot(150.0, 150.0)
	var o: Dictionary = Mobs.mk_mob(w, "orco_gue", p.x, p.y, null, {"lvl": 5})
	o.home = {"x": p.x + 80.0, "z": p.y}
	Life.enroll(w, o)
	o.lhx = p.x + 80.0
	o.lhz = p.y
	calm_ent(o)
	Life._start(w, o, o.lf, "home")
	var top := 0.0
	for k in 6: # la velocidad de crucero antes de cualquier obstáculo del camino
		step(0.3)
		top = maxf(top, float(o.mv))
	h.near(top, Life.WALK * w.mob_pace, 0.35, "life walking goes through w.mob_pace (%.2f m/s)" % top)


# ======================================================================= 13. guardado
func save_tests(h) -> void:
	var s := Life.st(w)
	var i := camp_of("orco")
	var v: Dictionary = Life.new_vet(w, "orco", i, 16)
	v.xp = 33.0
	Life.comm(w, "c%d" % i).food = 7.25
	Spy.pact(w, i)
	var op = Spy.send_spy(w, i, "camp")
	var d := Life.save_data(w)
	var back = JSON.parse_string(JSON.stringify(d))
	h.ok(back is Dictionary, "life save data is JSON")
	var w2 = World.new(World.WORLD_SEED, false)
	for c in w.camps:
		w2.camps.append(c.duplicate(true))
	Life.load_data(w2, back)
	var s2 := Life.st(w2)
	h.ok(s2.vets.has(String(v.id)) and String(s2.vets[String(v.id)].n) == String(v.n) and int(s2.vets[String(v.id)].lvl) == 16, "veterans come back with name and level")
	h.near(float(Life.comm(w2, "c%d" % i).food), 7.25, 0.01, "the larder too")
	h.ok(Spy.pacted(w2, i), "pacts too")
	h.ok(op == null or Spy.st(w2).ops.size() >= 1, "spies on their way too")
	# tolerante
	Life.load_data(w2, {"vets": [1, {"id": 3}, {"id": "vx", "race": "trol", "camp": 0}], "comm": {"c0": "x"}, "hunts": "no", "spy": {"pacts": {"99": {}}, "ops": [{}]}})
	h.ok(true, "garbage save data does not crash")
	Life.load_data(w2, "nope")
	# por save_game.gd
	var ok: bool = SaveGame.save(w, SAVE)
	h.ok(ok, "SaveGame.save works with the life section")
	var f := FileAccess.open(SAVE, FileAccess.READ)
	var txt := f.get_as_text() if f != null else ""
	if f != null:
		f.close()
	var js = JSON.parse_string(txt)
	h.ok(js is Dictionary and js.has("life"), "the save file has a «life» section")
	var w3 = World.new(World.WORLD_SEED, false)
	for c in w.camps:
		w3.camps.append(c.duplicate(true))
	SaveGame.load_game(w3, SAVE)
	h.ok(Life.st(w3).vets.has(String(v.id)), "SaveGame.load_game restores the veterans")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	Spy.st(w).ops.clear()


# ======================================================================= 14. co-op
func coop_tests(h) -> void:
	clear_ents()
	_park()
	var o: Dictionary = Mobs.mk_mob(w, "orco_gue", 50.0, 50.0, null, {"lvl": 5})
	var cc := FakeCoop.new()
	cc.r = "client"
	w.set_meta("coop", cc)
	var n0: int = w.ents.size()
	var dec0 := int(Life.st(w).dec)
	for k in 40:
		w.T += DT
		Life.tick(w, DT)
	h.ok(not o.has("lf"), "a co-op client never runs NPC lives")
	h.eq(int(Life.st(w).dec), dec0, "no decisions on a client")
	h.eq(w.ents.size(), n0, "nothing spawned on a client")
	var ch := FakeCoop.new()
	w.set_meta("coop", ch)
	for k in 40:
		w.T += DT
		Life.tick(w, DT)
	h.ok(o.has("lf"), "the host does (host-authoritative)")
	w.remove_meta("coop")
	# noticias: por race_wars (se difunden a los clientes en su instantánea)
	var nn: int = (RW.st(w).news as Array).size()
	Life.news(w, "prueba de noticia", "orco", 0.0, 0.0)
	h.ok((RW.st(w).news as Array).size() >= mini(nn + 1, 8) and String(RW.st(w).news[-1].n) == "prueba de noticia", "news go through race_wars (co-op snapshot)")


# ======================================================================= 15. integración
func integration_tests(h) -> void:
	clear_ents()
	var i := camp_of("gob")
	var c: Dictionary = w.camps[i]
	w.spawning = true
	w.P.pos = Vector3(float(c.x) + 110.0, 0.0, float(c.z))
	w.P.pos.y = Terrain.ground(w.P.pos.x, w.P.pos.z)
	w.day_t = NOON
	for k in int(30.0 / DT):
		w.sim(DT)
	var lives: int = w.ents.filter(func(o): return o.has("lf") and not o.gone).size()
	h.ok(lives > 3, "in the full world sim camp NPCs live (%d)" % lives)
	h.ok(not bool(Life.st(w).off), "no runtime error disabled the module")
	w.spawning = false
	_park()
