## Creatures: mkMob, zoneLvl, rollRar, updateMobs (wild + tamed branches), updateBoss, spawnTick
## (mundo.html ~897-907, ~951-968, ~2027-2141). Entities are Dictionaries mirroring the JS objects;
## `pos` replaces o.g.position and `rot_y` replaces o.g.rotation.y.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Gob := preload("res://scripts/sim/goblin_ai.gd")
const Duel := preload("res://scripts/sim/duel.gd")
const Civs := preload("res://scripts/sim/civs.gd") # mercados: zona neutral
const TownFolk := preload("res://scripts/sim/town_folk.gd") # peaceful townsfolk of the Salón de la Colina
const Neutrals := preload("res://scripts/sim/neutrals.gd") # razas neutrales con el jugador: no te eligen objetivo
const NpcAI := preload("res://scripts/sim/npc_ai.gd") # armed humanoids: duel tactics, morale, horns, perception
const Capture := preload("res://scripts/sim/capture.gd") # knockout, drag, prison
const Wildlife := preload("res://scripts/sim/wildlife.gd") # wolf packs, deer herds, bears (not in the reference)
const Roam := preload("res://scripts/sim/flyer_roam.gd") # vuelo libre y PNJ como presa de wyvern y dragón
const Flyers := preload("res://scripts/sim/flyers.gd") # wyvern / black dragon flight + fire breath (not in the reference)
const Roles := preload("res://scripts/sim/creature_roles.gd") # size by level, stalkers / ambushers / territorial (not in the reference)
const DuelAI := preload("res://scripts/sim/duel_ai.gd") # swordsmen duel like Oathless (melee.gd rules)
const Tactics := preload("res://scripts/sim/tactics.gd") # unreachable targets: cover / detours; camp sieges (not in the reference)
const Reach := preload("res://scripts/sim/reach.gd") # vertical melee reach vs flying targets (not in the reference)
const Brains := preload("res://scripts/sim/npc_brains.gd") # potions, beasts that surround / back off, town panic (not in the reference)
# Rendimiento: antes cada uso era un load() (≈1 µs) por criatura y fotograma; ahora son constantes.
const L_BOAR_RIDERS := preload("res://scripts/sim/boar_riders.gd")
const L_CAPTIVE_ECON := preload("res://scripts/sim/captive_econ.gd")
const L_FOX_GUARDIAN := preload("res://scripts/sim/fox_guardian.gd")
const L_HORSE_RIDERS := preload("res://scripts/sim/horse_riders.gd")
const L_HORSES := preload("res://scripts/sim/horses.gd")
const L_NPC_LIFE := preload("res://scripts/sim/npc_life.gd")
const L_PET_ORDERS := preload("res://scripts/sim/pet_orders.gd")
const L_PETS := preload("res://scripts/sim/pets.gd")
const L_RACE_WARS := preload("res://scripts/sim/race_wars.gd")
const L_RETALIATION := preload("res://scripts/sim/retaliation.gd")
const L_SHADOW_RIDERS := preload("res://scripts/sim/shadow_riders.gd")
const L_SHADOW_WYVERNS := preload("res://scripts/sim/shadow_wyverns.gd")
const L_SIEGE := preload("res://scripts/sim/siege.gd")
const WolfAmbush := preload("res://scripts/sim/wolf_ambush.gd")
const L_WOLF_RIDERS := preload("res://scripts/sim/wolf_riders.gd")
const L_WYVERN_SCREAM := preload("res://scripts/sim/wyvern_scream.gd")


## rollW=w=>{let s=sum,r=rnd()*s;for(i){r-=w[i];if(r<0)return i}return 0}
static func roll_w(w, weights: Array) -> int:
	var s := 0.0
	for x in weights:
		s += float(x)
	var r: float = w.r() * s
	for i in weights.size():
		r -= float(weights[i])
		if r < 0:
			return i
	return 0


static func roll_rar(w) -> int:
	return int(w.P.adm.rar) if w.P.adm.rar >= 0 else roll_w(w, Ref.t("RAR_W"))


## function zoneLvl(x,z)
static func zone_lvl(w, x: float, z: float) -> int:
	var d := JS.hypot(x, z)
	var l := 1.0 + maxf(0, d - 35) / 14.0
	if Terrain.biome(x, z) != "pradera":
		l += 3
	l += maxf(0, Terrain.height(x, z) - 20) / 6.0
	if Terrain.planta != 1: # plantas.gd: cada planta suma sus niveles (la 1 queda como la referencia)
		var pl: int = int(load("res://scripts/world/plantas.gd").info().lvl)
		return int(JS.clampf_js(JS.js_round(l + pl + (w.r() - 0.5) * 3), 1, 60 + pl))
	return int(JS.clampf_js(JS.js_round(l + (w.r() - 0.5) * 3), 1, 60))


## The reference mob stat formula (verbatim expressions, also checked by tests/parity):
## hp=Math.round(def.hp*(def.boss?1:(1+(L-1)*.11)*RR.hp)); dm=def.dmg*(def.boss?1:(1+(L-1)*.07)*RR.dmg);
## xpv=Math.round(def.xp*(def.boss?1:(1+(L-1)*.15)*RR.xp))
static func mob_stats(def: Dictionary, L: int, RR: Dictionary) -> Dictionary:
	var boss: bool = def.has("boss") and def.boss
	var hp := JS.js_round(float(def.hp) * (1.0 if boss else (1 + (L - 1) * 0.11) * float(RR.hp)))
	var dm := float(def.dmg) * (1.0 if boss else (1 + (L - 1) * 0.07) * float(RR.dmg))
	var xpv := JS.js_round(float(def.xp) * (1.0 if boss else (1 + (L - 1) * 0.15) * float(RR.xp)))
	return {"hp": hp, "dm": dm, "xpv": xpv}


## function mkMob(kind,x,z,id,opt={})
static func mk_mob(w, kind: String, x: float, z: float, id = null, opt: Dictionary = {}) -> Dictionary:
	var def: Dictionary = Ref.mob(kind)
	var boss: bool = def.has("boss") and def.boss
	var L: int
	if boss:
		L = int(def.get("lvl", 1))
	elif opt.get("lvl", 0):
		L = int(opt.lvl)
	elif w.P.adm.ml:
		L = int(w.P.adm.ml)
	else:
		L = zone_lvl(w, x, z)
	var Rr: int = 0 if boss else (int(opt.rar) if opt.get("rar") != null else roll_rar(w))
	var RR: Dictionary = Ref.t("RARS")[Rr]
	var sc: float = float(def.get("sc", 1)) * float(RR.sc)
	var y := Terrain.ground(x, z) + (1.0 if kind == "espectro" else 0.0)
	var rot: float = w.r() * 6.28
	var s := mob_stats(def, L, RR)
	var o := {
		"id": id if id != null else w.uid(), "kind": kind, "pos": Vector3(x, y, z), "rot_y": rot, "vscale": sc,
		"col": def.col, "hp": s.hp, "max": s.hp, "dead": 0.0, "flash": 0.0, "kx": 0.0, "kz": 0.0, "vx": 0.0, "vz": 0.0,
		"vy": 0.0, "y": 0.0, "slow": 0.0, "bar_t": 0.0, "wob": w.r() * 6, "cy": float(def.cy) * sc, "r": float(def.r) * sc,
		"sc": sc, "atk": 1 + w.r(), "wt": 0.0, "wh": 0.0, "wmove": false, "angry": 0.0, "mv": 0.0, "face": rot, "pose": 0,
		"pose_t": 0.0, "st": "walk", "lvl": L, "rar": Rr, "dm": s.dm, "xpv": s.xpv, "gob": def.has("gob"),
		"tame": false, "owner": null, "ridden": false, "gone": false, "boss": boss, "camp": null, "perch": null,
		"burn": null, "poi": 0, "poi_t": 0.0, "poi_d": 0.0, "b_acc": 0.0, "fade": 0.0,
	}
	if boss:
		o.home = {"x": x, "z": z}
		o.fight = false
	if w.fauna:
		Roles.on_spawn(w, o, opt) # tamaño por nivel y papel (creature_roles.gd)
	w.ents.append(o)
	return o


