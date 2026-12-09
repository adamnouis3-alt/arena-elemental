## Knockout, drag and prison (not in the reference; user request). Host-authoritative; pure data.
##
## Knockout: an armed melee humanoid (npc_ai.gd is_melee) whose blow would leave a player or a pet below
##   KO_HP of its max hp may knock it out instead (KO_P, + KO_P_AGR when its side outnumbers you; never
##   through a raised guard of the local player), but only if its faction has a home within HOME_R: its camp
##   (goblin camps and race settlements), the race's nearest settlement for wild orc bands, the Torre Oscura's
##   courtyard for its guardians. Humanoids also hunt wild animals (HUNT_KINDS within HUNT_R, HUNT_P per
##   decision while idle): they wear them down and knock them out below HUNT_KO_HP (never killing them).
##   Sneak takedowns (duel.gd player_strike) knock humanoids out with no captor (they just sleep KO_T_TAKEDOWN s).
## Sleeping (rec.st "ko"): no action, not a target (world.gd plist / coop plist_remotes, mobs skip it),
##   wakes after KO_T s or when freed. The player sees "Inconsciente…" (hud.gd) and lies down.
## Drag ("drag"): the captor (o.carry) walks home at DRAG_SPD × its speed, the sleeper DRAG_BACK m behind it.
##   The route is the camp grid's distance field (nav_grid.gd, budgeted A* from the door) so a palisade is
##   walked around instead of pushed. The home camp's gate stays open for that faction while anyone is
##   carrying (camps.gd camp_vis) and shuts again when the drag ends.
##   If the captor dies, is staggered (duel.gd stun) or drags longer than DRAG_MAX s the sleeper drops there
##   (still asleep at least DROP_KO s); a same-faction armed ally within PICKUP_R picks a dropped sleeper up.
## Prison ("jail"): on arrival the captive is put in a cell (cell_for: a ring of CELL_POSTS colliders of radius
##   CELL_R by the camp, DOOR_POSTS of them are the door, off when open). The player wakes inside. Ways out:
##   hold E (w.input.use) at the door ESC_T s (noisy: raises the camp alarm ESC_ALARM and alerts mobs within
##   ESC_NOISE_R), someone outside holds E RESCUE_T s, the jailer (the captor) dies or leaves, or after JAIL_T s
##   ("Encuentras un hueco…"). Caged pets also leave after JAIL_T; caged wild animals stay until freed and are
##   then grateful (o.grat: pets.gd tames them at any hp with half the food).
##   A humanoid mob dragged to a camp (not the player, not a wild animal, not a conquest slave) is not
##   left in the cell: captive_econ.gd enlists them as a worker, and anyone chained behind them too.
## Save/load: captivity is not saved (nor are cells): a loaded game puts you free where you were saved.
## Co-op: protocol.gd ents carries "cp" (captive players: id → [st, x, y, z]) and "cl" (cells: [x, y, z, open,
##   door angle]); mobs carry AF_SLEEP in ent_row af. A client forcing a door sends {t:"cap", a:"open", i}.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Coop := preload("res://scripts/net/coop.gd")
const NpcAI := preload("res://scripts/sim/npc_ai.gd")
const Nav := preload("res://scripts/sim/nav_grid.gd")

const KO_HP := 0.15
const KO_P := 0.45
const KO_P_AGR := 0.3
const KO_T := 25.0
const KO_T_TAKEDOWN := 40.0
const DROP_KO := 4.0
const HOME_R := 350.0
const DRAG_SPD := 0.6
const DRAG_BACK := 1.3
const DRAG_MAX := 120.0
const SHOULDER_KINDS := ["orco", "orco_jefe"] # orc_rig.gd: these carry a knocked-out player across the shoulders (clip carry)
const SHOULDER_Y := 0.85 # m above the captor's feet (× vscale) for the lying player's root: its back on the orc's upper back
const SHOULDER_BACK := 0.08 # m behind the captor's centre: just behind its neck
const DRAG_AHEAD := 0.85 # m probed ahead so a drag doesn't step into a post while the grid is still building
const PICKUP_R := 10.0
const CELL_R := 1.8
const CELL_POSTS := 12
const DOOR_POSTS := 2
const POST_R := 0.4
const ARRIVE_R := 2.6
const JAIL_T := 120.0
const ESC_T := 6.0
const RESCUE_T := 2.0
const DOOR_USE_R := 1.9
const ESC_ALARM := 35.0
const ESC_NOISE_R := 16.0
const REOPEN_T := 12.0
const HUNT_KINDS := ["lobo", "jabali", "ciervo", "oso"]
const HUNT_R := 16.0
const HUNT_P := 0.08
const HUNT_KO_HP := 0.3
const HUNT_GIVEUP := 30.0
const MSG_KO := "Te han dejado inconsciente…"
const MSG_JAIL := "Despiertas encerrado en una celda. Mantén E junto a la puerta para forzarla"


