## Saves: port of the reference's "guardado" section (mundo.html ~2275-2300).
## The reference keeps one JSON object in localStorage['mundo-save-v2']; here it is the file
## user://mundo-save-v2.json with the same field set:
##   pos [x,y,z] (2 decimals), yaw, inv, hp (≥30), mp, food, water, spawn, dayT (4 decimals), builds,
##   lvl, xp, pets [{id,kind}], bonus {hp,pet,fly}, eq, q {i,n,done,c}, chest {i: epoch ms}, hand, kit:1, fus.
## Not saved (as in the reference): felled trees / mined rocks / picked bushes (only sent to co-op
## clients by worldState), camps, mobs, weather, loot.
## Triggers in the reference: setInterval 5 s once the game has started (autosave_tick), pause(),
## beforeunload. load() runs once at boot, before the game starts; spawnMyPets runs at startGame.
## Builds are delegated to scripts/sim/building.gd when it exists (see _building_*); otherwise the
## previously saved builds are carried over unchanged, like the reference's `old.builds`.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Skills := preload("res://scripts/sim/skills.gd")

const PATH := "user://mundo-save-v2.json"
const AUTOSAVE_EVERY := 5.0 # setInterval(()=>{if(started)save()},5000)
const BUILDING := "res://scripts/sim/building.gd"
const RACE_WARS := "res://scripts/sim/race_wars.gd"
const RECRUITS := "res://scripts/sim/recruits.gd"
const NPC_LIFE := "res://scripts/sim/npc_life.gd"
const CAPTIVE_ECON := "res://scripts/sim/captive_econ.gd"
const SIEGE := "res://scripts/sim/siege.gd"


static func _fx(v: float, n: int) -> float:
	# +v.toFixed(n)
	var m := pow(10.0, n)
	return JS.js_round(v * m) / m


static func _num(v) -> bool:
	# Number.isFinite(v): only real numbers
	return (typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT) and is_finite(float(v))


static func _i(v) -> int:
	# v|0 (non-numbers → 0)
	if typeof(v) == TYPE_INT:
		return v
	if typeof(v) == TYPE_FLOAT and is_finite(v):
		return int(v)
	if typeof(v) == TYPE_BOOL:
		return 1 if v else 0
	return 0


## "" = la partida de la planta actual (plantas.gd: la planta 1 sigue en PATH)
static func _path(path: String) -> String:
	return path if path != "" else load("res://scripts/world/plantas.gd").save_path()


static func _read(path: String):
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var s = JSON.parse_string(f.get_as_text())
	return s


## Date.now(); honours w meta "now_ms" (same override as interact.gd) so tests can fix the clock.
static func now_ms(w = null) -> float:
	if w != null and w.has_meta("now_ms"):
		return float(w.get_meta("now_ms"))
	return Time.get_unix_time_from_system() * 1000.0


# ---- building.gd (owned by another helper; optional) ----
static func _building():
	if not ResourceLoader.exists(BUILDING):
		return null
	var s = load(BUILDING)
	if s == null:
		return null
	return s


static func _building_serialize(w):
	var B = _building()
	if B == null:
		return null
	for m in ["serialize", "save_data", "pieces_data"]:
		if B.has_method(m):
			return B.call(m, w)
	return null


static func _building_deserialize(w, builds: Array) -> bool:
	var B = _building()
	if B == null:
		return false
	if B.has_method("deserialize"):
		B.deserialize(w, builds)
		return true
	if B.has_method("add_piece"):
		for p in builds:
			B.add_piece(w, p)
		return true
	return false