static func remove_ent(w, o: Dictionary) -> void:
	if String(o.get("kind", "")) == "wyvern_gris" and bool(o.get("swy", false)) and load("res://scripts/net/coop.gd").auth(w):
		var r = w.find_ent(String(o.get("swrider", "")))
		if float(o.get("hp", 1.0)) <= 0.0 or float(o.get("hp", 1.0)) < float(o.get("max", 1.0)) * 0.35:
			L_SHADOW_WYVERNS.fall(w, o, r)
		elif r != null:
			r.gone = true
			w.ents.erase(r) # fuera de zona: los dos se desmaterializan sin caída ni aviso
	o.gone = true
	w.ents.erase(o)


## function targetFor(o)
static func target_for(w, o: Dictionary) -> Array:
	if o.get("aurora_duel", false):
		for q in w.plist_all():
			if q.alive and q.get("local", false):
				return [q, o.pos.distance_to(q.pos)]
	var best = null
	var bd := 1e9
	for q in w.targets():
		if not q.alive or JS.hypot(q.pos.x, q.pos.z) < Terrain.PLAZA + 3 or w.near_fire(q.pos.x, q.pos.z, 6) or Civs.in_safe(w, q.pos.x, q.pos.z, 2):
			continue
		var d := JS.hypot(q.pos.x - o.pos.x, q.pos.z - o.pos.z)
		if d < bd:
			bd = d
			best = q
	return [best, bd]


static func owner_of(w, o: Dictionary):
	var cn = load("res://scripts/net/coop.gd").of(w)
	if cn:
		return cn.owner_of(o)
	if o.owner == "host":
		var P = w.P
		return {"pos": P.pos, "alive": P.dead <= 0, "lvl": P.lvl, "pb": P.bonus.pet, "local": true}
	return null


## Tamed mounts that never go hunting on their own: they follow you and carry you (user: a tamed horse
## should not attack).
const CALM_PETS := ["caballo", "corcel_sombrio"]


static func _is_pet_prey(e: Dictionary) -> bool:
	var k: String = e.kind
	if e.get("folk", false): # peaceful townsfolk (town_folk.gd)
		return false
	if k == "zorro_nueve_colas": # tus mascotas no provocan al guardián si está tranquilo
		return bool(e.get("fight", false))
	if Neutrals._calm_pet_target(e) and e.angry <= 0: # tus mascotas no cazan a colina, elfos ni enanos tranquilos
		return false
	if k == "lobo" or k == "espectro" or k == "arana" or k == "escorpion" or e.boss or e.angry > 0:
		return true
	return Ref.mob(k).has("gob")


## function updateMobs(dt,t)
## Water (surface at y 0). Creatures used to treat ground below -0.4 as a wall, so rivers and lakes cut the
## map into islands nobody left. Now anyone with somewhere to be (a target, an owner, a march, a patrol, a
## home to return to) wades and swims across at SWIM_SP. An idle wanderer still turns back at deep water,
## so herds do not drift into lakes, but it may wade the shallows.
const WADE := -0.4
const DEEP := -1.2
const SWIM_SP := 0.55

static func swims(o: Dictionary, tgt, g: float) -> bool:
	if g >= DEEP:
		return true # shallows: anyone wades
	if tgt != null or o.tame or o.has("rec") or o.has("rwp") or bool(o.get("sgx", false)):
		return true
	if String(o.get("bond", "")) != "" or String(o.get("cap", "")) != "":
		return true
	return false

static func swim_sink(o: Dictionary) -> float:
	return clampf(float(o.get("cy", 0.8)) * 1.1, 0.35, 1.3)

## AI level of detail (performance; only when w.ai_lod, which main.gd turns on, so unit tests step every mob every
## call): a creature farther than LOD_R[i] metres from every player thinks every LOD_K[i]-th frame, with the dt it
## skipped added up (capped at LOD_DT_MAX). Bosses, pets, recruits, held captives and siege ranks always run.
## A busy creature (_lod_busy: engaged, angry, alert, noticing you, just hit, hunting, stunned, winding up a blow) keeps the
## closer-grained LOD_BUSY_R / LOD_BUSY_K, so anything fighting within 55 m runs every frame. main.gd draws a skipped
## creature where its velocity would have taken it (o.ldt), so the coarser steps do not show as stutter.
const LOD_R := [22.0, 50.0, 100.0, 170.0] # (antes 30/80/160 con 2/4/6: una criatura tranquila a 22 m ya no piensa cada fotograma)
const LOD_K := [2, 3, 5, 8]
const LOD_BUSY_R := [55.0, 110.0]
const LOD_BUSY_K := [2, 4]
const LOD_DT_MAX := 0.2
static var _lod_n := 0


static func _lod_busy(o: Dictionary) -> bool:
	return bool(o.get("eng", false)) or float(o.get("angry", 0.0)) > 0 or int(o.get("aws", 0)) > 0 \
		or float(o.get("flash", 0.0)) > 0 or o.get("prey") != null or float(o.get("stun", 0.0)) > 0 \
		or float(o.get("wind", 0.0)) > 0 or float(o.get("ntc", 0.0)) > 0


static func _lod_k(o: Dictionary, pls: Array) -> int:
	if o.has("wolf_lunge") or o.boss or o.tame or o.has("rec") or String(o.get("cap", "")) != "" or o.has("sg") or o.has("sgh") or o.has("sgf"):
		return 1
	var d2 := 1e18
	for pp in pls:
		d2 = minf(d2, (pp as Vector3).distance_squared_to(o.pos))
	var busy := _lod_busy(o)
	var R: Array = LOD_BUSY_R if busy else LOD_R
	var K: Array = LOD_BUSY_K if busy else LOD_K
	var k := 1
	for i in R.size():
		if d2 > R[i] * R[i]:
			k = K[i]
	return k