static func captives(w) -> Array:
	if not w.has_meta("captives"):
		w.set_meta("captives", [])
	return w.get_meta("captives")


static func cells(w) -> Array:
	if not w.has_meta("cells"):
		w.set_meta("cells", [])
	return w.get_meta("cells")


static func rec_of(w, id: String):
	for r in captives(w):
		if String(r.id) == id:
			return r
	return null


## A player id (remote) currently held (ko / drag / jail).
static func is_held(w, id: String) -> bool:
	return rec_of(w, id) != null


static func _mob_rec(w, r: Dictionary):
	return w.find_ent(String(r.id)) if String(r.type) == "m" else null


# ======================================================================= knockout
## Wraps a creature's melee blow (mobs.gd generic branch, goblin_ai.gd _melee): returns "ko" if the blow
## knocked the target out instead, else Combat.hit_target's result.
static func mob_strike(w, o: Dictionary, tgt: Dictionary, d: float, nx: float, nz: float) -> String:
	if int(o.get("parts", 0)) & 2: # no weapon arm (dismember.gd): the swing lands nothing
		return ""
	if tgt.has("pos") and not load("res://scripts/sim/reach.gd").vertical_ok(o, tgt): # out of vertical reach (a flyer overhead)
		return ""
	if try_knockout(w, o, tgt, d):
		return "ko"
	return load("res://scripts/sim/combat.gd").hit_target(w, tgt, d, nx, nz)


static func try_knockout(w, o: Dictionary, q: Dictionary, d: float) -> bool:
	if not Coop.auth(w) or not NpcAI.drives(o) or not NpcAI.is_melee(o.kind) or o.get("carry") != null:
		return false
	var hp := 0.0
	var mx := 1.0
	var id := ""
	var type := ""
	if q.has("pet"):
		var e: Dictionary = q.pet
		hp = float(e.hp)
		mx = float(e.max)
		id = String(e.id)
		type = "m"
	elif q.get("local", false):
		var P = w.P
		if P.grd or P.dead > 0 or P.adm.god or String(P.cap) != "":
			return false
		hp = P.hp
		mx = P.mhp()
		id = "me"
		type = "p"
	else:
		var cn = Coop.of(w)
		var r = cn.remotes.get(q.id) if cn != null else null
		if r == null:
			return false
		hp = float(r.get("hp", 100.0))
		mx = maxf(100.0, hp)
		id = String(q.id)
		type = "r"
	if hp - d > mx * KO_HP or is_held(w, id):
		return false
	var p := KO_P + (KO_P_AGR if String(o.get("stance", "")) == "agr" else 0.0)
	if NpcAI.hrand(o, 9000 + int(o.get("ai_n", 0))) >= p:
		return false
	var home = home_for(w, o)
	if home == null:
		return false
	knock_out(w, type, id, o, home, KO_T)
	return true


## Puts a captive to sleep; with a captor, the captor starts dragging it home.
static func knock_out(w, type: String, id: String, captor, home, ko_t: float) -> Dictionary:
	var r := {"id": id, "type": type, "st": "ko", "ko": ko_t, "captor": "", "home": home, "drag_t": 0.0, "jt": 0.0,
		"cell": -1, "pos": Vector3.ZERO}
	captives(w).append(r)
	if type == "p":
		var P = w.P
		P.cap = "ko"
		P.atk = null
		P.chan = null
		load("res://scripts/sim/duel.gd").reset_player(P)
		P.vel = Vector3.ZERO
		if P.mount != null:
			load("res://scripts/sim/pets.gd").dismount(w)
		P.fly = false
		r.pos = P.pos
		w.msg(MSG_KO)
		w.fx({"k": "shake", "a": 0.6})
	elif type == "r":
		var cn = Coop.of(w)
		var rr = cn.remotes.get(id) if cn != null else null
		r.pos = rr.pos if rr != null else Vector3.ZERO
	else:
		var e = w.find_ent(id)
		if e != null:
			e.cap = "ko"
			e.af = int(e.get("af", 0)) | NpcAI.AF_SLEEP
			e.vx = 0.0
			e.vz = 0.0
			e.carry = null
			r.pos = e.pos
	var c := Vector3(r.pos.x, r.pos.y + 1.2, r.pos.z)
	w.fx({"k": "floater", "p": c, "n": "¡Inconsciente!", "e": ""})
	w.fx({"k": "stun", "p": c})
	if captor != null and home != null:
		_take(r, captor)
		if type == "p":
			w.P.cap = "drag"
	return r