## function save()
static func save(w, path: String = "", atomic: bool = false) -> bool:
	path = _path(path)
	var P = w.P
	var old = _read(path)
	if typeof(old) != TYPE_DICTIONARY:
		old = {}
	var fus := {}
	for k in P.fus:
		fus[k] = P.fus[k]
	var rest_save_pos:Vector3=P.get_meta("loma_rest_exit",P.pos)
	var s := {
		"pos": [_fx(rest_save_pos.x, 2), _fx(rest_save_pos.y, 2), _fx(rest_save_pos.z, 2)],
		"yaw": _fx(P.yaw, 2),
		"inv": load("res://scripts/sim/projectiles.gd").inv_for_save(w), # + own weapons still lying around (projectiles.gd)
		"hp": maxf(30.0, JS.js_round(P.hp)),
		"mp": JS.js_round(P.mp),
		"food": JS.js_round(P.food),
		"water": JS.js_round(P.water),
		"spawn": old.get("spawn"),
		"dayT": _fx(w.day_t, 4),
		"builds": old.get("builds") if old.get("builds") != null else [],
		"bld": old.get("bld") if old.get("bld") != null else {}, # planos y constructores (builders.gd)
		"lvl": P.lvl, "xp": P.xp, "pets": P.pets, "bonus": P.bonus, "eq": P.eq, "q": P.q,
		"chest": P.chest, "hand": P.hand, "kit": 1, "fus": fus,
		"sk": P.sk.duplicate(), # árbol de habilidades (skills.gd)
		"at": P.at.duplicate(), "cls": P.cls, # atributos y clase (attributes.gd)
		"spl": P.spl.duplicate(true), "nuc": P.nuc.duplicate(true), # hechizos sabidos y núcleos (grimoire.gd)
	}
	# if(!worldFromHost&&net.role!=='client'){s.builds=...;s.spawn=P.spawn}
	if not w.has_meta("world_from_host") and load("res://scripts/net/coop.gd").auth(w):
		var b = _building_serialize(w)
		if b != null:
			s.builds = b
		s.spawn = P.spawn
		var BL = _mod("res://scripts/sim/builders.gd", "serialize")
		if BL != null:
			s.bld = BL.serialize(w)
	# dungeons (dungeon_sim.gd): the player's discoveries / bounty / maps always, the world state unless a client
	var DS = _mod("res://scripts/sim/dungeon_sim.gd", "save_data")
	if DS != null:
		s.dng = DS.save_data(w, not w.has_meta("world_from_host") and load("res://scripts/net/coop.gd").auth(w))
	# guerras entre razas (world state: host / solo only, else the old one is kept) and hill-town recruits
	# (race_wars.gd, recruits.gd): optional sections, type-checked; an error in them never stops the save
	var rw = _opt_save(w, RACE_WARS) if not w.has_meta("world_from_host") and load("res://scripts/net/coop.gd").auth(w) else old.get("rw")
	if rw is Dictionary:
		s.rw = rw
	var rc = _opt_save(w, RECRUITS)
	if rc is Dictionary:
		s.rec = rc
	# vida de los PNJ (npc_life.gd: veteranos, despensas, cacerías, agenda espectral): estado del mundo, como "rw"
	var lf = _opt_save(w, NPC_LIFE) if not w.has_meta("world_from_host") and load("res://scripts/net/coop.gd").auth(w) else old.get("life")
	if lf is Dictionary:
		s.life = lf
	# cautivos a la venta (captive_econ.gd): only when a stall is holding someone, so old saves stay the same
	var ce = _opt_save(w, CAPTIVE_ECON) if not w.has_meta("world_from_host") and load("res://scripts/net/coop.gd").auth(w) else old.get("ce")
	if ce is Dictionary:
		s.ce = ce
	# murallas dañadas y rampas (siege.gd): absent when nothing is scarred, so an old save stays the same
	var sg = _opt_save(w, SIEGE) if not w.has_meta("world_from_host") and load("res://scripts/net/coop.gd").auth(w) else old.get("sg")
	if sg is Dictionary:
		s.sg = sg
	var loma = w.get_meta("loma_store",old.get("loma_store",null))
	if loma is Dictionary:
		s.loma_store = _loma_store(loma)
	var write_path := path + ".loma-tmp" if atomic else path
	var f := FileAccess.open(write_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(s))
	f.flush()
	var write_ok := f.get_error() == OK
	f.close()
	if not write_ok:
		if atomic: DirAccess.remove_absolute(ProjectSettings.globalize_path(write_path))
		return false
	if atomic:
		var err := DirAccess.rename_absolute(ProjectSettings.globalize_path(write_path), ProjectSettings.globalize_path(path))
		if err != OK:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(write_path))
			return false
	return true

static func _loma_store(raw) -> Dictionary:
	var out: Dictionary={}
	if not raw is Dictionary: return out
	var known: Dictionary=Ref.t("ITEMS")
	for k in raw:
		if out.size()>=8: break
		if not known.has(String(k)) or not _num(raw[k]): continue
		var n:=clampi(_i(raw[k]),0,999)
		if n>0: out[String(k)]=n
	return out


## (function load(){...})() — returns true when a save was applied.
## Ends like the reference's boot: P.pos.y=groundAt(P.pos.x,P.pos.z,P.pos.y+1) (always).
static func load_game(w, path: String = "") -> bool:
	path = _path(path)
	var P = w.P
	var s = _read(path)
	var ok := typeof(s) == TYPE_DICTIONARY
	if ok:
		_apply(w, s)
		P.pos = load("res://scripts/world/landmarks.gd").rescue(w, P.pos) # saved inside a landmark's (now solid) mass
	P.pos.y = w.ground_at(P.pos.x, P.pos.z, P.pos.y + 1)
	return ok