static func update_mobs(w, dt0: float, t: float) -> void:
	var night: bool = w.is_night()
	if w.P.adm.noai:
		for o in w.ents:
			if not o.gone and o.kind != "golem":
				if o.has("wolf_behavior"): WolfAmbush.cancel(o)
				o.flash = maxf(0, o.flash - dt0)
				o.bar_t -= dt0
				o.mv = 0
		return
	Tactics.frame(w, dt0) # nav grids within a frame budget + camp siege check (tactics.gd)
	var lod: bool = bool(w.get("ai_lod"))
	var edge_x := Terrain.half_x() - 12.
	var edge_z := Terrain.half_z() - 12.
	var pls: Array = []
	_lod_n += 1 # también sin LOD: el reloj de revisión de las criaturas quietas
	if lod:
		pls.append(w.P.pos)
		for q in w.plist():
			if not q.get("local", false):
				pls.append(q.pos)
	for o in w.ents.duplicate():
		if o.gone or o.kind == "golem" or o.get("oso_primordial",false):
			continue
		if o.has("dg"): # dungeon creatures move in dungeon_sim.gd
			continue
		Neutrals.ctx = o if Neutrals.applies(w, o) else null # plist() oculta al jugador a las razas neutrales
		var dt := dt0
		if lod:
			var lk := _lod_k(o, pls)
			if lk > 1 and (_lod_n + absi(String(o.id).hash())) % lk != 0:
				o.ldt = float(o.get("ldt", 0.0)) + dt0
				continue
			dt = minf(LOD_DT_MAX, dt0 + float(o.get("ldt", 0.0)))
			o.ldt = 0.0
		Combat.status_tick(w, o, dt)
		if o.gone:
			continue
		if String(o.get("cap", "")) != "": # knocked out / dragged / caged (capture.gd owns its position)
			if o.has("wolf_behavior"): WolfAmbush.cancel(o)
			Capture.ent_held_tick(w, o, dt, t)
			continue
		if o.boss:
			update_boss(w, o, dt, t)
			continue
		var def: Dictionary = Ref.mob(o.kind)
		var gp: Vector3 = o.pos
		var jawed: bool = o.kind == "lobo" or o.kind == "jabali" or o.kind == "orco" or o.kind == "orco_jefe"
		o.atk -= dt
		o.flash = maxf(0, o.flash - dt)
		o.slow = maxf(0, o.slow - dt)
		o.bar_t -= dt
		o.angry = maxf(0, o.angry - dt)
		if not o.tame:
			Duel.tick_mob(w, o, dt) # stun timers + wind-up telegraph of timed blows (duel.gd)
		elif o.has("stun") and float(o.stun) > 0: # mascotas y reclutas también se recuperan del aturdimiento (antes se quedaban quietos para siempre)
			o.stun = maxf(0, float(o.stun) - dt)
		var npc: bool = NpcAI.drives(o)
		if npc and not Duel.is_stunned(o):
			NpcAI.perceive(w, o, dt) # vision cone, line of sight, hearing → o.aws (npc_ai.gd)
		if String(o.get("wrides", "")) != "": # orco o goblin montado en un lobo corrupto (wolf_riders.gd)
			L_WOLF_RIDERS.rider_tick(w, o, dt, t)
			continue
		if String(o.get("hrides", "")) != "": # jinetes de caballos (horse_riders.gd)
			L_HORSE_RIDERS.rider_tick(w, o, dt)
			if o.has("bm"): # en batalla pelea desde la silla: su IA a pie no corre
				continue
		if String(o.get("swr", "")) != "": # jinete de la Torre montado en un wyvern gris
			L_SHADOW_WYVERNS.rider_tick(w, o, dt, t)
			continue
		if String(o.get("rides", "")) != "": # dwarf rider in the saddle of an armoured boar (boar_riders.gd)
			L_BOAR_RIDERS.rider_tick(w, o, dt, t)
			continue
		if String(o.get("srd", "")) != "": # spectral rider in the saddle of a shadow steed (shadow_riders.gd)
			L_SHADOW_RIDERS.rider_tick(w, o, dt, t)
			continue
		if jawed and o.pose_t > 0:
			o.pose_t = maxf(0, o.pose_t - dt)
			if not o.pose_t:
				o.pose = 0
		if o.has("wolf_behavior") and (not WolfAmbush.enabled(w,o) or Duel.is_stunned(o)):
			WolfAmbush.cancel(o)
		if String(o.get("wolf_behavior",""))=="stalk":
			o.erase("wolf_behavior")
			if int(o.pose)==8:
				o.pose=0
		var tgt = null
		var mx := 0.0
		var mz := 0.0
		var sp := 0.0
		var pet_face := false
		var d := 0.0
		# race wars / hill-town recruits (race_wars.gd, recruits.gd): [mx, mz, sp, tgt, face] or null (own AI)
		# vida propia de los PNJ (npc_life.gd): necesidades, objetivos, monturas que esperan, espías; null = su IA
		var life_r = L_NPC_LIFE.ctl(w, o, dt, t) if (o.has("lf") or o.has("ltie")) and not o.tame and not Duel.is_stunned(o) else null
		var peon := String(o.get("bond", "")) == "peon"
		var returning := String(o.get("bond", "")) == "returning"
		var passive := peon or returning or String(o.get("bond", "")) == "esclavo" or String(o.get("exile", "")) != ""
		# A camp worker (captive_econ.gd) works. A conquest slave or exile still just stands or walks away.
		# A siege body keeps its rank (siege.gd). o.sgx means that steer is the whole step.
		var sg_r = null
		if not peon and (o.has("sg") or o.has("sgh") or o.has("sgf")):
			sg_r = L_SIEGE.ai(w, o, dt, t)
		var rwr = null
		if peon or returning:
			rwr = L_CAPTIVE_ECON.steer(w, o, dt)
		elif passive:
			rwr = L_RACE_WARS.survivor_steer(w, o, dt)
		elif sg_r is Array:
			rwr = sg_r
		elif life_r == null and (o.has("rec") or o.has("rwp") or o.has("rwd") or o.has("rwg")) and (o.tame or not Duel.is_stunned(o)):
			rwr = L_RACE_WARS.ai(w, o, dt, t, night)
		if peon or returning:
			life_r = null # a worker does not live their own agenda
		if life_r is Array and life_r.size() >= 4:
			mx = life_r[0]
			mz = life_r[1]
			sp = life_r[2]
			pet_face = bool(life_r[3])
			o.eng = false
		elif rwr is Array and rwr.size() >= 5:
			mx = rwr[0]
			mz = rwr[1]
			sp = rwr[2]
			tgt = rwr[3]
			pet_face = bool(rwr[4])
			o.eng = tgt != null
			gp = o.pos # a recruit may have been teleported to his owner
		elif o.has("rec"):
			pass # recruit whose AI failed this frame: stands still (never the pet branch: no TAME entry)
		elif o.tame:
			var ow = owner_of(w, o)
			if ow == null:
				remove_ent(w, o)
				continue
			if o.ridden:
				o.pos = ow.pos
				o.vx = 0.0; o.vz = 0.0; o.kx = 0.0; o.kz = 0.0
				o.hp = minf(o.max, o.hp + 2 * dt)
				continue
			var dw := JS.hypot(ow.pos.x - gp.x, ow.pos.z - gp.z)
			# the owner's order (pet_orders.gd): seg is the reference's behaviour below
			var PO = L_PET_ORDERS
			var po: Dictionary = PO.plan(w, o, ow)
			if dw > 45 and po.tele:
				var a: float = w.r() * 6.28
				gp = Vector3(ow.pos.x + sin(a) * 2, 0, ow.pos.z + cos(a) * 2)
				gp.y = Terrain.ground(gp.x, gp.z)
			var best = po.tgt
			var bd := 22.0
			var near_c: bool = dw < 30 or po.hold != null
			if best == null and near_c and not (o.kind in CALM_PETS):
				for e in w.ents:
					if e == o or e.tame or e.dead or e.gone or e.kind == "golem":
						continue
					if not _is_pet_prey(e):
						continue
					var ex: float = e.pos.x
					var ez: float = e.pos.z
					if not PO.wants(po, e):
						continue
					var dd := JS.hypot(ex - gp.x, ez - gp.z)
					if dd < bd:
						bd = dd
						best = e
			if best:
				var dx: float = best.pos.x - gp.x
				var dz: float = best.pos.z - gp.z
				var l := JS.hypot(dx, dz)
				if l == 0:
					l = 1
				var reach: float = o.r + best.r * 0.75 + 0.5
				o.face = atan2(dx, dz)
				pet_face = true
				if l > reach:
					sp = float(def.spd) * 1.2
					mx = dx / l
					mz = dz / l
				if l < reach + 0.9 and o.atk <= 0:
					o.atk = float(def.cd) * 0.8
					if jawed:
						o.pose = 1
						o.pose_t = 0.36
					var tdm: float = L_PETS.pet_damage(o.kind, ow.lvl, ow.pb)
					Combat.hurt(w, best, tdm, "", dx / l * 3, dz / l * 3, 0.0, o)
			elif po.hold != null: # esperar aquí: back to the spot, then stand there
				o.hp = minf(o.max, o.hp + 3 * dt)
				var hp3: Vector3 = po.hold
				var dh := JS.hypot(hp3.x - gp.x, hp3.z - gp.z)
				if dh > PO.HOLD_SLACK:
					sp = minf(float(def.spd) * (1.2 if dh > 10 else 0.8), dh + 0.5)
					mx = (hp3.x - gp.x) / dh
					mz = (hp3.z - gp.z) / dh
			else:
				o.hp = minf(o.max, o.hp + 3 * dt)
				if dw > 4:
					var dx2: float = ow.pos.x - gp.x
					var dz2: float = ow.pos.z - gp.z
					# a calm trot after you; only far behind do they run (user: pets were too fast)
					sp = minf(float(def.spd) * (1.5 if dw > 14 else 0.9), (dw - 3.0) * 1.0 + 1.0)
					if po.run: # volver a mí: at a run all the way
						sp = maxf(sp, float(def.spd) * 1.5)
					mx = dx2 / dw
					mz = dz2 / dw
		elif Duel.is_stunned(o):
			# staggered / kicked / guard broken (duel.gd): no AI, no attacks, only knockback
			o.sw = 0.0
			o.eng = true
			if o.get("gob", false):
				o.pose = 0
		else:
			if o.kind == "espectro" and not night:
				o.fade += dt
				if o.fade > 1.5:
					w.fx({"k": "die", "p": gp + Vector3(0, 1, 0), "c": o.col})
					remove_ent(w, o)
					continue
			if WolfAmbush.committed(o):
				var wb: Array=WolfAmbush.step(w,o,dt)
				mx=wb[0]
				mz=wb[1]
				sp=wb[2]
				pet_face=wb[3]
			elif o.get("folk", false): # townsfolk of the Salón de la Colina: walk between spots, never attack
				var fr: Array = TownFolk.ai(w, o, dt)
				mx = fr[0]
				mz = fr[1]
				sp = fr[2]
				o.eng = false
				o.pose = 0
			elif w.fauna and Roles.drives(w, o): # acechadores, emboscados, solitarios, territoriales (creature_roles.gd)
				var rr: Array = Roles.ai(w, o, dt, t, night)
				mx = rr[0]
				mz = rr[1]
				sp = rr[2]
				pet_face = rr[3]
			elif w.fauna and Wildlife.drives(o): # lobos en manada, rebaños de ciervos, osos (wildlife.gd)
				var wr: Array = Wildlife.ai(w, o, dt, t, night)
				mx = wr[0]
				mz = wr[1]
				sp = wr[2]
				pet_face = wr[3]
			elif o.kind == "lobo_corrupto" and L_WOLF_RIDERS.drives(o): # montura corrupta (wolf_riders.gd)
				var lr: Array = L_WOLF_RIDERS.ai(w, o, dt, t)
				mx = lr[0]
				mz = lr[1]
				sp = lr[2]
				pet_face = lr[3]
			elif o.kind == "jabali_acorazado" and L_BOAR_RIDERS.drives(o): # dwarf cavalry (boar_riders.gd)
				var br: Array = L_BOAR_RIDERS.ai(w, o, dt, t)
				mx = br[0]
				mz = br[1]
				sp = br[2]
				pet_face = br[3]
			elif o.kind == "corcel_sombrio" and L_SHADOW_RIDERS.drives(o): # shadow riders (shadow_riders.gd)
				var sr: Array = L_SHADOW_RIDERS.ai(w, o, dt, t)
				mx = sr[0]
				mz = sr[1]
				sp = sr[2]
				pet_face = sr[3]
			elif L_HORSE_RIDERS.drives(o): # patrulla montada (horse_riders.gd)
				var hr: Array = L_HORSE_RIDERS.ai(w, o, dt)
				mx = hr[0]
				mz = hr[1]
				sp = hr[2]
				pet_face = hr[3]
			elif bool(o.get("swy", false)): # la montura de la Torre sigue shadow_wyverns.gd, no caza al jugador
				o.eng = false
			elif def.has("gob"):
				var res: Array = Gob.gob_ai(w, o, dt, t, night)
				if res[3] != null and Brains.is_ranged(o): # archers / shamans: keep their distance, sidestep after a shot (npc_brains.gd)
					var rg: Array = Brains.ranged(w, o, res[3], dt)
					res[0] = rg[0]
					res[1] = rg[1]
					res[2] = rg[2]
				mx = res[0]
				mz = res[1]
				sp = res[2]
				tgt = res[3]
				o.eng = tgt != null # engaged: sword mobs may guard (duel.gd)
				o.pose = 1 if o.st == "slam" else (1 if o.get("sw", 0.0) > 0.05 else (2 if o.get("aim", false) else 0))
				if not tgt and sp < 0.3:
					pet_face = true
			else:
				var tf := target_for(w, o)
				var q = tf[0]
				d = tf[1]
				var RNG := {"lobo": 36.0 if night else 24.0, "espectro": 40.0, "oso": 16.0 if night else 14.0, "arana": 28.0, "escorpion": 22.0, "orco": 20.0, "orco_jefe": 22.0}
				if o.kind == "ciervo" or (o.kind == "caballo" and L_HORSES.spooked(o, q, d, dt)): # wild horses bolt (horses.gd)
					if q and (d < 16 or o.angry > 0 or o.kind == "caballo") and d < 60:
						var dx3: float = gp.x - q.pos.x
						var dz3: float = gp.z - q.pos.z
						var l3 := JS.hypot(dx3, dz3)
						if l3 == 0:
							l3 = 1
						mx = dx3 / l3
						mz = dz3 / l3
						sp = float(def.spd)
						o.wt = 0.0
				elif q:
					# humanoids notice you through npc_ai.gd perceive (angry while alert); animals by range,
					# shorter against a sneaking player
					var rmul: float = (0.0 if o.has("aws") else 1.0) if npc else NpcAI.animal_sense(w, q)
					# 3D, looking up costs (reach.gd): a high, far flyer is lost
					var dv: float = Reach.sight_dist(gp + Vector3(0, float(o.cy), 0), q.pos + Vector3(0, 0.9, 0))
					# Busy hunting an animal (o.prey): sight only lifts angry to 0.6. A blow sets 15.
					var hunting: bool = o.get("prey") != null and float(o.angry) <= 1.0
					if hunting and npc and int(o.get("aws", 0)) >= 2 and dv < NpcAI.HUNT_DROP_R:
						hunting = false # you walked right up to them: the hunt can wait
						o.prey = null
					# Animals take a moment to notice you (NpcAI.animal_notice: line of sight, height, a short delay)
					var rr: float = RNG.get(o.kind, 0.0) * rmul
					if not npc and rr > 0.0 and o.angry <= 0:
						rr *= NpcAI.high_mul(gp.y + float(o.cy), q.pos.y, Terrain.ground(q.pos.x, q.pos.z))
					var sees: bool = dv < rr and (npc or NpcAI.animal_notice(w, o, q, dv, rr, dt))
					if not npc and dv >= rr: # out of range: forgets slowly (animal_notice handles the in-range case)
						o.ntc = maxf(0.0, float(o.get("ntc", 0.0)) - dt)
					if not hunting and (sees or (o.angry > 0 and dv < 70)):
						tgt = q
				if (o.kind == "ciervo" or o.kind == "caballo") and sp > 0:
					pass
				elif tgt:
					var dx4: float = tgt.pos.x - gp.x
					var dz4: float = tgt.pos.z - gp.z
					var l4 := JS.hypot(dx4, dz4)
					if l4 == 0:
						l4 = 1
					o.face = atan2(dx4, dz4)
					if o.kind == "espectro":
						var want := 1.0 if d > 14 else (-1.0 if d < 8 else 0.0)
						var sw := 0.6 * sin(t * 0.7 + o.wob)
						mx = dx4 / l4 * want - dz4 / l4 * sw
						mz = dz4 / l4 * want + dx4 / l4 * sw
						sp = float(def.spd)
						if o.atk <= 0 and d < 32:
							o.atk = float(def.cd)
							var from := Vector3(gp.x, gp.y + 1.6, gp.z)
							var v: Vector3 = (Vector3(tgt.pos.x, tgt.pos.y + 1.1, tgt.pos.z) - from).normalized() * 14
							Combat.shoot_orb(w, from, v, "#b07aff", JS.js_round(o.dm if o.dm else 10.0))
					else:
						if d > o.r + 1:
							sp = float(def.spd)
						if d < o.r + 4.0 and Reach.out_of_reach(w, o, tgt):
							sp = 0.0 # flying out of reach: wait under it looking up (no circling)
						mx = dx4 / l4
						mz = dz4 / l4
						var may_bite := true
						if w.fauna and not npc and Brains.is_beast(o): # come in from its own side; badly hurt, back off (npc_brains.gd)
							var bs: Array = Brains.beast(w, o, dx4, dz4, l4, float(def.spd), o.r + 1.4, dt)
							mx = bs[0]
							mz = bs[1]
							may_bite = bs[3]
							if not may_bite:
								sp = bs[2]
						if may_bite and d < o.r + 1.4 and o.atk <= 0 and Reach.vertical_ok(o, tgt) and not (npc and DuelAI.owns(o)): # swordsmen: duel_ai.gd
							o.atk = float(def.cd)
							if jawed:
								o.pose = 1
								o.pose_t = 0.36
							var hd: float = (o.dm if o.dm else float(def.dmg)) * (0.75 if o.poi else 1.0)
							load("res://scripts/audio/sfx.gd").play(w, "creature", gp + Vector3(0, float(o.cy), 0), {"kind": String(o.kind), "what": "attack"}) # scripts/audio/sfx.gd
							var hres: String = Capture.mob_strike(w, o, tgt, hd, dx4 / l4, dz4 / l4) # may knock out (capture.gd)
							o.kx -= dx4 / l4 * 2
							o.kz -= dz4 / l4 * 2
							Duel.after_mob_hit(w, o, hres, dx4 / l4, dz4 / l4)
				else:
					o.wt -= dt
					if o.wt <= 0:
						o.wt = 2 + w.r() * 4
						o.wh = w.r() * 6.283
						o.wmove = w.r() < 0.6
					if o.wmove:
						mx = sin(o.wh)
						mz = cos(o.wh)
						sp = 1.5 if o.kind == "espectro" else 1.7
		if not WolfAmbush.committed(o) and not (life_r is Array) and not (o.has("rec") and rwr is Array): # tus hombres responden con su propia IA (recruits.gd); la represalia los dejaba plantados
			var retaliation: Array = L_RETALIATION.steer(w, o, dt)
			if retaliation.size() >= 4:
				mx = retaliation[0]
				mz = retaliation[1]
				sp = retaliation[2]
				tgt = retaliation[3]
				pet_face = true
		if life_r is Array:
			pass # npc_life.gd lleva o.af (dormido) y el paso tranquilo
		elif npc and not Duel.is_stunned(o) and not passive and not bool(o.get("sgx", false)): # circle / guard / dodge / flee / horn / drag (npc_ai.gd). A rank (o.sgx) already has its step.
			var pot = Brains.drink(w, o, tgt, dt) # wounded: back off and drink a potion (npc_brains.gd)
			if pot is Array:
				mx = pot[0]
				mz = pot[1]
				sp = pot[2]
			else:
				var st: Array = NpcAI.steer(w, o, tgt, mx, mz, sp, dt, t)
				mx = st[0]
				mz = st[1]
				sp = st[2]
				var ts: Array = Tactics.steer(w, o, tgt, mx, mz, sp, dt) # no bumping into walls: path / cover / siege slots
				mx = ts[0]
				mz = ts[1]
				sp = ts[2]
		elif npc:
			o.af = int(o.get("af", 0)) & NpcAI.AF_SLEEP
		var scr: Vector2 = L_WYVERN_SCREAM.flee_dir(o) # huye del chillido del wyvern
		if scr != Vector2.ZERO:
			if WolfAmbush.committed(o): WolfAmbush.cancel(o)
			mx = scr.x
			mz = scr.y
			sp = float(def.spd)
			o.face = atan2(mx, mz)
			o.atk = maxf(float(o.atk), 0.5)
		if o.slow > 0:
			sp *= 0.45
		if sp > 0.0 and o.kind != "espectro" and Terrain.ground(gp.x, gp.z) < WADE: # (sp = 0: da igual, y se ahorra leer el terreno)
			sp *= SWIM_SP # wading / swimming across a river or lake
		sp *= float(o.get("spm", 1.0)) # tamaño por nivel (creature_roles.gd)
		if not o.tame and not o.has("rec"):
			var reacting: bool = String(o.get("retaliate", "")) != "" and float(o.get("retaliate_t", 0.0)) >= float(w.T)
			sp *= maxf(float(w.mob_pace), 0.75) if reacting else w.mob_pace # no se ralentiza la respuesta al daño
		# Rescate de atascos: si intenta avanzar y el mundo le cancela el paso (muro, esquina, valla) durante ~0,8 s, rodea el
		# obstáculo girando ~75° hacia un lado durante ~0,9 s (y alterna el lado cada vez). No actúa pegado a su objetivo.
		if not WolfAmbush.committed(o) and float(o.get("blx", 0.0)) > 0.0:
			o.blx = float(o.blx) - dt
			var sd: float = float(o.get("sdir", 1.0))
			var nx: float = mx * 0.26 - mz * 0.97 * sd
			var nz: float = mz * 0.26 + mx * 0.97 * sd
			mx = nx
			mz = nz
			sp = sp if String(o.get("wolf_behavior",""))=="stalk" else maxf(sp, 0.6 * float(def.spd))
		var k := minf(1, dt * (26. if WolfAmbush.committed(o) else 6.))
		o.vx = JS.lerp_js(o.vx, mx * sp, k)
		o.vz = JS.lerp_js(o.vz, mz * sp, k)
		var ox := gp.x
		var oz := gp.z
		gp.x += (o.vx + o.kx) * dt
		gp.z += (o.vz + o.kz) * dt
		var kd := exp(-4 * dt)
		o.kx *= kd
		o.kz *= kd
		var dd2 := JS.hypot(gp.x, gp.z)
		if not o.tame and dd2 < Terrain.PLAZA + 6:
			gp.x *= (Terrain.PLAZA + 6) / dd2
			gp.z *= (Terrain.PLAZA + 6) / dd2
		if not o.tame:
			for f in w.fires:
				var fx_: float = gp.x - f.x
				var fz: float = gp.z - f.z
				var fd := JS.hypot(fx_, fz)
				if fd < 5 and fd > 0.01:
					gp.x = f.x + fx_ / fd * 5
					gp.z = f.z + fz / fd * 5
		# Rendimiento: una criatura quieta (sin velocidad ni empuje, en el suelo) no cambia de sitio, así que se salta
		# colisiones, terreno y cornisas; se comprueba entera una vez cada 8 pasos por si el mundo cambió bajo sus pies.
		var still: bool = absf(gp.x - ox) + absf(gp.z - oz) < 0.0001 and o.y == 0.0 and o.vy == 0.0 and o.perch == null and not o.get("swim", false) and o.kind != "espectro" \
				and (_lod_n + absi(String(o.id).hash())) % 8 != 0
		if not still:
			var p2: Vector2 = w.cols.push_out_xz(gp.x, gp.z, o.r * 0.7, gp.y, maxf(1.2, float(o.get("cy", 0.8)) * 2.0)) # collider heights (collision.gd)
			p2 = w.cols.push_boxes_xz(p2.x, p2.y, o.r * 0.7, gp.y, 1.5)
			gp.x = JS.clampf_js(p2.x, -edge_x, edge_x)
			gp.z = JS.clampf_js(p2.y, -edge_z, edge_z)
			var g_to: float = Terrain.ground(gp.x, gp.z)
			if o.kind != "espectro" and g_to < WADE and not swims(o, tgt, g_to):
				gp.x = ox
				gp.z = oz
				o.wh += PI
				o.vx *= -0.3
				o.vz *= -0.3
				g_to = Terrain.ground(gp.x, gp.z)
			o.swim = o.kind != "espectro" and g_to < WADE
			if o.kind != "espectro" and not o.swim: # landmark terraces (no invisible walls there): creatures keep to their level
				var feet: float = gp.y - o.y
				if w.cols.ledge_blocked(gp.x, gp.z, feet) or w.ground_at(gp.x, gp.z, feet) < feet - 1.2:
					gp.x = ox
					gp.z = oz
					o.wh += PI
					o.vx *= -0.3
					o.vz *= -0.3
			o.vy -= 20 * dt
			o.y = maxf(0, o.y + o.vy * dt)
			if o.y == 0:
				o.vy = 0.0
			if o.kind == "espectro":
				gp.y = JS.lerp_js(gp.y, maxf(Terrain.ground(gp.x, gp.z), 0) + 0.9 + sin(t * 2 + o.wob) * 0.25 + o.y, minf(1, dt * 3))
			elif o.swim:
				gp.y = maxf(Terrain.ground(gp.x, gp.z), -swim_sink(o)) + o.y # head and shoulders above the surface
			else:
				gp.y = w.ground_at(gp.x, gp.z, gp.y) + o.y
			if o.perch != null:
				gp = Vector3(o.perch.x, o.perch.y, o.perch.z)
				o.vx = 0.0; o.vz = 0.0; o.kx = 0.0; o.kz = 0.0
		var want_d: float = JS.hypot(o.vx + o.kx, o.vz + o.kz) * dt
		if want_d > 0.02 and o.perch == null and not still:
			var near_t: bool = tgt != null and tgt is Dictionary and tgt.has("pos") and JS.hypot(tgt.pos.x - gp.x, tgt.pos.z - gp.z) < float(o.r) + 2.5
			if not near_t and JS.hypot(gp.x - ox, gp.z - oz) < want_d * 0.25:
				o.blk = float(o.get("blk", 0.0)) + dt
				if float(o.blk) > 0.8:
					# cada intento seguido dura más (0,9 / 1,8 / 2,7 / 3,6 s) y sigue por el mismo lado, como quien bordea un muro;
					# tras el cuarto prueba el otro lado. Si pasan 8 s sin atascarse, vuelve a empezar.
					o.blk = 0.0
					var cnt: int = int(o.get("blc", 0)) + 1 if float(w.T) - float(o.get("blt", -99.0)) < 8.0 else 1
					o.blc = cnt
					o.blt = float(w.T)
					o.blx = 0.9 * minf(4.0, float(cnt))
					if cnt > 4:
						o.blc = 1
					if cnt % 4 == 0:
						o.sdir = -float(o.get("sdir", 1.0))
			else:
				o.blk = maxf(0.0, float(o.get("blk", 0.0)) - 2.0 * dt)
		o.pos = gp
		Civs.push_out(w, o) # las criaturas salvajes no entran en los mercados (zona neutral)
		o.mv = JS.hypot(o.vx, o.vz)
		if tgt or pet_face:
			o.rot_y += JS.wrap_a(o.face - o.rot_y) * minf(1, dt * 8)
		elif o.mv > 0.3:
			o.rot_y += JS.wrap_a(atan2(o.vx, o.vz) - o.rot_y) * minf(1, dt * 5)
	Neutrals.ctx = null