static func _take(r: Dictionary, captor: Dictionary) -> void:
	r.captor = String(captor.id)
	r.st = "drag"
	captor.carry = r.id
	captor.cshl = (String(r.type) == "p" or String(r.type) == "r") and SHOULDER_KINDS.has(String(captor.kind))
	captor.press = false


## Where a mob's faction keeps prisoners: {key, x, z, camp} or null.
static func home_for(w, o: Dictionary):
	var fac := NpcAI.faction(o.kind)
	if fac == "":
		return null
	if fac == "torre":
		var TG = load("res://scripts/sim/tower_guard.gd")
		var L: Dictionary = TG.tower(w)
		if L.is_empty():
			return null
		if not L.has("keep"):
			return null
		var p: Vector3 = TG.prison(L) # the courtyard (the keep is solid)
		if JS.hypot(p.x - o.pos.x, p.z - o.pos.z) > HOME_R:
			return null
		return {"key": "torre", "x": p.x, "z": p.z, "y": p.y, "camp": -1}
	var best = null
	var bd := HOME_R
	for c in w.camps:
		var cf := String(c.get("civ", ""))
		if (cf if cf != "" else "gob") != fac:
			continue
		if o.get("camp") != null and int(o.camp) == int(c.i):
			best = c
			break
		var dd := JS.hypot(float(c.x) - o.pos.x, float(c.z) - o.pos.z)
		if dd < bd:
			bd = dd
			best = c
	if best == null:
		return null
	return {"key": "c%d" % int(best.i), "x": float(best.x), "z": float(best.z), "camp": int(best.i)}


# ======================================================================= cells
## The cell of a home (built on first use: CELL_POSTS colliders, DOOR_POSTS of them the door).
static func cell_for(w, home: Dictionary) -> Dictionary:
	for c in cells(w):
		if String(c.key) == String(home.key):
			return c
	var cx: float = home.x
	var cz: float = home.z
	var door_a := 0.0
	var camp: int = int(home.get("camp", -1))
	if camp >= 0 and camp < w.camps.size():
		var C: Dictionary = w.camps[camp]
		var R: float = float(C.get("R", 20.0))
		var ga: float = float(C.get("ga", 0.0)) + PI
		var found := false
		for i in 24:
			var a := ga + (i / 2) * 0.45 * (1 if i % 2 == 0 else -1)
			for rr in [0.45, 0.3, 0.6]:
				var x: float = float(C.x) + sin(a) * R * rr
				var z: float = float(C.z) + cos(a) * R * rr
				if not w.cols.blocked(x, z, CELL_R + 0.7):
					cx = x
					cz = z
					found = true
					break
			if found:
				break
		if not found:
			cx = float(C.x) + sin(ga) * R * 0.45
			cz = float(C.z) + cos(ga) * R * 0.45
		door_a = atan2(float(C.x) - cx, float(C.z) - cz)
	var y: float = w.ground_at(cx, cz, float(home.get("y", Terrain.ground(cx, cz))) + 0.5)
	return make_cell(w, String(home.key), cx, y, cz, door_a, camp)


static func make_cell(w, key: String, x: float, y: float, z: float, door_a: float, camp: int = -1) -> Dictionary:
	var c := {"i": cells(w).size(), "key": key, "x": x, "y": y, "z": z, "da": door_a, "camp": camp, "cols": [], "door": [],
		"open": false, "open_t": 0.0, "occ": "", "jailer": ""}
	for k in CELL_POSTS:
		var a := door_a + (k - (DOOR_POSTS - 1) * 0.5) * TAU / CELL_POSTS
		var col: Dictionary = w.cols.add_col_h(x + sin(a) * CELL_R, z + cos(a) * CELL_R, POST_R, 3.2, y) # cell bars (collision.gd heights)
		c.cols.append(col)
		if k < DOOR_POSTS:
			c.door.append(col)
	cells(w).append(c)
	return c


static func door_pos(c: Dictionary) -> Vector2:
	return Vector2(float(c.x) + sin(float(c.da)) * CELL_R, float(c.z) + cos(float(c.da)) * CELL_R)


static func set_open(c: Dictionary, open: bool) -> void:
	c.open = open
	for col in c.door:
		col.off = open


## Opens a cell and frees whoever is inside.
static func open_cell(w, c: Dictionary, why: String = "") -> void:
	set_open(c, true)
	c.open_t = REOPEN_T
	var occ := String(c.occ)
	c.occ = ""
	c.jailer = ""
	if occ != "":
		var r = rec_of(w, occ)
		if r != null:
			free_rec(w, r, why)


## The captor carrying the player at `pos` across its shoulders, or null (co-op clients: the replicated AF_SHOULDER bit).
static func shoulder_of(w, pos: Vector3):
	for e in w.ents:
		if (int(e.get("af", 0)) & NpcAI.AF_SHOULDER) != 0 and absf(e.pos.x - pos.x) < 1.0 and absf(e.pos.z - pos.z) < 1.0:
			return e
	return null


