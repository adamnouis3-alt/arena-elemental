## Hill-town recruits (recruits.gd, not in the reference): the offer and the pay, the party cap, following in
## formation (smooth, no shoving), the orders (follow / wait / attack my target / home / call), fighting beside
## the player, levels and gear, guard and armour, saves (tolerant), death → back in town → re-hire, and co-op.
extends RefCounted

const World := preload("res://scripts/sim/world.gd")
const CivsGen := preload("res://scripts/world/civs_gen.gd")
const Landmarks := preload("res://scripts/world/landmarks.gd")
const RC := preload("res://scripts/sim/recruits.gd")
const RW := preload("res://scripts/sim/race_wars.gd")
const Mobs := preload("res://scripts/sim/mobs.gd")
const Pets := preload("res://scripts/sim/pets.gd")
const TF := preload("res://scripts/sim/town_folk.gd")
const SaveGame := preload("res://scripts/sim/save_game.gd")
const JS := preload("res://scripts/core/jsmath.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const DT := 1.0 / 30.0
const SAVE := "user://test_recruits_save.json"


class FakeCoop:
	extends RefCounted
	var r := "host"
	var id := "host"
	var w
	var sent: Array = []
	var to: Array = []
	var petdie: Array = []
	var welcomed := true
	var remotes := {}

	func role() -> String:
		return r

	func my_id() -> String:
		return id

	func send(m: Dictionary) -> void:
		sent.append(m)

	func bcast(m: Dictionary, _except: String = "") -> void:
		sent.append(m)

	func send_to(who: String, m: Dictionary) -> void:
		to.append([who, m])

	func send_bfx(_m: Dictionary) -> void:
		pass

	func send_petdie(owner: String, pid: String, kind: String) -> void:
		petdie.append([owner, pid, kind])

	func owner_of(o: Dictionary):
		if String(o.owner) == id:
			return {"pos": w.P.pos, "alive": true, "lvl": w.P.lvl, "pb": 0, "local": true}
		var q = remotes.get(String(o.owner))
		return {"pos": q, "alive": true, "lvl": 5, "pb": 0} if q != null else null

	func plist_remotes() -> Array:
		return []

	func tick(_dt: float) -> void:
		pass


var w
var L: Dictionary


func run(h) -> void:
	w = World.new(World.WORLD_SEED, true)
	CivsGen.generate(w)
	Landmarks.place(w)
	w.spawning = false
	w.generated = true
	L = TF.town(w)
	h.ok(not L.is_empty(), "the hill town exists")
	if L.is_empty():
		h.finished = true
		return
	hire_tests(h)
	follow_tests(h)
	order_tests(h)
	fight_tests(h)
	level_gear_tests(h)
	death_tests(h)
	save_tests(h)
	home_tests(h)
	coop_tests(h)
	guard_tests(h)
	h.finished = true


func _sim(n: int) -> void:
	for k in n:
		Mobs.update_mobs(w, DT, w.T)
		RC.tick(w, DT)
		w.T += DT


func _put(x: float, z: float, face: float = 0.0) -> void:
	w.P.pos = Vector3(x, w.ground_at(x, z, 200), z)
	w.P.face = face


func _clear_world() -> void:
	for o in w.ents.duplicate():
		if not o.gone:
			Mobs.remove_ent(w, o)
	w.ents = w.ents.filter(func(o): return not o.gone)


## A flat, dry, open patch (60 m of gentle ground to the north) near a goblin patrol route.
func _open_field() -> Vector2:
	var r: Array = RW.route(w, 0, 0)
	var c: Vector2 = r[2]
	var best := c
	var bs := INF
	for i in 21:
		for j in 21:
			var p := c + Vector2(i - 10, j - 10) * 6.0
			var y0 := Terrain.ground(p.x, p.y)
			if y0 < 0.5:
				continue
			var sc := 0.0
			for k in 13:
				for sx in [-6.0, 0.0, 6.0]:
					var q := p + Vector2(sx, k * 5.0)
					var y := Terrain.ground(q.x, q.y)
					sc += absf(y - y0) + (100.0 if y < 0.5 else 0.0)
			if sc < bs:
				bs = sc
				best = p
	return best


func _men() -> Array:
	return RC.my_ents(w)


func _near(o: Dictionary, d: float = 1.5) -> void:
	w.P.pos = Vector3(o.pos.x + d, o.pos.y, o.pos.z)
	_face_to(o)


func _face_to(o: Dictionary) -> void:
	w.P.face = atan2(o.pos.x - w.P.pos.x, o.pos.z - w.P.pos.z)


## Offer, pay, refusals (coins, cap), the cap growing with level and fame, prices.
func hire_tests(h) -> void:
	_put(float(L.x), float(L.z))
	var guards := TF.fill_guards(w, L)
	var folk := TF.fill(w, L)
	h.ok(guards.size() > 0, "hill guards at their posts")
	var g: Dictionary = guards[0]
	h.ok(RC.candidate(g), "a hill guard at his post can be hired")
	var vill = null
	for o in folk:
		if o.kind == "aldeano_colina" and RC.candidate(o):
			vill = o
			break
	h.ok(vill != null, "a fit villager can be hired")
	var aldeana = folk.filter(func(o): return o.kind != "aldeano_colina" and o.kind != "herrero_colina")
	h.ok(aldeana.is_empty() or not RC.candidate(aldeana[0]), "only fit men are offered the job")
	# in front of the guard
	_near(g, 2.0)
	var tg = RC.find_target(w)
	h.ok(tg is Dictionary and tg.o == g and String(tg.m) == "hire", "E target: the guard (hire)")
	h.ok(RC.t_label(w, tg).find("¿Te unes a mí?") >= 0, "prompt «¿Te unes a mí?» (%s)" % RC.t_label(w, tg))
	w.P.inv.moneda = 0
	w.P.lvl = 1
	RC.st(w).rep = 0.0
	h.eq(RC.cap(w), 2, "two men at level 1 with no fame")
	RC.use(w, tg)
	h.ok(RC.st(w).offer is Dictionary, "first E: he names his price")
	h.ok(RC.t_label(w, tg).find("Pagar") >= 0, "the prompt becomes «Pagar …»")
	var said: Array = RW.st(w).says
	h.ok(said.any(func(x): return String(x.id) == String(g.id)), "he answers with a speech line")
	RC.use(w, tg)
	h.eq(RC.st(w).list.size(), 0, "no coins: not hired")
	var p := RC.price(w, "guardia_colina")
	h.ok(p > 20, "a guard costs coins (%d)" % p)
	w.P.inv.moneda = 1000
	RC.use(w, tg)
	RC.use(w, tg)
	h.eq(RC.st(w).list.size(), 1, "hired")
	h.eq(int(w.P.inv.moneda), 1000 - p, "paid %d" % p)
	h.ok(g.tame and String(g.owner) == "host" and g.has("rec"), "the guard follows the player (pets ownership)")
	h.ok(not g.has("hill_guard") and not g.has("guard") and g.get("camp") == null, "no longer at his post")
	h.ok(String(g.id).begins_with("rc"), "roster id (%s)" % g.id)
	h.ok(String(g.rec.nm) != "", "he has a name (%s)" % g.rec.nm)
	h.eq(float(g.hp), float(g.max), "full health")
	h.ok(Pets.near_pet(w) != g, "recruits are not pets for H")
	# the second man: a villager
	_near(vill)
	tg = RC.find_target(w)
	h.ok(tg is Dictionary and tg.o == vill, "E target: the villager")
	RC.use(w, tg)
	RC.use(w, tg)
	h.eq(RC.active(w).size(), 2, "two men")
	h.ok(RC.price(w, "aldeano_colina") < p, "a villager is cheaper than a guard")
	# the cap
	var third = null
	for o in w.ents:
		if not o.gone and RC.candidate(o):
			third = o
			break
	h.ok(third != null, "a third candidate")
	_near(third)
	tg = RC.find_target(w)
	RC.use(w, tg)
	RC.use(w, tg)
	h.eq(RC.active(w).size(), 2, "cap reached: nobody else joins")
	h.ok(w.msgs.any(func(x): return String(x).find("Ya llevas") >= 0), "the cap is explained")
	RC.add_rep(w, 25.0)
	h.eq(RC.cap(w), 3, "fame in la colina: one more")
	w.P.lvl = 10
	h.eq(RC.cap(w), 5, "level 10: two more")
	w.P.lvl = 200
	RC.st(w).rep = 100.0
	h.eq(RC.cap(w), 8, "never more than 8")
	w.P.lvl = 1
	RC.st(w).rep = 0.0
	h.eq(RC.price(w, "guardia_colina", true), int(ceil(RC.price(w, "guardia_colina") / 2.0)), "re-hire at half the price")
	# your own man in front of you: give gear (only up close and facing him)
	_near(g)
	tg = RC.find_target(w)
	h.ok(tg is Dictionary and String(tg.m) == "own", "own man up close: gear prompt")
	w.P.face += PI
	tg = RC.find_target(w)
	h.ok(not (tg is Dictionary and tg.o == g), "a man behind you does not take the E")


## Formation following: the men keep their slots behind the player, move smoothly and never shove him.
func follow_tests(h) -> void:
	var f := _open_field()
	_put(f.x, f.y, 0.0)
	_sim(2) # far away: they catch up (teleport)
	var men := _men()
	h.eq(men.size(), 2, "two men in the world")
	for o in men:
		h.ok(JS.hypot(o.pos.x - w.P.pos.x, o.pos.z - w.P.pos.z) < 8.0, "%s comes to the player (%.1f m, %s)" % [o.rec.nm, JS.hypot(o.pos.x - w.P.pos.x, o.pos.z - w.P.pos.z), o.pos])
	h.ok(men[0].rec.slot != men[1].rec.slot, "each has his own slot")
	_sim(60)
	# walk north at 5 m/s for 8 s
	var maxd := 0.0
	var jerk := 0.0
	var shove := 0
	var lag := 0.0
	var nlag := 0
	var pv := {}
	for k in 240:
		var nz: float = w.P.pos.z + 5.0 * DT
		_put(w.P.pos.x, nz, 0.0)
		_sim(1)
		for o in men:
			var d := JS.hypot(o.pos.x - w.P.pos.x, o.pos.z - w.P.pos.z)
			if k > 45:
				maxd = maxf(maxd, d)
				lag += d
				nlag += 1
			if d < 0.7:
				shove += 1
			var v := Vector2(o.vx, o.vz)
			if pv.has(o.id) and k > 45:
				jerk = maxf(jerk, (v - pv[o.id]).length())
			pv[o.id] = v
	h.ok(maxd < 9.0, "they keep up while walking (max %.1f m)" % maxd)
	h.ok(lag / maxf(1, nlag) < 6.0, "mean distance %.1f m" % (lag / maxf(1, nlag)))
	h.ok(jerk < 1.6, "smooth: max change of velocity per step %.2f m/s" % jerk)
	h.eq(shove, 0, "never on top of the player")
	for o in men:
		h.ok(o.pos.z < w.P.pos.z, "%s walks behind the player" % o.rec.nm)
		h.ok(float(o.vz) > 3.0, "%s walks with him (%.1f m/s)" % [o.rec.nm, float(o.vz)])
	# the player stops: they stop in their slots and stand still
	_sim(120)
	for o in men:
		var d := JS.hypot(o.pos.x - w.P.pos.x, o.pos.z - w.P.pos.z)
		h.ok(d > 1.2 and d < 5.5, "%s stands in his slot (%.1f m)" % [o.rec.nm, d])
		h.ok(Vector2(o.vx, o.vz).length() < 0.4, "%s is standing still" % o.rec.nm)
	h.ok(JS.hypot(men[0].pos.x - men[1].pos.x, men[0].pos.z - men[1].pos.z) > 1.5, "side by side, not stacked")


## Wait / follow / attack my target.
func order_tests(h) -> void:
	var men := _men()
	h.ok(RC.key(w, KEY_O, Vector3(0, 0, 1)), "O opens the orders")
	h.ok(bool(RC.st(w).menu), "menu open")
	h.ok(not RC.key(w, KEY_9, Vector3(0, 0, 1)), "other keys pass through")
	h.ok(RC.key(w, KEY_2, Vector3(0, 0, 1)), "2: wait")
	h.ok(not bool(RC.st(w).menu), "the menu closes")
	h.ok(men.all(func(o): return String(o.rec.ord) == "esp"), "everybody waits")
	h.ok(w.msgs.any(func(x): return String(x).find("Esperamos aquí") >= 0), "they answer")
	var hold := {}
	for o in men:
		hold[o.id] = Vector2(float(o.rec.hx), float(o.rec.hz))
	h.ok((hold[men[0].id] as Vector2).distance_to(hold[men[1].id]) > 1.5, "each holds his own spot")
	var p0 := Vector2(w.P.pos.x, w.P.pos.z)
	for k in 180:
		_put(w.P.pos.x, w.P.pos.z + 6.0 * DT, 0.0)
		_sim(1)
	for o in men:
		var d: float = (hold[o.id] as Vector2).distance_to(Vector2(o.pos.x, o.pos.z))
		h.ok(d < 1.5, "%s holds position (%.2f m off) while the player walks away" % [o.rec.nm, d])
	h.ok(Vector2(w.P.pos.x, w.P.pos.z).distance_to(p0) > 15.0, "the player left")
	RC.key(w, KEY_O, Vector3.ZERO)
	RC.key(w, KEY_1, Vector3.ZERO)
	h.ok(men.all(func(o): return String(o.rec.ord) == "seg"), "1: follow")
	_sim(240) # ~18 m back at a hurried walk (they no longer sprint after you)
	for o in men:
		h.ok(JS.hypot(o.pos.x - w.P.pos.x, o.pos.z - w.P.pos.z) < 6.0, "%s is back at the player's side" % o.rec.nm)
	# attack my target: a wolf ahead
	var a := Vector2(w.P.pos.x, w.P.pos.z + 16.0)
	var wolf: Dictionary = Mobs.mk_mob(w, "lobo", a.x, a.y, null, {"lvl": 3, "rar": 0})
	wolf.pos = Vector3(a.x, w.ground_at(a.x, a.y, 200), a.y)
	wolf.angry = 0.0
	h.eq(RC.aim_target(w, Vector3(0, 0, 1)), wolf, "the wolf under the crosshair")
	var hp0: float = wolf.hp
	h.ok(RC.order(w, "atq", Vector3(0, 0, 1)), "3: attack my target")
	h.ok(men.all(func(o): return String(o.rec.tid) == String(wolf.id)), "they all go for it")
	var hit := false
	for k in 1200: # they walk up and duel it (duel_ai.gd)
		_sim(1)
		if wolf.gone or wolf.dead or float(wolf.hp) < hp0:
			hit = true
		if wolf.gone or wolf.dead:
			break
	h.ok(hit, "the wolf is attacked")
	for k in 1200: # they duel (duel_ai.gd): windups, pauses between exchanges
		if wolf.gone or wolf.dead:
			break
		_sim(1)
	_sim(60)
	h.ok(wolf.gone or wolf.dead, "the wolf falls")
	h.ok(men.all(func(o): return String(o.rec.ord) == "seg"), "target down: back to following")


## Goblins attack: the men fight beside the player with the duel AI (stances, guard), and win.
func fight_tests(h) -> void:
	var men := _men()
	w.P.lvl = 8 # the men level with the player
	_sim(1)
	for o in men:
		o.hp = o.max
	var gobs: Array = []
	for i in 3:
		var x: float = w.P.pos.x - 4.0 + 4.0 * i
		var z: float = w.P.pos.z + 12.0
		var g: Dictionary = Mobs.mk_mob(w, "gob_gue", x, z, null, {"lvl": 1, "rar": 0})
		g.pos = Vector3(x, w.ground_at(x, z, 200), z)
		gobs.append(g)
	var engaged := false
	var stance := false
	var guarded := false
	var php: float = w.P.hp
	# Duel timing follows the man's id. A cautious pair needs more than a minute to drop two
	# of these goblins, so keep going until two are down (the check below) or the cap.
	for k in 3000:
		w.P.hp = php # the player just stands there
		_sim(1)
		for o in men:
			if String(o.get("rwe", "")) != "":
				engaged = true
			if String(o.get("stance", "")) != "":
				stance = true
			if int(o.get("af", 0)) & 1:
				guarded = true
		var down := gobs.filter(func(g): return g.gone or g.dead).size()
		if down >= 2 and gobs.all(func(g): return g.gone or g.dead or float(g.hp) < float(g.max)):
			break
	h.ok(engaged, "the men engage the goblins")
	h.ok(stance, "duel AI stances")
	h.ok(guarded, "they raise their guard")
	h.ok(gobs.all(func(g): return g.gone or g.dead or float(g.hp) < float(g.max)), "every goblin was hit")
	h.ok(gobs.filter(func(g): return g.gone or g.dead).size() >= 2, "the goblins fall")
	h.ok(_men().size() >= 1, "at least one man stands (%d)" % _men().size())
	# a man who fell here is brought back for the rest of the tests
	for e in RC.st(w).list:
		if String(e.st) == "dead":
			e.st = "act"
	w.P.lvl = 1
	_sim(2)
	h.eq(_men().size(), 2, "two men for the next tests")
	h.ok(float(RC.st(w).rep) > 0, "kills earn fame in la colina (%.0f)" % float(RC.st(w).rep))


## Levels follow the player; gear from the inventory; guard and armour reduce damage.
func level_gear_tests(h) -> void:
	var men := _men()
	var o: Dictionary = men[0]
	var mx0: float = o.max
	w.P.lvl = 12
	_sim(1)
	h.eq(int(o.lvl), 12, "level follows the player")
	h.ok(float(o.max) > mx0, "more health (%d → %d)" % [int(mx0), int(o.max)])
	var dm0: float = o.dm
	w.P.inv["hacha"] = 1
	w.P.inv["armcuero"] = 1
	RC.give_gear(w, o)
	h.eq(String(o.rec.arma), "hacha", "he takes the axe")
	h.eq(int(w.P.inv.hacha), 0, "out of the inventory")
	h.eq(String(RC.entry(w, String(o.id)).arma), "hacha", "the roster remembers it")
	h.ok(float(o.dm) > dm0, "more damage (%.0f → %.0f)" % [dm0, float(o.dm)])
	RC.give_gear(w, o)
	h.eq(String(o.rec.arm), "armcuero", "then the armour")
	h.eq(int(w.P.inv.armcuero), 0, "armour out of the inventory")
	RC.give_gear(w, o)
	h.ok(w.msgs.any(func(x): return String(x).find("No tienes armas") >= 0), "nothing better to give")
	h.near(RC.mitigate(w, o, 100.0), 85.0, 0.01, "leather armour: 15% less")
	# he duels (duel_ai.gd): his guard up, facing the attacker, stops the blow before mitigate
	var a := {"x": o.pos.x, "z": o.pos.z + 2.0}
	var foe: Dictionary = Mobs.mk_mob(w, "gob_gue", a.x, a.z, null, {"lvl": 1, "rar": 0})
	foe.pos = Vector3(a.x, o.pos.y, a.z)
	o.rot_y = 0.0
	o.flee = 0.0
	var DuelAI = load("res://scripts/sim/duel_ai.gd")
	h.ok(DuelAI.owns(o), "an armed recruit duels")
	var gm: Dictionary = DuelAI.st(o)
	gm.ph = "" # a windup left over from the fight would chamber this blow instead of blocking it
	gm.g = true
	gm.gt = 1.0
	h.eq(String(DuelAI.receive(w, o, {"pos": foe.pos, "ty": "sl", "sd": 1.0, "dmg": 10.0}).res), "block", "a blow on his raised guard is blocked")
	gm.g = false
	Mobs.remove_ent(w, foe)
	var hp0: float = o.hp
	Pets.pet_hurt(w, o, 20.0)
	h.near(float(o.hp), hp0 - 17.0, 0.01, "pets.gd pet_hurt applies the armour")
	w.P.lvl = 1


## Death: back to the hall, waits RESPAWN_T, then he can be hired again at half price.
func death_tests(h) -> void:
	var men := _men()
	var o: Dictionary = men[1]
	var id := String(o.id)
	Pets.pet_hurt(w, o, 1e6)
	h.ok(o.gone, "he falls")
	var e = RC.entry(w, id)
	h.eq(String(e.st), "dead", "on the roster as fallen")
	h.ok(w.msgs.any(func(x): return String(x).find("ha caído") >= 0), "the player is told")
	h.eq(RC.active(w).size(), 1, "one man left")
	_sim(5)
	h.eq(w.find_ent(id), null, "a fallen man does not reappear")
	RC.tick(w, RC.RESPAWN_T + 1.0)
	h.eq(String(e.st), "paga", "back in the hall, waiting to be hired again")
	h.ok(w.msgs.any(func(x): return String(x).find("ha vuelto al Salón de la Colina") >= 0), "the player is told he is back")


## Save → load: the roster (names, levels, gear, states, fame) comes back; the men reappear by the player.
func save_tests(h) -> void:
	var o: Dictionary = _men()[0]
	var id := String(o.id)
	var nm := String(o.rec.nm)
	RC.st(w).rep = 12.0
	h.ok(SaveGame.save(w, SAVE), "saved")
	var raw = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	h.ok(raw is Dictionary and raw.get("rec") is Dictionary, "save has the rec section")
	var w2 = World.new(World.WORLD_SEED, true)
	CivsGen.generate(w2)
	Landmarks.place(w2)
	w2.spawning = false
	w2.generated = true
	h.ok(SaveGame.load_game(w2, SAVE), "loaded")
	var s2 := RC.st(w2)
	h.eq(s2.list.size(), 2, "both men on the roster")
	h.near(float(s2.rep), 12.0, 0.01, "fame")
	var e = RC.entry(w2, id)
	h.ok(e != null and String(e.nm) == nm and String(e.arma) == "hacha" and String(e.arm) == "armcuero", "name and gear")
	h.ok(RC.st(w2).list.any(func(x): return String(x.st) == "paga"), "the fallen one is still waiting in the hall")
	RC.tick(w2, DT)
	var o2 = w2.find_ent(id)
	h.ok(o2 != null and o2.tame and o2.has("rec") and String(o2.owner) == "host", "he reappears next to the player")
	h.ok(o2 != null and JS.hypot(o2.pos.x - w2.P.pos.x, o2.pos.z - w2.P.pos.z) < 10.0, "close to the player")
	h.ok(o2 != null and String(o2.rec.arma) == "hacha", "with his axe")
	# tolerant loading
	RC.load_data(w2, {"list": [{"id": 5}, {"id": "x", "kind": "dragon"}, {"id": "y", "kind": "aldeano_colina", "st": "??", "lvl": "x", "arma": "espada_rara", "arm": 3}, "junk"], "rep": NAN})
	h.eq(RC.st(w2).list.size(), 1, "junk entries skipped")
	var y: Dictionary = RC.st(w2).list[0]
	h.ok(String(y.st) == "act" and int(y.lvl) == 1 and String(y.arma) == "" and String(y.arm) == "", "bad fields reset")
	h.eq(float(RC.st(w2).rep), 0.0, "NaN fame reset")
	RC.load_data(w2, "nonsense")
	h.eq(RC.st(w2).list.size(), 1, "a non-dictionary section is ignored")
	# a save without the section still loads (old saves)
	var d: Dictionary = raw
	d.erase("rec")
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	var w3 = World.new(World.WORLD_SEED, true)
	h.ok(SaveGame.load_game(w3, SAVE), "an old save without recruits loads")
	h.eq(RC.st(w3).list.size(), 0, "no recruits")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))