## function updateGolems(dt,t): practice golems stand still, take knockback, face the player, respawn after 14 s
static func update_golems(w, dt: float, _t: float) -> void:
	var P = w.P
	for o in w.ents:
		if o.kind != "golem":
			continue
		if o.dead:
			o.dead -= dt
			if o.dead <= 0:
				o.dead = 0.0
				o.hp = o.max
				o.y = 0.0
				o.pos = Vector3(o.home.x, Terrain.ground(o.home.x, o.home.z), o.home.z)
			continue # (petición del usuario) sin estallido mágico al reaparecer
		var gp: Vector3 = o.pos
		gp.x += o.kx * dt
		gp.z += o.kz * dt
		var kd := exp(-4 * dt)
		o.kx *= kd
		o.kz *= kd
		var p2: Vector2 = w.cols.push_out_xz(gp.x, gp.z, 0.8)
		gp.x = p2.x
		gp.z = p2.y
		o.vy -= 20 * dt
		o.y = maxf(0, o.y + o.vy * dt)
		if o.y == 0:
			o.vy = 0.0
		gp.y = Terrain.ground(gp.x, gp.z) + o.y
		o.pos = gp
		var dx: float = P.pos.x - gp.x
		var dz: float = P.pos.z - gp.z
		if JS.hypot(dx, dz) < 18:
			o.rot_y += JS.wrap_a(atan2(dx, dz) - o.rot_y) * minf(1, dt * (1.0 if o.slow > 0 else 3.0))
		Combat.status_tick(w, o, dt)
		o.flash = maxf(0, o.flash - dt)
		o.slow = maxf(0, o.slow - dt)
		o.bar_t -= dt