## Ends a captivity (wake up / escape / rescue).
static func free_rec(w, r: Dictionary, why: String = "") -> void:
	captives(w).erase(r)
	var cap = w.find_ent(String(r.captor)) if String(r.captor) != "" else null
	if cap != null and cap.get("carry") == r.id:
		cap.carry = null
	if String(r.type) == "p":
		var P = w.P
		P.cap = ""
		P.esc_t = 0.0
		if why != "":
			w.msg(why)
	elif String(r.type) == "m":
		var e = w.find_ent(String(r.id))
		if e != null:
			e.cap = ""
			e.af = int(e.get("af", 0)) & ~NpcAI.AF_SLEEP
			if not e.tame and String(r.st) == "jail" and not NpcAI.is_humanoid(e.kind):
				e.grat = true
				e.angry = 0.0
			elif String(e.get("bond", "")) == "peon": # a worker set free stays a worker
				e.angry = 0.0
				e.aw = 0.0
				e.aws = 0
			elif NpcAI.is_humanoid(e.kind): # a knocked-out humanoid wakes up alarmed
				e.aw = NpcAI.ALERT
				e.aws = 2
				e.angry = maxf(float(e.angry), 10.0)


# ======================================================================= per frame (host)
static func tick(w, dt: float) -> void:
	for c in cells(w):
		if c.open and String(c.occ) == "":
			c.open_t = float(c.open_t) - dt
			if c.open_t <= 0:
				set_open(c, false)
	if not Coop.auth(w):
		return
	for r in captives(w).duplicate():
		_tick_rec(w, r, dt)


static func _tick_rec(w, r: Dictionary, dt: float) -> void:
	var type := String(r.type)
	var e = _mob_rec(w, r)
	if type == "m" and (e == null or e.gone or e.dead):
		_release_cell_of(w, r)
		captives(w).erase(r)
		return
	if type == "p" and w.P.dead > 0:
		_release_cell_of(w, r)
		free_rec(w, r)
		return
	if type == "r":
		var cn = Coop.of(w)
		if cn == null or not cn.remotes.has(String(r.id)):
			_release_cell_of(w, r)
			captives(w).erase(r)
			return
	if type == "p":
		w.P.cap = String(r.st)
	match String(r.st):
		"ko":
			r.ko = float(r.ko) - dt
			if r.home != null and float(r.ko) > 1.0:
				var carrier = _pickup(w, r)
				if carrier != null:
					_take(r, carrier)
					return
			if float(r.ko) <= 0:
				free_rec(w, r, "Despiertas aturdido")
		"drag":
			var cap = w.find_ent(String(r.captor))
			var D = load("res://scripts/sim/duel.gd")
			r.drag_t = float(r.drag_t) + dt
			if cap == null or cap.gone or cap.dead or D.is_stunned(cap) or float(r.drag_t) > DRAG_MAX or String(cap.get("cap", "")) != "":
				drop(w, r)
				return
			var f: float = float(cap.rot_y)
			if bool(cap.get("cshl", false)): # a player rides across the orc's shoulders
				var vs := float(cap.get("vscale", 1.0))
				_place(w, r, Vector3(cap.pos.x - sin(f) * SHOULDER_BACK * vs, cap.pos.y + SHOULDER_Y * vs, cap.pos.z - cos(f) * SHOULDER_BACK * vs))
			else:
				var x: float = cap.pos.x - sin(f) * DRAG_BACK
				var z: float = cap.pos.z - cos(f) * DRAG_BACK
				_place(w, r, Vector3(x, w.ground_at(x, z, cap.pos.y + 0.5), z))
			var cell := cell_for(w, r.home)
			if JS.hypot(cap.pos.x - float(cell.x), cap.pos.z - float(cell.z)) < ARRIVE_R + CELL_R:
				jail(w, r, cell)
		"line":
			load("res://scripts/sim/captive_econ.gd").step_link(w, r, dt)
		"jail":
			r.jt = float(r.jt) - dt
			var cell2 = cells(w)[int(r.cell)] if int(r.cell) >= 0 and int(r.cell) < cells(w).size() else null
			if cell2 == null:
				free_rec(w, r)
				return
			if String(cell2.jailer) != "":
				var j = w.find_ent(String(cell2.jailer))
				if j == null or j.gone or j.dead:
					open_cell(w, cell2, "El carcelero ha caído: la celda se abre")
					return
			if float(r.jt) <= 0:
				open_cell(w, cell2, "Encuentras un hueco entre los barrotes y escapas")
				return
			if type == "m" and e != null:
				_keep_in(w, e, cell2)


