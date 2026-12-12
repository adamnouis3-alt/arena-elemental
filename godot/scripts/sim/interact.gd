## Gathering, eating, chests, campfires, village (Maestra Ilia / forja / mesa arcana) and tunnels:
## port of "recolectar, comer, fabricar" (mundo.html ~1595-1648: nearWater, findTarget, LABEL, chestReady,
## tLabel, interact, USE, unequip, useItem, eat), setRes/deplete/resTick (~551-557), and the quest-window
## state of "misiones" (~1677-1680 openQuest/closeQuest; quest logic itself is combat.gd cur_quest/q_event/turn_in).
## Taming is pets.gd: pets.interact() calls interact_other(w) when no tame target exists.
## UI drawing is not here: windows are state only —
##   w.ui_open (bool, world.gd) + meta "ui" = "" | "quest" | "inv" | "market", meta "iv_tab" = "bag" | "craft" | ...
## Merchants of the markets (civilisations WIP): findTarget "mer" → civs.gd open_trade (inventory tab «Comercio»).
## Clocks:
##   - resources respawn on meta "res_clock" (seconds), advanced by update(w, dt) (the reference uses
##     performance.now(); this clock only runs while update() is called, i.e. while the sim is active);
##   - chests use Date.now() milliseconds = now_ms(w): meta "now_ms" if set (tests), else the system clock.
## Random draws: rock crystal bonus uses the world stream (rnd()); chest loot uses Math.random → randf().
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")

## const dep=…,RESP={tree:180,rock:240,bush:120}  (mundo.html:555)
const RESP := {"tree": 180.0, "rock": 240.0, "bush": 120.0}
## chest refill: P.chest[c.i]=Date.now()+15*60000 (mundo.html:1623)
const CHEST_MS := 15 * 60000
## chest loot pool [item, min, max] (mundo.html:1624)
const CHEST_POOL := [["moneda", 8, 20], ["cristal", 1, 3], ["oro", 1, 2], ["hierro", 2, 4], ["pocion", 1, 1], ["seda", 1, 3], ["elixir", 1, 1], ["cuero", 2, 3], ["quitina", 1, 2]]


static var _c_combat = null


static func _combat():
	if _c_combat == null:
		_c_combat = load("res://scripts/sim/combat.gd")
	return _c_combat


static var _c_pets = null


static func _pets():
	if _c_pets == null:
		_c_pets = load("res://scripts/sim/pets.gd")
	return _c_pets


static var _c_camps = null


static func _camps():
	if _c_camps == null:
		_c_camps = load("res://scripts/sim/camps.gd")
	return _c_camps




# ---------------- clocks ----------------
static func now_ms(w) -> float:
	if w.has_meta("now_ms"):
		return float(w.get_meta("now_ms"))
	return Time.get_unix_time_from_system() * 1000.0


static func res_clock(w) -> float:
	return float(w.get_meta("res_clock", 0.0))


static func _dep(w) -> Dictionary:
	if not w.has_meta("dep"):
		w.set_meta("dep", {"tree": {}, "rock": {}, "bush": {}})
	return w.get_meta("dep")


# ---------------- resources: setRes / deplete / resTick ----------------
static func _res_arr(w, kind: String) -> Array:
	match kind:
		"tree":
			return w.trees
		"rock":
			return w.rocks
		"bush":
			return w.bushes
	return []


## function setRes(kind,i,on)
static func set_res(w, kind: String, i: int, on: bool) -> void:
	var arr := _res_arr(w, kind)
	if i < 0 or i >= arr.size():
		return
	var o: Dictionary = arr[i]
	o.removed = not on
	if o.get("col") != null:
		o.col.off = not on
	if kind != "bush":
		o.hp = 4


## function deplete(kind,i,share)
static func deplete(w, kind: String, i: int) -> void:
	var dep := _dep(w)
	if not dep.has(kind) or dep[kind].has(i):
		return
	dep[kind][i] = res_clock(w) + float(RESP[kind])
	set_res(w, kind, i, false)


## function resTick()
static func res_tick(w) -> void:
	var now := res_clock(w)
	var dep := _dep(w)
	for k in dep:
		for i in dep[k].keys():
			if now >= float(dep[k][i]):
				dep[k].erase(i)
				set_res(w, k, int(i), true)


## Per-frame hook (sim loop: `resT-=dt;if(resT<=0){resT=1;resTick()}`, resT starts at 0).
static func update(w, dt: float) -> void:
	w.set_meta("res_clock", res_clock(w) + dt)
	var rt: float = float(w.get_meta("res_t", 0.0)) - dt
	if rt <= 0:
		rt = 1.0
		res_tick(w)
	w.set_meta("res_t", rt)