## function updateBoss(o,dt,t) — Lobo Alfa, Titán de Magma, Wyvern de Tormenta
static func update_boss(w, o: Dictionary, dt: float, t: float) -> void:
	if o.kind == "zorro_nueve_colas": # guardián tranquilo del santuario (fox_guardian.gd)
		L_FOX_GUARDIAN.tick(w, o, dt, t)
		return
	var def: Dictionary = Ref.mob(o.kind)
	var gp: Vector3 = o.pos
	var H0: Dictionary = o.home
	# El Dragón Negro vuela y ataca como el wyvern, con fuego carmesí.
	var fly: bool = o.kind == "wyvern" or o.kind == "dragon_negro"
	var bcol := "#ff2a3a" if o.kind == "dragon_negro" else "#ffe14a"
	o.flash = maxf(0, o.flash - dt)
	o.slow = maxf(0, o.slow - dt)
	if o.dead:
		o.dead -= dt
		if o.dead <= 0:
			o.dead = 0.0
			o.max = float(def.hp)
			o.hp = o.max
			o.pos = Vector3(H0.x, Terrain.ground(H0.x, H0.z), H0.z)
			o.st = "walk"
			o.pose = 0
		return
	o.atk -= dt
	o.ccd = o.get("ccd", 0.0) - dt
	var pick: Array = Roam.pick(w, o, H0) if fly else boss_target(w, o, H0) # los alados cazan por todo el mapa (flyer_roam.gd)
	var tgt = pick[0]
	var bd := 1e9 if tgt == null else JS.hypot(tgt.pos.x - gp.x, tgt.pos.z - gp.z)
	if fly and tgt and tgt.has("npc") and not o.fight: # presa PNJ: sin rugido ni vida nueva
		o.fight = true
		o.npcf = true
		o.atk = 1.5
		o.st = "walk"
	if tgt and (not o.fight or (o.get("npcf", false) and not tgt.has("npc"))):
		o.npcf = false
		o.fight = true
		o.max = JS.js_round(float(def.hp) * (1 + 0.6 * (w.plist_all().size() - 1)))
		o.hp = o.max
		w.fx({"k": "roar", "n": def.n, "x": gp.x, "z": gp.z})
		o.atk = 1.5
		o.howls = 0
		o.st = "walk"
	var mx := 0.0
	var mz := 0.0
	var sp := 0.0
	var enr: bool = o.hp < o.max * 0.5
	if not tgt:
		if o.fight:
			o.fight = false
			o.st = "walk"
			o.pose = 0
		if fly: # sin presa: patrulla, vuelve a la guarida y descansa (flyer_roam.gd)
			var rr: Array = Roam.hunger(w, o, dt, t)
			if rr.size() < 3:
				rr = Roam.roam(w, o, dt, t)
			mx = rr[0]
			mz = rr[1]
			sp = rr[2]
		else:
			var dx0: float = H0.x - gp.x
			var dz0: float = H0.z - gp.z
			var l0 := JS.hypot(dx0, dz0)
			if l0 > 2:
				mx = dx0 / l0
				mz = dz0 / l0
				sp = float(def.spd)
				o.face = atan2(dx0, dz0)
			if w.T - float(o.get("lhit", -1e9)) > 8.0: # PNJ cazándolo (npc_life.gd): no se cura en plena cacería
				o.hp = minf(o.max, o.hp + o.max * 0.08 * dt)
	else:
		var dx: float = tgt.pos.x - gp.x
		var dz: float = tgt.pos.z - gp.z
		var l := JS.hypot(dx, dz)
		if l == 0:
			l = 1
		var d := bd
		if fly: # wyvern y Dragón Negro (flyers.gd: vuelo, picados, aliento de fuego)
			var fr: Array = Flyers.tick(w, o, tgt, d, dt, t, enr)
			mx = fr[0]
			mz = fr[1]
			sp = fr[2]
		elif o.kind == "titan":
			if o.st == "slam":
				o.st_t -= dt
				o.pose = 1
				if o.st_t <= 0:
					o.st = "walk"
					o.pose = 0
					o.atk = 1.6 if enr else 2.4
					var R2 := 9.0
					for q in w.targets():
						if not q.alive:
							continue
						var qd2 := JS.hypot(q.pos.x - o.sx, q.pos.z - o.sz)
						if qd2 < R2 and q.pos.y - Terrain.ground(q.pos.x, q.pos.z) < 3:
							var qn2 := qd2 if qd2 else 1.0
							Combat.hit_target(w, q, 34 if enr else 28, (q.pos.x - o.sx) / qn2 * 2.2, (q.pos.z - o.sz) / qn2 * 2.2, "", o)
					w.fx({"k": "boom", "x": o.sx, "z": o.sz, "r": R2, "c": "#ff6a2b"})
			else:
				o.face = atan2(dx, dz)
				if d < 9 and o.atk <= 0:
					o.st = "slam"
					o.st_t = 0.8 if enr else 1.1
					o.sx = snappedf(gp.x + dx / l * 2.5, 0.01)
					o.sz = snappedf(gp.z + dz / l * 2.5, 0.01)
					w.fx({"k": "tele", "x": o.sx, "z": o.sz, "r": 9, "d": o.st_t, "c": "#ff3a1a"})
				elif d < 44 and o.atk <= 0:
					o.atk = 2.2 if enr else 3.2
					o.pose = 1
					o.pose_t = 0.45
					_fan(w, Vector3(gp.x, gp.y + o.cy + 1.4, gp.z), tgt, 5 if enr else 3, 0.17, 18, "#ff6a2b", 14)
				if d > 6:
					sp = float(def.spd) * (1.3 if enr else 1.0)
					mx = dx / l
					mz = dz / l
		else:
			if o.get("howls", 0) < 2 and o.hp < o.max * (0.33 if o.get("howls", 0) else 0.66):
				o.howls = o.get("howls", 0) + 1
				w.fx({"k": "howl", "x": gp.x, "z": gp.z})
				for i in 1 + o.howls:
					var a: float = w.r() * 6.28
					var wolf := mk_mob(w, "lobo", gp.x + sin(a) * 6, gp.z + cos(a) * 6)
					wolf.angry = 40.0
			if o.st == "wind":
				o.st_t -= dt
				o.pose = 1
				o.face = atan2(dx, dz)
				if o.st_t <= 0:
					o.st = "charge"
					o.st_t = 0.75
					o.cdx = dx / l
					o.cdz = dz / l
					o.hit_s = {}
					o.pose = 0
			elif o.st == "charge":
				o.st_t -= dt
				mx = o.cdx
				mz = o.cdz
				sp = 27
				o.face = atan2(mx, mz)
				for q in w.targets():
					if not q.alive or o.hit_s.has(q.id):
						continue
					if JS.hypot(q.pos.x - gp.x, q.pos.z - gp.z) < o.r + 1.2 and absf(q.pos.y - gp.y) < 3:
						o.hit_s[q.id] = true
						Combat.hit_target(w, q, 26 if enr else 22, o.cdx * 2.5, o.cdz * 2.5, "", o)
				if o.st_t <= 0:
					o.st = "walk"
					o.atk = 0.8
			else:
				o.face = atan2(dx, dz)
				if d < o.r + 2.2 and o.atk <= 0 and Reach.vertical_ok(o, tgt):
					o.atk = 0.9 if enr else 1.2
					Combat.hit_target(w, tgt, 20 if enr else 16, dx / l, dz / l, "", o)
				elif d > 7 and d < 32 and o.ccd <= 0 and o.atk <= 0:
					o.st = "wind"
					o.st_t = 0.6
					o.ccd = 3.0 if enr else 4.5
					w.fx({"k": "tele", "x": gp.x + dx / l * 8, "z": gp.z + dz / l * 8, "r": 2.6, "d": 0.6, "c": "#8ee8ff"})
				if d > o.r + 1.5:
					sp = float(def.spd) * (1.25 if enr else 1.0)
					mx = dx / l
					mz = dz / l
	if o.pose_t > 0:
		o.pose_t -= dt
		if o.pose_t <= 0:
			o.pose = 0
	if o.slow > 0 and o.st != "charge":
		sp *= 0.6
	var k := minf(1, dt * (12.0 if o.st == "charge" else (Flyers.steer(o) if fly else 5.0)))
	if fly: # dinámica de vuelo: giro y aceleración limitados (flyer_roam.gd fly_vel)
		var nv: Vector2 = Roam.fly_vel(o, mx, mz, sp, dt)
		o.vx = nv.x
		o.vz = nv.y
		# en el aire el cuerpo mira siempre hacia donde vuela (aviso, picado, pasada, aterrizaje): antes miraba al objetivo
		# y giraba sobre sí mismo. El aliento apunta con la o.face que fija flyers.gd antes de esto (la franja avisada).
		if nv.length() > 2.0 and (o.st == "walk" or o.st == "land" or float(o.y) > 1.5):
			o.face = atan2(nv.x, nv.y)
	else:
		o.vx = JS.lerp_js(o.vx, mx * sp, k)
		o.vz = JS.lerp_js(o.vz, mz * sp, k)
	var ox := gp.x
	var oz := gp.z
	gp.x += (o.vx + o.kx) * dt
	gp.z += (o.vz + o.kz) * dt
	var kd := exp(-4 * dt)
	o.kx *= kd
	o.kz *= kd
	var LR := Flyers.leash(o) if fly else 34.0
	var lx: float = gp.x - H0.x
	var lz: float = gp.z - H0.z
	var ll := JS.hypot(lx, lz)
	if ll > LR:
		gp.x = H0.x + lx / ll * LR
		gp.z = H0.z + lz / ll * LR
	if fly:
		gp = Roam.clamp_map(gp) # el borde del mapa también frena el vuelo
		o.y = Roam.fly_y(o, dt, Flyers.climb(o), gp)
		gp.y = maxf(Terrain.ground(gp.x, gp.z), 0) + o.y
	else:
		var p2: Vector2 = w.cols.push_out_xz(gp.x, gp.z, 1.2)
		gp.x = p2.x
		gp.z = p2.y
		if Terrain.ground(gp.x, gp.z) < -0.4:
			gp.x = ox
			gp.z = oz
		o.vy -= 20 * dt
		o.y = maxf(0, o.y + o.vy * dt)
		if o.y == 0:
			o.vy = 0.0
		gp.y = Terrain.ground(gp.x, gp.z) + o.y
	o.pos = gp
	o.mv = JS.hypot(o.vx, o.vz)
	o.rot_y += JS.wrap_a(o.face - o.rot_y) * minf(1, dt * (10.0 if o.st == "charge" else (Flyers.turn(o) if fly else 4.0)))