static func _release_cell_of(w, r: Dictionary) -> void:
	if int(r.cell) >= 0 and int(r.cell) < cells(w).size():
		var c: Dictionary = cells(w)[int(r.cell)]
		if String(c.occ) == String(r.id):
			c.occ = ""
			c.jailer = ""
			set_open(c, true)
			c.open_t = REOPEN_T
	var cap = w.find_ent(String(r.captor)) if String(r.captor) != "" else null
	if cap != null and cap.get("carry") == r.id:
		cap.carry = null


static func _pickup(w, r: Dictionary):
	if bool(r.get("line", false)): # a chained follower is not a second drag
		return null
	var p: Vector3 = r.pos
	var fac := ""
	var home: Dictionary = r.home
	for e in w.ents:
		if e.gone or e.dead or e.tame or e.get("carry") != null or not NpcAI.drives(e) or not NpcAI.is_melee(e.kind):
			continue
		if String(e.get("cap", "")) != "" or (int(e.get("parts", 0)) & 2):
			continue
		if String(r.type) == "m" and String(r.id) == String(e.id):
			continue
		var h = home_for(w, e)
		if h == null or String(h.key) != String(home.key):
			continue
		if JS.hypot(e.pos.x - p.x, e.pos.z - p.z) < PICKUP_R:
			return e
	return null


## The captor lets go: the sleeper stays where it is (asleep at least DROP_KO s).
static func drop(w, r: Dictionary) -> void:
	var cap = w.find_ent(String(r.captor)) if String(r.captor) != "" else null
	if cap != null and cap.get("carry") == r.id:
		cap.carry = null
	r.captor = ""
	r.st = "ko"
	r.ko = maxf(float(r.ko), DROP_KO)
	var p0 = r.get("pos")
	if p0 is Vector3: # off the shoulders: down to the ground
		_place(w, r, Vector3(p0.x, w.ground_at(p0.x, p0.z, p0.y + 0.5), p0.z))
	if float(r.drag_t) > DRAG_MAX:
		r.home = null # gave up: wakes where it lies


static func _place(w, r: Dictionary, p: Vector3) -> void:
	r.pos = p
	match String(r.type):
		"p":
			w.P.pos = p
			w.P.vel = Vector3.ZERO
		"m":
			var e = w.find_ent(String(r.id))
			if e != null:
				e.pos = p
				e.vx = 0.0
				e.vz = 0.0
				e.kx = 0.0
				e.kz = 0.0


static func jail(w, r: Dictionary, cell: Dictionary) -> void:
	var cap = w.find_ent(String(r.captor)) if String(r.captor) != "" else null
	if String(cell.occ) != "" and String(cell.occ) != String(r.id):
		var other = rec_of(w, String(cell.occ))
		if other != null: # one prisoner per cell: the old one is let go
			free_rec(w, other)
	set_open(cell, false)
	cell.occ = r.id
	cell.jailer = r.captor
	r.cell = int(cell.i)
	r.st = "jail"
	var ce = w.find_ent(String(r.id)) if String(r.type) == "m" else null
	var wild_animal: bool = ce != null and not ce.tame
	r.jt = 1e9 if wild_animal else JAIL_T
	if cap != null:
		cap.carry = null
		cap.angry = 0.0
		cap.aw = 0.0
		cap.aws = 0
		cap.help = null
	_place(w, r, Vector3(float(cell.x), float(cell.y), float(cell.z)))
	if String(r.type) == "p":
		w.P.cap = "jail"
		w.P.esc_t = 0.0
		w.msg(MSG_JAIL)
	elif String(r.type) == "m":
		var e = w.find_ent(String(r.id))
		# Camp humanoids go to work (captive_econ.gd). Animals, the player, conquest slaves and the
		# Torre Oscura's courtyard (camp -1) stay on the cell path.
		if e != null and NpcAI.is_humanoid(e.kind) and not e.tame and String(e.get("bond", "")) != "esclavo" and int(cell.get("camp", -1)) >= 0:
			load("res://scripts/sim/captive_econ.gd").enlist(w, r, cell)
			return
		if e != null:
			e.cap = "jail"
			e.af = int(e.get("af", 0)) & ~NpcAI.AF_SLEEP


static func _keep_in(w, e: Dictionary, c: Dictionary) -> void:
	var dx: float = e.pos.x - float(c.x)
	var dz: float = e.pos.z - float(c.z)
	var d := JS.hypot(dx, dz)
	var lim := CELL_R - POST_R - float(e.r) * 0.5
	if d > lim and d > 0.01:
		e.pos.x = float(c.x) + dx / d * lim
		e.pos.z = float(c.z) + dz / d * lim