## Home: far from town they are home at once; waiting men stand in the town; E or 5 calls them back.
func home_tests(h) -> void:
	var o: Dictionary = _men()[0]
	var id := String(o.id)
	h.ok(JS.hypot(w.P.pos.x - float(L.x), w.P.pos.z - float(L.z)) > 140.0, "the player is far from town")
	# The fight only requires two of the three goblins down. "casa" still engages whoever is
	# left in reach, so drop that leftover before checking the walk home.
	for e in w.ents.duplicate():
		if not e.gone and not e.dead and not e.tame and e.kind == "gob_gue":
			Mobs.remove_ent(w, e)
	o.rwe = ""
	o.rec.tid = ""
	o.rec.nof = 0.0
	RC.order(w, "casa")
	var d0 := JS.hypot(o.pos.x - w.P.pos.x, o.pos.z - w.P.pos.z)
	var L2 := Vector2(float(L.x), float(L.z))
	var t0 := L2.distance_to(Vector2(o.pos.x, o.pos.z))
	_sim(150)
	h.ok(not o.gone and L2.distance_to(Vector2(o.pos.x, o.pos.z)) < t0 - 8.0, "he walks off towards la colina")
	h.ok(JS.hypot(o.pos.x - w.P.pos.x, o.pos.z - w.P.pos.z) > d0 + 5.0, "leaving the player")
	var away := Vector2(w.P.pos.x, w.P.pos.z) + (Vector2(w.P.pos.x, w.P.pos.z) - L2).normalized() * 150.0
	away = away.clamp(Vector2(-Terrain.HALF + 20, -Terrain.HALF + 20), Vector2(Terrain.HALF - 20, Terrain.HALF - 20))
	_put(away.x, away.y)
	_sim(2)
	h.ok(o.gone, "out of sight he is home at once")
	h.eq(String(RC.entry(w, id).st), "casa", "the roster says he is home")
	RC.call_waiting(w)
	h.ok(w.msgs.any(func(x): return String(x).find("Tienes que estar en el Salón de la Colina") >= 0), "5 only works in town")
	_put(float(L.x), float(L.z))
	_sim(2)
	var waiting = w.find_ent(id)
	h.ok(waiting != null and waiting.has("recw") and waiting.get("folk", false) and not waiting.tame, "he waits in the streets")
	var dead_one = null
	for e in RC.st(w).list:
		if String(e.st) == "paga":
			dead_one = e
	h.ok(dead_one != null and w.find_ent(String(dead_one.id)) != null, "the fallen one is in town too")
	# E on the waiting man: back in service for free
	_near(waiting)
	var tg = RC.find_target(w)
	h.ok(tg is Dictionary and String(tg.m) == "wait", "E target: your man waiting")
	var c0: int = w.P.inv.moneda
	RC.use(w, tg)
	h.ok(waiting.tame and String(RC.entry(w, id).st) == "act", "back in service")
	h.eq(int(w.P.inv.moneda), c0, "for free")
	# 5: the fallen one, at half price
	c0 = w.P.inv.moneda
	RC.call_waiting(w)
	h.eq(String(dead_one.st), "act", "5 calls the one waiting to be paid")
	h.eq(int(w.P.inv.moneda), c0 - RC.price(w, String(dead_one.kind), true), "re-hired at half price")
	_sim(2)
	h.eq(_men().size(), 2, "two men again")