## El daño reciente manda; si nadie ha herido al jefe, persigue a quien esté más cerca de su guarida.
static func boss_target(w, o: Dictionary, H0: Dictionary):
	var tgt = null
	var bs := -1e20
	var threat: Dictionary = o.get("threat", {})
	for q in w.targets():
		if not q.alive or JS.hypot(q.pos.x - H0.x, q.pos.z - H0.z) > 40:
			continue
		var home_d := JS.hypot(q.pos.x - H0.x, q.pos.z - H0.z)
		var hit: Dictionary = threat.get(String(q.id), {})
		var age := float(w.T) - float(hit.get("t", -1e9))
		var recent := maxf(0.0, float(hit.get("d", 0.0)) * (1.0 - age / 20.0)) if age < 20.0 else 0.0
		var score := (10000.0 + recent * 10.0 - home_d) if recent > 0 else -home_d
		if score > bs:
			bs = score
			tgt = q
	return [tgt, 1e9 if tgt == null else JS.hypot(tgt.pos.x - o.pos.x, tgt.pos.z - o.pos.z)]


## Fan of n orbs aimed at tgt (shared by wyvern and titan volleys).
static func _fan(w, from: Vector3, tgt, n: int, step: float, speed: float, c: String, dmg: float) -> void:
	var to: Vector3 = (Vector3(tgt.pos.x, tgt.pos.y + 1.1, tgt.pos.z) - from).normalized()
	for i in n:
		var a := (i - (n - 1) / 2.0) * step
		var ca := cos(a)
		var sa := sin(a)
		var v := Vector3(to.x * ca + to.z * sa, to.y, -to.x * sa + to.z * ca) * speed
		Combat.shoot_orb(w, from, v, c, dmg)