## mobs.gd: a captive creature does nothing (its position is ours); caged ones pace a little.
static func ent_held_tick(w, e: Dictionary, dt: float, t: float) -> void:
	e.mv = 0.0
	e.vx = 0.0
	e.vz = 0.0
	e.flash = maxf(0.0, float(e.flash) - dt)
	e.bar_t = float(e.bar_t) - dt
	if String(e.cap) == "jail":
		e.rot_y += dt * 0.6 * sin(t * 0.4 + float(e.get("wob", 0.0)))
		e.pos.y = w.ground_at(e.pos.x, e.pos.z, e.pos.y + 0.5)


# ======================================================================= player side (host and clients)
## player_sim.update_player: returns true while the local player cannot act (asleep / dragged).
## Also runs the door forcing / rescue with E (w.input.use).
static func player_tick(w, dt: float) -> bool:
	var P = w.P
	var st := String(P.cap)
	if st == "ko" or st == "drag":
		P.vel = Vector3.ZERO
		P.hs = 0.0
		P.atk = null
		P.grd = false
		P.esc_t = 0.0
		if Coop.auth(w):
			var r = rec_of(w, "me")
			if r != null:
				P.pos = r.pos
		return true
	var use: bool = w.playing and not w.ui_open and bool(w.input.get("use", false))
	var c = _door_near(w)
	if c == null or not use or c.open:
		P.esc_t = maxf(0.0, float(P.esc_t) - dt * 2)
		return false
	var inside := st == "jail"
	if not inside and String(c.occ) == "":
		return false
	var need := ESC_T if inside else RESCUE_T
	var was: float = P.esc_t
	P.esc_t = float(P.esc_t) + dt
	if inside and was < 1.0 and P.esc_t >= 1.0:
		_noise(w, c)
	if P.esc_t >= need:
		P.esc_t = 0.0
		if Coop.auth(w):
			if inside:
				_noise(w, c, ESC_ALARM)
			open_cell(w, c, "¡Rompes la puerta de la celda!" if inside else "Abres la celda")
		else:
			var cn = Coop.of(w)
			if cn != null:
				cn.send({"t": "cap", "a": "open", "i": int(c.i)})
			w.msg("¡Rompes la puerta de la celda!" if inside else "Abres la celda")
	return false


## Fraction of the door forcing done (HUD), or -1.
static func esc_progress(w) -> float:
	var P = w.P
	if float(P.esc_t) <= 0:
		return -1.0
	return clampf(float(P.esc_t) / (ESC_T if String(P.cap) == "jail" else RESCUE_T), 0.0, 1.0)


static func _door_near(w):
	var P = w.P
	for c in cells(w):
		var dp := door_pos(c)
		if JS.hypot(dp.x - P.pos.x, dp.y - P.pos.z) < DOOR_USE_R:
			return c
	return null


## Prompt text near a closed, occupied cell door ("" if none).
static func door_prompt(w) -> String:
	var c = _door_near(w)
	if c == null or c.open:
		return ""
	if String(w.P.cap) == "jail":
		return "Mantén E: forzar la puerta"
	if String(c.occ) != "":
		return "Mantén E: abrir la celda"
	return ""


static func _noise(w, c: Dictionary, alarm: float = 0.0) -> void:
	var Camps = load("res://scripts/sim/camps.gd")
	var camp: int = int(c.get("camp", -1))
	if alarm > 0 and camp >= 0 and camp < w.camps.size():
		Camps.raise_alarm(w, w.camps[camp], alarm)
	for e in w.ents:
		if e.gone or e.dead or e.tame or not NpcAI.drives(e):
			continue
		if JS.hypot(e.pos.x - float(c.x), e.pos.z - float(c.z)) < ESC_NOISE_R:
			e.aw = maxf(float(e.get("aw", 0.0)), NpcAI.SUSP + 0.1)
			e.inv = {"x": float(c.x), "z": float(c.z)}


## Host: a client finished forcing / opening cell i.
static func net_open(w, i: int) -> void:
	if i >= 0 and i < cells(w).size():
		open_cell(w, cells(w)[i], "")


# ======================================================================= dragging / hunting steer (npc_ai.gd)
## Homeward step while dragging. Follows the camp grid around walls; the home gate is held open.
static func carry_steer(w, o: Dictionary, spd: float, dt: float) -> Array:
	var r = rec_of(w, String(o.carry))
	if r == null or String(r.captor) != String(o.id) or r.home == null:
		o.carry = null
		o.erase("drag_wp")
		return [0.0, 0.0, 0.0]
	var c := cell_for(w, r.home)
	var dx: float = float(c.x) - o.pos.x
	var dz: float = float(c.z) - o.pos.z
	var l := JS.hypot(dx, dz)
	o.atk = maxf(float(o.atk), 0.5)
	o.gd = false
	if l < 0.5:
		return [0.0, 0.0, 0.0]
	if String(o.get("drag_id", "")) != String(r.id):
		o.drag_id = String(r.id)
		o.erase("drag_wp")
	_hold_home_gate(w, r.home)
	var aim := _drag_dir(w, o, c, dt)
	if aim.length() < 0.01:
		return [0.0, 0.0, 0.0]
	o.face = atan2(aim.x, aim.y)
	return [aim.x, aim.y, spd * DRAG_SPD]