# ---------------- targets ----------------
## const nearWater=()=>…
static func near_water(w) -> bool:
	var P = w.P
	if w.ground(P.pos.x, P.pos.z) < -0.2:
		return true
	var a := 0.0
	while a < 6.28:
		if w.ground(P.pos.x + sin(a) * 1.8, P.pos.z + cos(a) * 1.8) < -0.3:
			return true
		a += 0.785
	return false


static func chest_ready(w, c: Dictionary) -> bool:
	var t = w.P.chest.get(int(c.i))
	return not (t != null and float(t) > now_ms(w))


## function findTarget(). Returns {k, o} or null. include_tame=false skips the taming branch
## (pets.interact already handled it).
static func find_target(w, include_tame: bool = true):
	var P = w.P
	if P.dead > 0:
		return null
	if include_tame:
		var o = _pets().find_tame_target(w)
		if o != null:
			return {"k": "tame", "o": o}
	var V = w.village
	if V != null:
		if V.has("nx") and JS.hypot(V.nx - P.pos.x, V.nz - P.pos.z) < 3.2:
			return {"k": "npc"}
		if V.has("fx") and JS.hypot(V.fx - P.pos.x, V.fz - P.pos.z) < 3.2:
			return {"k": "forja"}
		if V.get("ax") != null and JS.hypot(V.ax - P.pos.x, V.az - P.pos.z) < 3:
			return {"k": "arcana"}
	var mer = load("res://scripts/sim/civs.gd").merchant_near(w) # merchants of the markets (civs.gd)
	if mer != null:
		return {"k": "mer", "o": mer}
	var rc = load("res://scripts/sim/recruits.gd").find_target(w) # hombres de la colina: hire, gear, rejoin (recruits.gd)
	if rc is Dictionary:
		return rc
	var slave = load("res://scripts/sim/captive_econ.gd").slave_near(w, 2.7)
	if slave != null:
		return {"k": "slave", "o": slave}
	var dg = load("res://scripts/sim/dungeon_sim.gd").find_target(w) # dungeons, bounty board, altars, treasure
	if dg != null:
		return dg
	var tn = _camps().find_tunnel(w)
	if tn != null:
		return {"k": "tunnel", "o": tn}
	for c in w.chests:
		var d := JS.hypot(c.x - P.pos.x, c.z - P.pos.z)
		if d < 2.4 and absf(c.y - P.pos.y) < 2.5:
			return {"k": "chest", "o": c}
	var best = null
	var bd := 9.0
	for f in w.fires:
		var d := JS.hypot(f.x - P.pos.x, f.z - P.pos.z)
		if d < 2.8 and d < bd and absf(f.y - P.pos.y) < 2:
			bd = d
			best = {"k": "fire", "o": f}
	if best != null:
		return best
	var sy := sin(P.yaw)
	var cy := cos(P.yaw)
	for o in w.cols.near_cols(P.pos.x, P.pos.z):
		if o.off or o.t == null or o.t == "fire":
			continue
		var dx: float = o.x - P.pos.x
		var dz: float = o.z - P.pos.z
		var dd := JS.hypot(dx, dz)
		var d: float = dd - o.r
		if d > 1.7:
			continue
		var dot: float = (dx * sy + dz * cy) / (dd if dd != 0 else 1.0)
		var sc: float = d - dot * 0.8
		if sc < bd:
			bd = sc
			best = {"k": o.t, "o": o}
	if best != null:
		return best
	if P.swim or near_water(w):
		return {"k": "water"}
	return null


## const tLabel=tg=>…
static func t_label(w, tg: Dictionary) -> String:
	var P = w.P
	match tg.k:
		"chest":
			if chest_ready(w, tg.o):
				return "Abrir cofre"
			return "Cofre vacío (vuelve en %d min)" % int(ceil((float(P.chest[int(tg.o.i)]) - now_ms(w)) / 60000.0))
		"rock":
			var ore = w.rocks[int(tg.o.i)].ore
			if ore != null:
				return "Picar " + Ref.item_name(ore).to_lower()
		"tame":
			return _pets().tame_label(tg.o)
		"fire":
			return "Asar carne" if P.inv.carne > 0 else "Descansar junto al fuego"
		"mer":
			return "Comerciar con " + String(tg.o.n)
		"dng":
			return String(tg.o.label)
		"rec":
			var rl = load("res://scripts/sim/recruits.gd").t_label(w, tg)
			return String(rl) if rl is String else ""
		"slave":
			return "Liberar a %s" % load("res://scripts/sim/captive_econ.gd")._one(String(tg.o.get("bond_race", "")))
	return String(Ref.t("LABEL").get(tg.k, ""))


## Interaction prompt for the HUD ("[E] Talar árbol"), or "" when there is nothing to use.
static func prompt_for(w) -> String:
	var tg = find_target(w)
	if tg == null:
		return ""
	return "[E] " + t_label(w, tg)