## Co-op: the host runs a client's men (hire/order/gear requests), a client asks and gets refunds; deaths go
## to the owner.
func coop_tests(h) -> void:
	var ch := FakeCoop.new()
	ch.w = w
	w.set_meta("coop", ch)
	var cand = null
	for o in w.ents:
		if not o.gone and RC.candidate(o):
			cand = o
			break
	if cand == null:
		cand = TF.fill_guards(w, L)[0] if not TF.fill_guards(w, L).is_empty() else null
	h.ok(cand != null, "a candidate in town")
	ch.remotes["c1"] = Vector3(cand.pos.x + 3, cand.pos.y, cand.pos.z)
	var e := {"id": "rc1_c1", "kind": String(cand.kind), "nm": "Nuño", "lvl": 5}
	var P := load("res://scripts/net/protocol.gd")
	var m: Dictionary = P.unpack(P.pack({"t": "rec", "op": "hire", "id": String(cand.id), "e": e}))
	RC.on_msg(w, m, "c1", ch)
	h.ok(cand.tame and String(cand.owner) == "c1" and String(cand.id) == "rc1_c1", "the host enlists the client's man")
	h.eq(RC.entry(w, "rc1_c1"), null, "not on the host's own roster")
	h.ok(not RC.is_mine(w, cand), "not the host's man")
	var r = RW.ai(w, cand, DT, w.T, false)
	h.ok(r is Array and r.size() >= 5, "AI runs for a remote owner")
	RC.on_msg(w, {"t": "rec", "op": "ord", "ord": "esp", "x": cand.pos.x, "z": cand.pos.z, "f": 0.0}, "c1", ch)
	h.eq(String(cand.rec.ord), "esp", "the client's order")
	h.ok(_men().all(func(o): return String(o.rec.ord) != "esp"), "the host's men are not affected")
	RC.on_msg(w, {"t": "rec", "op": "gear", "id": "rc1_c1", "arma": "espada", "arm": "armhierro"}, "c1", ch)
	h.ok(String(cand.rec.arma) == "espada" and String(cand.rec.arm) == "armhierro", "gear given by the client")
	RC.on_msg(w, {"t": "rec", "op": "gear", "id": "rc1_c1", "arma": "vacio", "arm": ""}, "c9", ch)
	h.eq(String(cand.rec.arma), "espada", "nobody else can change it")
	RC.on_msg(w, {"t": "rec", "op": "hire", "id": "nobody", "e": {"id": "rc2_c1"}}, "c1", ch)
	h.ok(ch.to.any(func(x): return x[0] == "c1" and String(x[1].op) == "fail"), "a failed hire is reported back")
	Pets.pet_hurt(w, cand, 1e6)
	h.ok(ch.petdie.any(func(x): return x[0] == "c1" and x[1] == "rc1_c1"), "his death goes to his owner")
	# owner gone from the game: his men leave
	ch.remotes["c2"] = w.P.pos
	var spw: Array = []
	RC.on_msg(w, {"t": "rec", "op": "spawn", "list": [{"id": "rc5_c2", "kind": "aldeano_colina", "nm": "Íñigo", "lvl": 3}], "x": w.P.pos.x, "y": w.P.pos.y, "z": w.P.pos.z}, "c2", ch)
	var o5 = w.find_ent("rc5_c2")
	h.ok(o5 != null and String(o5.owner) == "c2", "a client's men are spawned by the host")
	ch.remotes.erase("c2")
	RW.ai(w, o5, DT, w.T, false)
	h.ok(o5.gone, "owner left: the man leaves")
	# the client side
	var wc = World.new(World.WORLD_SEED, false)
	var cc := FakeCoop.new()
	cc.w = wc
	cc.r = "client"
	cc.id = "c1"
	wc.set_meta("coop", cc)
	wc.P.inv.moneda = 500
	var fake := {"id": "e77", "kind": "aldeano_colina", "pos": wc.P.pos}
	var ce: Dictionary = RC.hire(wc, fake, 30)
	h.eq(int(wc.P.inv.moneda), 470, "the client pays")
	h.ok(cc.sent.any(func(x): return String(x.get("op", "")) == "hire" and String(x.id) == "e77"), "and asks the host")
	RC.on_msg(wc, {"t": "rec", "op": "fail", "id": String(ce.id)}, "host", cc)
	h.eq(RC.st(wc).list.size(), 0, "refused by the host: off the roster")
	h.eq(int(wc.P.inv.moneda), 500, "money back")
	RC.st(wc).list.append({"id": "rcx", "kind": "guardia_colina", "nm": "Sancho", "lvl": 2, "st": "act", "rt": 0.0, "arma": "", "arm": ""})
	RC.tick(wc, DT)
	h.ok(cc.sent.any(func(x): return String(x.get("op", "")) == "spawn"), "a client asks the host to spawn his missing men")
	cc.sent.clear()
	RC.order(wc, "esp")
	h.ok(cc.sent.any(func(x): return String(x.get("op", "")) == "ord" and String(x.ord) == "esp"), "orders go to the host")
	RC.on_msg(wc, {"t": "rec", "op": "home", "id": "rcx"}, "host", cc)
	h.eq(String(RC.entry(wc, "rcx").st), "casa", "the host tells him his man is home")
	w.remove_meta("coop")


## A broken tick cannot take the world down: the module switches itself off.
func guard_tests(h) -> void:
	var s := RC.st(w)
	s.busy = true
	for i in RC.MAX_FAIL:
		RC.safe_tick(w, DT)
		s.busy = true
	h.ok(bool(s.off), "disabled after repeated failures")
	s.busy = false
	s.off = false
	s.fail = 0
	RC.safe_tick(w, DT)
	h.ok(not bool(s.busy), "a normal tick clears the flag")