static func _apply(w, s: Dictionary) -> void:
	var P = w.P
	if s.has("loma_store") or w.has_meta("loma_store"):
		w.set_meta("loma_store",_loma_store(s.get("loma_store")))
	var EQUIP: Dictionary = Ref.t("EQUIP")
	var STF: Dictionary = Ref.t("STF")
	var FEL: Dictionary = Ref.t("FEL")
	var TAME: Dictionary = Ref.t("TAME")
	var half := Terrain.HALF
	if typeof(s.get("builds")) == TYPE_ARRAY:
		_building_deserialize(w, s.builds)
	if typeof(s.get("bld")) == TYPE_DICTIONARY:
		var M_bld = _mod("res://scripts/sim/builders.gd", "deserialize")
		if M_bld != null:
			M_bld.deserialize(w, s.bld)
	var pos = s.get("pos")
	if typeof(pos) == TYPE_ARRAY and pos.size() >= 3 and _num(pos[0]) and _num(pos[2]) \
			and absf(pos[0]) < half - 10 and absf(pos[2]) < half - 10:
		P.pos = Vector3(float(pos[0]), float(pos[1]) if _num(pos[1]) else 0.0, float(pos[2]))
	var yaw: float = float(s.yaw) if _num(s.get("yaw")) else 0.0
	P.yaw = yaw
	P.face = yaw
	P.vis_rot = yaw
	if typeof(s.get("inv")) == TYPE_DICTIONARY:
		for k in P.inv:
			P.inv[k] = maxi(0, _i(s.inv.get(k)))
	if _num(s.get("lvl")):
		P.lvl = clampi(_i(s.lvl), 1, 200)
	if _num(s.get("xp")):
		P.xp = maxi(0, _i(s.xp))
	if typeof(s.get("bonus")) == TYPE_DICTIONARY:
		P.bonus = {"hp": maxi(0, _i(s.bonus.get("hp"))), "pet": maxi(0, _i(s.bonus.get("pet"))), "fly": maxi(0, _i(s.bonus.get("fly")))}
	if typeof(s.get("eq")) == TYPE_DICTIONARY:
		var e: Dictionary = s.eq.duplicate()
		var ea = e.get("arma")
		if typeof(ea) == TYPE_STRING and STF.has(ea):
			if not e.get("baculo"):
				e.baculo = ea
			else:
				P.inv[ea] = int(P.inv.get(ea, 0)) + 1
			e.arma = null
		for k in P.eq:
			var v = e.get(k)
			P.eq[k] = v if (typeof(v) == TYPE_STRING and v != "" and EQUIP.has(v) and EQUIP[v].s == k) else null
		if not s.get("kit"):
			if P.eq.arma == null:
				P.eq.arma = "katana"
			else:
				P.inv.katana += 1
			if P.eq.baculo == null:
				P.eq.baculo = "aprendiz"
			else:
				P.inv.aprendiz += 1
	if s.get("hand") == "baculo" or s.get("hand") == "arma":
		P.hand = s.hand
	if typeof(s.get("fus")) == TYPE_DICTIONARY:
		for k in s.fus:
			var q = s.fus[k]
			if EQUIP.has(k) and typeof(q) == TYPE_DICTIONARY and FEL.has(str(q.get("e"))):
				P.fus[k] = {"e": q.e, "r": clampi(_i(q.get("r")), 0, 5), "lv": clampi(_i(q.get("lv")), 1, 5)}
	# árbol de habilidades: solo claves conocidas, rangos 0..5 y nunca más puntos que niveles
	P.sk = Skills.sanitize(s.get("sk"))
	if Skills.spent(P) > P.lvl - 1:
		P.sk = {}
	# atributos: claves conocidas, 0..MAX_PTS y nunca más puntos que los ganados; clase conocida o ninguna
	var Attr = load("res://scripts/sim/attributes.gd")
	P.at = Attr.sanitize(s.get("at"))
	if Attr.spent(P) > (P.lvl - 1) * Attr.PER_LEVEL:
		P.at = {}
	P.cls = Attr.sanitize_class(s.get("cls"))
	# grimorio: hechizos y núcleos conocidos; una partida de antes empieza como una nueva (Bola de fuego, núcleo de fuego)
	load("res://scripts/sim/grimoire.gd").load_from(P, s.get("spl"), s.get("nuc"))
	var sq = s.get("q")
	if typeof(sq) == TYPE_DICTIONARY and _num(sq.get("i")):
		var c = sq.get("c")
		var cc = null
		if typeof(c) == TYPE_DICTIONARY and c.get("rew") and c.get("type") == "kill":
			cc = c.duplicate(true)
			# JSON numbers come back as floats; the quest code expects ints
			cc.n = _i(cc.get("n"))
			cc.xp = _i(cc.get("xp"))
			if typeof(cc.rew) == TYPE_DICTIONARY:
				for k in cc.rew:
					cc.rew[k] = _i(cc.rew[k])
		P.q = {"i": clampi(_i(sq.i), 0, Ref.t("QUESTS").size()), "n": maxi(0, _i(sq.get("n"))), "done": bool(sq.get("done")), "c": cc}
	if typeof(s.get("chest")) == TYPE_DICTIONARY:
		var now := now_ms(w)
		for k in s.chest:
			var v = s.chest[k]
			if _num(v) and float(v) > now:
				# JS object keys are strings; chest indices are ints in the port
				P.chest[int(k) if String(k).is_valid_int() else k] = float(v)
	if typeof(s.get("pets")) == TYPE_ARRAY:
		var a: Array = []
		for p in s.pets:
			if typeof(p) == TYPE_DICTIONARY and TAME.has(str(p.get("kind"))) and typeof(p.get("id")) == TYPE_STRING:
				var pe := {"id": p.id, "kind": p.kind}
				load("res://scripts/sim/pet_orders.gd").load_entry(p, pe) # name, order, held spot, saddlebags
				a.append(pe)
			if a.size() >= 4:
				break
		P.pets = a
	for k in ["hp", "mp", "food", "water"]:
		if _num(s.get(k)):
			var hi: float = P.mhp() if k == "hp" else (P.mmp() if k == "mp" else 100.0)
			P.set(k, clampf(float(s[k]), 30.0 if k == "hp" else 0.0, hi))
	if typeof(s.get("spawn")) == TYPE_ARRAY:
		var sp: Array = []
		for v in s.spawn:
			sp.append(float(v) if _num(v) else v)
		P.spawn = sp
	if _num(s.get("dayT")):
		w.day_t = float(s.dayT)
	if typeof(s.get("dng")) == TYPE_DICTIONARY:
		var M_dng = _mod("res://scripts/sim/dungeon_sim.gd", "load_data")
		if M_dng != null:
			M_dng.load_data(w, s.dng)
	if typeof(s.get("rw")) == TYPE_DICTIONARY:
		_opt_load(w, RACE_WARS, s.rw)
	if typeof(s.get("rec")) == TYPE_DICTIONARY:
		_opt_load(w, RECRUITS, s.rec)
	if typeof(s.get("life")) == TYPE_DICTIONARY:
		_opt_load(w, NPC_LIFE, s.life)
	if typeof(s.get("ce")) == TYPE_DICTIONARY:
		_opt_load(w, CAPTIVE_ECON, s.ce)
	if typeof(s.get("sg")) == TYPE_DICTIONARY:
		_opt_load(w, SIEGE, s.sg)


## Optional sections (race_wars.gd, recruits.gd): a runtime error inside ends only this helper (null result).
## A feature module that failed to parse (or lacks the method) must never stop the core save/load.
static func _mod(script_path: String, method: String):
	var S = load(script_path) if ResourceLoader.exists(script_path) else null
	if S == null or not (S is Script) or not S.can_instantiate():
		return null
	for m in S.get_script_method_list():
		if m.name == method:
			return S
	return null


static func _opt_save(w, script_path: String):
	var S = _mod(script_path, "save_data")
	if S == null:
		return null
	return S.save_data(w)


static func _opt_load(w, script_path: String, d: Dictionary) -> void:
	var S = _mod(script_path, "load_data")
	if S != null:
		S.load_data(w, d)


## setInterval(()=>{if(started)save()},5000): call every frame with the real frame time.
## Returns true when it saved. The timer lives in w meta "save_t".
static func autosave_tick(w, dt: float, started: bool = true, path: String = "") -> bool:
	var t: float = float(w.get_meta("save_t", 0.0)) + dt
	if t >= AUTOSAVE_EVERY:
		t -= AUTOSAVE_EVERY
		w.set_meta("save_t", t)
		if started:
			return save(w, path)
		return false
	w.set_meta("save_t", t)
	return false