## function spawnTick()
static func spawn_tick(w) -> void:
	if w.P.adm.noai:
		return
	var night: bool = w.is_night()
	var ps: Array = w.plist()
	var mobs: Array = []
	for o in w.ents:
		if not Ref.mob(o.kind).is_empty() and not o.tame and not o.boss and o.camp == null:
			mobs.append(o)
	for o in mobs:
		var far := true
		for q in ps:
			if JS.hypot(q.pos.x - o.pos.x, q.pos.z - o.pos.z) <= 140:
				far = false
		if far:
			remove_ent(w, o)
	var nwild := 0
	for o in mobs:
		if not o.gone and not o.get("folk", false) and not o.has("guard"): # landmark townsfolk / guardians do not fill the cap
			nwild += 1
	if nwild >= (14 if night else 9) + (ps.size() - 1) * 4:
		return
	var q = ps[int(w.r() * ps.size())]
	for tries in 12:
		var a: float = w.r() * 6.283
		var d: float = 45 + w.r() * 40
		var x: float = q.pos.x + sin(a) * d
		var z: float = q.pos.z + cos(a) * d
		if absf(x) > Terrain.HALF - 20 or absf(z) > Terrain.HALF - 20 or JS.hypot(x, z) < Terrain.PLAZA + 30 or w.near_fire(x, z, 25) or Civs.in_safe(w, x, z, 30):
			continue
		if Terrain.ground(x, z) < 0.5 or Terrain.slope_at(x, z) > 0.7:
			continue
		var r: float = w.r()
		var bi := Terrain.biome(x, z)
		var kind: String
		if bi != "desierto" and not night and w.r() < 0.13:
			var L: int = int(w.P.adm.ml) if w.P.adm.ml else zone_lvl(w, x, z)
			var team: Array = ["gob_exp", "gob_gue" if w.r() < 0.5 else "gob_arq"]
			if w.r() < 0.4:
				team.append("gob_gue")
			for i in team.size():
				mk_mob(w, team[i], x + i * 1.4, z + i * 0.8, null, {"lvl": L})
			return
		if night and r < 0.4:
			kind = "espectro" if r < 0.25 else "arana"
		elif bi == "desierto":
			kind = "jabali" # sin escorpiones: no tienen cuerpo nuevo
		elif bi == "tundra":
			kind = "lobo" if r < 0.45 else ("oso" if r < 0.7 else "ciervo")
		else:
			kind = "lobo" if r < 0.4 else ("jabali" if r < 0.7 else ("ciervo" if r < 0.93 else "oso"))
		if Wildlife.spawn_group(w, kind, x, z): # manadas de lobos con alfa, rebaños de ciervos (wildlife.gd)
			return
		var n := 2 if ((kind == "lobo" or kind == "ciervo") and w.r() < 0.5) else 1
		for i in n:
			mk_mob(w, kind, x + i * 1.6, z + i)
		return