# ---------------- interact (everything except taming) ----------------
static func _burst(w, p: Vector3, c: String) -> void:
	w.fx({"k": "burst", "p": p, "c": c})


static func interact_other(w) -> void:
	var P = w.P
	if not w.playing or w.ui_open or P.dead > 0:
		return
	var tg = find_target(w, false)
	if tg == null or P.gather_cd > 0:
		return
	P.gather_cd = 0.4
	P.cast_t = 0.25
	P.face_t = 0.4
	var C = _combat()
	var k: String = tg.k
	match k:
		"slave":
			load("res://scripts/sim/captive_econ.gd").free_slave(w, tg.o)
			return
		"npc":
			open_quest(w)
			return
		"forja":
			open_inv(w)
			return
		"arcana":
			w.set_meta("iv_tab", "craft")
			open_inv(w)
			return
		"tunnel":
			_camps().use_tunnel(w, tg.o)
			return
		"dng":
			load("res://scripts/sim/dungeon_sim.gd").use(w, tg.o)
			return
		"mer":
			load("res://scripts/sim/civs.gd").open_trade(w, tg.o)
			return
		"rec":
			load("res://scripts/sim/recruits.gd").use(w, tg)
			return
		"cactus":
			P.gather_cd = 2.0
			P.water = minf(100, P.water + 18)
			w.msg("Bebes el agua del cactus")
			load("res://scripts/audio/sfx.gd").play(w, "drink", P.pos + Vector3(0, 1.5, 0)) # scripts/audio/sfx.gd
			_burst(w, P.pos + Vector3(0, 1, 0), "#7fd0ff")
			return
		"chest":
			open_chest(w, tg.o)
			return
	if k == "tree" or k == "rock" or k == "bush":
		C.gain_xp(w, 2)
	if k == "tree" or k == "rock":
		var i: int = int(tg.o.i)
		var o: Dictionary = (w.trees if k == "tree" else w.rocks)[i]
		var item := "madera" if k == "tree" else "piedra"
		o.hp = int(o.get("hp", 4)) - 1
		P.inv[item] += 2
		C.q_event(w, "gather", item, 2)
		var ex := ""
		# Recolector (skills.gd): sin rangos no se tira el dado, así el flujo w.rnd queda igual que antes
		if P.skv("rec") > 0 and w.r() < P.skv("rec") * 0.15:
			P.inv[item] += 2
			ex = " · ¡doble!"
		if k == "rock" and o.ore != null:
			P.inv[o.ore] += 1
			C.q_event(w, "gather", o.ore, 1)
			ex = " · +1 " + Ref.item_name(o.ore)
		elif k == "rock" and w.r() < 0.12:
			P.inv.cristal += 1
			ex = " · +1 Cristal"
		P.face = atan2(tg.o.x - P.pos.x, tg.o.z - P.pos.z)
		_burst(w, Vector3(tg.o.x, P.pos.y + 1.2, tg.o.z), "#8a6038" if k == "tree" else "#9a968e")
		load("res://scripts/audio/sfx.gd").play(w, "chop" if k == "tree" else "mine", Vector3(tg.o.x, P.pos.y + 1.2, tg.o.z)) # scripts/audio/sfx.gd
		w.fx({"k": "shake", "a": 0.08})
		w.msg("+2 %s%s" % [Ref.item_name(item), ex])
		if o.hp <= 0:
			deplete(w, k, i)
			P.inv[item] += 2
			w.msg("¡Árbol talado! +4 Madera" if k == "tree" else "¡Roca rota! +4 Piedra")
	elif k == "bush":
		P.inv.bayas += 3
		C.q_event(w, "gather", "bayas", 3)
		w.msg("+3 Bayas")
		load("res://scripts/audio/sfx.gd").play(w, "gather", P.pos + Vector3(0, 1, 0)) # scripts/audio/sfx.gd
		deplete(w, "bush", int(tg.o.i))
	elif k == "water":
		P.water = minf(100, P.water + 30)
		w.msg("Has bebido agua")
		load("res://scripts/audio/sfx.gd").play(w, "drink", P.pos + Vector3(0, 1.5, 0)) # scripts/audio/sfx.gd
		_burst(w, P.pos + Vector3(0, 0.3, 0), "#7fd0ff")
	elif k == "fire":
		use_fire(w, tg.o)