## Snap the home camp's gate open for this frame. camp_vis (later in the same step) keeps it open
## while gate_hold is set, then clears the flag so the gate can shut once the drag is over.
static func _hold_home_gate(w, home: Dictionary) -> void:
	var i := int(home.get("camp", -1))
	if i < 0 or i >= w.camps.size():
		return
	var c: Dictionary = w.camps[i]
	c.gate_hold = true
	c.gate = 0.0
	for g in c.get("gcols", []):
		g.off = true


static func _camp_of(w, cell: Dictionary):
	var i := int(cell.get("camp", -1))
	if i < 0 or i >= w.camps.size():
		return null
	return w.camps[i]


## A walkable point just outside the cell door (the door faces the camp centre). The cell ring itself
## is solid to the grid, so the field must start out here or it never leaves the cage.
static func _cell_approach(cell: Dictionary) -> Vector2:
	var door := door_pos(cell)
	var out := door - Vector2(float(cell.x), float(cell.z))
	var ol := out.length()
	if ol < 0.01:
		return door
	return door + out / ol * 1.6


static func _ahead_blocked(w, o: Dictionary, dir: Vector2) -> bool:
	if dir.length() < 0.01:
		return true
	return w.cols.blocked(o.pos.x + dir.x * DRAG_AHEAD, o.pos.z + dir.y * DRAG_AHEAD, 0.5)


## Direction to walk this frame: the grid's next waypoint, else a straight step, else the gate.
static func _drag_dir(w, o: Dictionary, cell: Dictionary, dt: float) -> Vector2:
	var moved := JS.hypot(o.pos.x - float(o.get("drag_px", o.pos.x)), o.pos.z - float(o.get("drag_pz", o.pos.z)))
	if moved < 0.2 * dt:
		o.drag_stuck = float(o.get("drag_stuck", 0.0)) + dt
	else:
		o.drag_stuck = 0.0
	o.drag_px = o.pos.x
	o.drag_pz = o.pos.z
	if float(o.drag_stuck) > 0.4:
		o.erase("drag_wp")
		o.drag_stuck = 0.0
	var to := Vector2(float(cell.x) - o.pos.x, float(cell.z) - o.pos.z)
	var l := to.length()
	if l < 0.01:
		return Vector2.ZERO
	var straight := to / l
	var camp = _camp_of(w, cell)
	if camp != null:
		var goal := _cell_approach(cell)
		var G := Nav.camp_grid(w, camp)
		var on: bool = Nav.usable(G)
		if bool(G.ready):
			var F: Dictionary = Nav.field(w, G, "jail:" + String(cell.key), Vector3(goal.x, float(cell.y), goal.y))
			if on and Nav.can_spend(w, 30):
				var d := Nav.dist_at(G, F, o.pos.x, o.pos.z)
				if d >= 0:
					var wp := Nav.waypoint(w, G, F, o.pos.x, o.pos.z)
					if wp != Vector2.INF:
						o.drag_wp = wp
		var cached = o.get("drag_wp")
		if cached is Vector2:
			var wp2: Vector2 = cached
			var v := wp2 - Vector2(o.pos.x, o.pos.z)
			var vl := v.length()
			if vl < 0.55:
				o.erase("drag_wp")
			elif not _ahead_blocked(w, o, v / vl):
				return v / vl
			else:
				o.erase("drag_wp")
	if not _ahead_blocked(w, o, straight):
		return straight
	return _drag_fallback(w, o, camp, straight)


## Wall in the way and the grid has no waypoint yet: outside, make for the gate; otherwise slide.
static func _drag_fallback(w, o: Dictionary, camp, straight: Vector2) -> Vector2:
	var via := straight
	if camp != null:
		var outside: bool = JS.hypot(o.pos.x - float(camp.x), o.pos.z - float(camp.z)) > float(camp.get("R", 20.0)) - 1.2
		if outside and camp.has("gate_pos"):
			var g := Vector2(float(camp.gate_pos.x) - o.pos.x, float(camp.gate_pos.z) - o.pos.z)
			var gl := g.length()
			if gl > 1.4:
				via = g / gl
				if not _ahead_blocked(w, o, via):
					return via
	var tx := Vector2(-via.y, via.x)
	var best := Vector2.ZERO
	var bs := -1e9
	for cand in [via, tx, -tx]:
		if cand.length() < 0.01 or _ahead_blocked(w, o, cand):
			continue
		var s: float = cand.dot(via)
		if s > bs:
			bs = s
			best = cand
	return best