## chest branch of interact()
static func open_chest(w, c: Dictionary) -> void:
	var P = w.P
	if not chest_ready(w, c):
		w.msg("Este cofre está vacío por ahora")
		return
	P.chest[int(c.i)] = now_ms(w) + CHEST_MS
	c.open = true # lid.rotation.x=-1.9 (refreshChests: open while !chestReady)
	load("res://scripts/audio/sfx.gd").play(w, "chest_open", Vector3(c.x, c.y + 0.5, c.z)) # scripts/audio/sfx.gd
	var got: Array = []
	for _k in 3:
		var e: Array = CHEST_POOL[int(randf() * CHEST_POOL.size())]
		var it: String = e[0]
		var n: int = int(e[1]) + int(randf() * (int(e[2]) - int(e[1]) + 1))
		P.inv[it] += n
		got.append("%d %s" % [n, Ref.item_name(it).to_lower()])
	_combat().gain_xp(w, 40)
	load("res://scripts/sim/neutrals.gd").chest_opened(w, c) # robar en un asentamiento neutral: aviso y, si repites, enfado
	w.msg("Cofre: " + ", ".join(got))
	_burst(w, Vector3(c.x, c.y + 1, c.z), "#ffd84a")
	_combat().q_event(w, "chest")


## refreshChests(): lid state of every chest from P.chest (after loading a save / time passing)
static func refresh_chests(w) -> void:
	for c in w.chests:
		c.open = not chest_ready(w, c)


## fire branch of interact(): set respawn point, roast all raw meat
static func use_fire(w, f: Dictionary) -> void:
	var P = w.P
	P.spawn = [f.x, f.y, f.z]
	if P.inv.carne > 0:
		var n: int = P.inv.carne
		P.inv.asado += n
		P.inv.carne = 0
		w.msg("Has asado %d de carne · reapareces aquí" % n)
	else:
		w.msg("Reaparecerás junto a esta hoguera")


# ---------------- windows (state only) ----------------
static func ui(w) -> String:
	return String(w.get_meta("ui", ""))


## function openInv()
static func open_inv(w) -> void:
	w.ui_open = true
	w.set_meta("ui", "inv")
	if not w.has_meta("iv_tab"):
		w.set_meta("iv_tab", "bag")


## function closeInv() / closeQuest()
static func close_ui(w) -> void:
	w.ui_open = false
	w.set_meta("ui", "")


## function openQuest(): opens the quest window and fills meta "quest_view" (see quest_view()).
static func open_quest(w) -> void:
	w.set_meta("quest_src", "") # "tablon": the dungeon bounty board uses this window (dungeon_sim.gd)
	w.ui_open = true
	w.set_meta("ui", "quest")
	w.set_meta("quest_view", quest_view(w))


## Text of the quest window (openQuest's #qbody), for the HUD to draw.
static func quest_view(w) -> Dictionary:
	if String(w.get_meta("quest_src", "")) == "tablon":
		return load("res://scripts/sim/dungeon_sim.gd").board_view(w)
	var P = w.P
	var Q = _combat().cur_quest(w)
	var nq: int = Ref.t("QUESTS").size()
	var rew: Array = []
	for k in Q.rew:
		rew.append("%d %s" % [int(Q.rew[k]), Ref.item_name(k).to_lower()])
	var greet: String
	if P.q.done:
		greet = "¡Lo has conseguido! Toma tu recompensa, te la has ganado."
	elif P.q.i == 0 and P.q.n == 0:
		greet = "Bienvenida, aprendiz. Este mundo está lleno de peligros… y de maravillas. Empieza por lo básico."
	else:
		greet = "Sigue así. El mundo necesita magos valientes."
	var rs := ", ".join(rew)
	return {
		"greet": "«" + greet + "»",
		"t": String(Q.t), "d": String(Q.d),
		"progress": "Progreso: %d/%d" % [int(P.q.n), int(Q.n)],
		"reward": "Recompensa: %d XP%s" % [int(Q.xp), (" · " + rs) if rs != "" else ""],
		"footer": "Misión %d%s" % [mini(int(P.q.i) + 1, nq), (" de %d" % nq) if P.q.i < nq else " · contratos sin fin"],
		"can_turn_in": bool(P.q.done),
	}


## #qdone button: turnIn() then openQuest() again (the reference re-opens the window).
static func quest_turn_in(w) -> void:
	if String(w.get_meta("quest_src", "")) == "tablon":
		load("res://scripts/sim/dungeon_sim.gd").board_turn_in(w)
		return
	_combat().turn_in(w)
	if ui(w) == "quest":
		open_quest(w)


# ---------------- eating and items ----------------
## USE table effects (mundo.html:1631-1638) and equip (1639); returns the message.
# ---------------- items: one implementation, in inventory_ops.gd (useItem / eat / unequip) ----------------
static var _c_inv = null


static func _inv():
	if _c_inv == null:
		_c_inv = load("res://scripts/sim/inventory_ops.gd")
	return _c_inv


static func can_use(k: String) -> bool:
	return _inv().can_use(k)


## function useItem(k)
static func use_item(w, k: String) -> void:
	_inv().use_item(w, k)


## function eat()  (key R)
static func eat(w) -> void:
	_inv().eat(w)


## function unequip(s)
static func unequip(w, s: String) -> void:
	_inv().unequip(w, s)