static func hunt_pick(w, o: Dictionary) -> void:
	if o.get("prey") != null or o.get("carry") != null or not NpcAI.is_melee(o.kind) or int(o.get("aws", 0)) != 0:
		return
	o.ai_n = int(o.get("ai_n", 0)) + 1
	if NpcAI.hrand(o, 7000 + int(o.ai_n)) >= HUNT_P:
		return
	if home_for(w, o) == null:
		return
	var best = null
	var bd := HUNT_R
	for e in w.ents:
		if e.gone or e.dead or e.tame or e.boss or not HUNT_KINDS.has(e.kind) or String(e.get("cap", "")) != "":
			continue
		var dd := JS.hypot(e.pos.x - o.pos.x, e.pos.z - o.pos.z)
		if dd < bd:
			bd = dd
			best = e
	if best != null:
		for e in w.ents:
			if e != o and e.get("prey") == best.id:
				return
		o.prey = best.id
		o.hunt_t = HUNT_GIVEUP


## Hunting a wild animal: returns [mx, mz, sp] or null when not hunting.
static func hunt_steer(w, o: Dictionary, spd: float, dt: float):
	if o.get("prey") == null:
		return null
	var e = w.find_ent(String(o.prey))
	o.hunt_t = float(o.get("hunt_t", 0.0)) - dt
	if e == null or e.gone or e.dead or e.tame or String(e.get("cap", "")) != "" or float(o.hunt_t) <= 0:
		o.prey = null
		return null
	var dx: float = e.pos.x - o.pos.x
	var dz: float = e.pos.z - o.pos.z
	var l := JS.hypot(dx, dz)
	if l < 0.01:
		l = 0.01
	o.face = atan2(dx, dz)
	var reach: float = float(o.r) + float(e.r) * 0.75 + 1.2
	if l < reach and float(o.atk) <= 0:
		o.atk = float(Ref.mob(o.kind).cd)
		o.sw = 1.0
		o.pose = 1
		var dm: float = float(o.dm)
		e.flash = 0.18
		e.bar_t = 5.0
		e.kx += dx / l * 2
		e.kz += dz / l * 2
		if float(e.hp) - dm <= float(e.max) * HUNT_KO_HP:
			e.hp = maxf(1.0, float(e.hp) - dm)
			o.prey = null
			var home = home_for(w, o)
			if home != null:
				knock_out(w, "m", String(e.id), o, home, KO_T)
		else:
			e.hp = float(e.hp) - dm
		w.fx({"k": "floater", "p": Vector3(e.pos.x, e.pos.y + float(e.cy), e.pos.z), "n": int(dm), "e": ""})
	if l > reach - 0.4:
		return [dx / l, dz / l, spd]
	return [0.0, 0.0, 0.0]


# ======================================================================= co-op
## Host → ents message parts: captive players and cells.
static func net_state(w) -> Dictionary:
	var cp := {}
	for r in captives(w):
		if String(r.type) == "p" or String(r.type) == "r":
			var id := "host" if String(r.type) == "p" else String(r.id)
			var p: Vector3 = r.pos
			cp[id] = [String(r.st), snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)]
	var cl: Array = []
	for c in cells(w):
		cl.append([snappedf(float(c.x), 0.01), snappedf(float(c.y), 0.01), snappedf(float(c.z), 0.01), 1 if c.open else 0, snappedf(float(c.da), 0.001), 1 if String(c.occ) != "" else 0])
	return {"cp": cp, "cl": cl}


## Client: applies the host's captive / cell state (my_id: this client's id).
static func apply_net(w, cp, cl, my_id: String) -> void:
	if cl is Array:
		var C := cells(w)
		for i in cl.size():
			var row = cl[i]
			if not (row is Array) or row.size() < 5:
				continue
			if i >= C.size():
				make_cell(w, "net%d" % i, float(row[0]), float(row[1]), float(row[2]), float(row[4]))
			var c: Dictionary = C[i]
			set_open(c, int(row[3]) != 0)
			c.occ = "?" if row.size() > 5 and int(row[5]) != 0 else ""
	var P = w.P
	var mine = cp.get(my_id) if cp is Dictionary else null
	if mine is Array and mine.size() >= 4:
		var st := String(mine[0])
		var p := Vector3(float(mine[1]), float(mine[2]), float(mine[3]))
		var was := String(P.cap)
		P.cap = st
		if st == "ko" or st == "drag" or (st == "jail" and was != "jail"):
			P.pos = p
			P.vel = Vector3.ZERO
		if was == "" and st != "":
			w.msg(MSG_KO if st != "jail" else MSG_JAIL)
		elif st == "jail" and was != "jail":
			w.msg(MSG_JAIL)
	elif String(P.cap) != "":
		P.cap = ""
		P.esc_t = 0.0
