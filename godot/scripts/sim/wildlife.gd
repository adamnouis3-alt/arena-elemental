## Fauna salvaje (petición del usuario, no está en la referencia). mobs.gd update_mobs le pasa los lobos,
## ciervos y osos salvajes (drives/ai) y spawn_tick los grupos (spawn_group); world.gd llama tick una vez
## por paso (manadas, carroña, manchas de fuego del dragón).
##  - Lobos en MANADAS de 3-7 con un alfa (w.packs). Estados de la manada: "roam" (siguen al alfa),
##    "stalk" (acechan agachados abriéndose en abanico), "chase" (persiguen; los de los flancos cortan el
##    paso), "eat" (comen en la carroña EAT_T s y luego aúllan), "player" (cercan al jugador en un anillo
##    que gira y entran a morder de dos en dos). Cazan ciervos y, si son BEAR_PACK o más, osos; una manada
##    que pierde la mitad de sus lobos huye. Aúllan al empezar una caza y al terminar de comer.
##    A pack already stalking, chasing or fleeing does not drop that for the player. A blow
##    (angry from combat.gd hurt) peels the wolves that were hit plus the nearest others,
##    about half the pack; the rest keep pk.prey. Roaming packs still go for the player.
##  - Ciervos en REBAÑOS de 3-6: pastan juntos, huyen de lobos, osos y jugadores; la alarma corre por el
##    rebaño; se cansan tras DEER_STAM s de carrera.
##  - Osos: más grandes (wild_kinds.gd), se yerguen y rugen (pose 3) al ver pelea y se defienden de los
##    lobos con zarpazos que pueden matarlos.
## Daño entre animales con nat_hurt / nat_die (sin experiencia ni mensajes para el jugador); la presa
## muerta deja una carroña (w.carcasses, wild_fx.gd la dibuja) y un trozo de carne.
## Toda tirada sale de w.r() (anfitrión); los clientes solo ven las posiciones/poses replicadas.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Terrain := preload("res://scripts/world/terrain.gd")
const Combat := preload("res://scripts/sim/combat.gd")
const Capture := preload("res://scripts/sim/capture.gd")
const Duel := preload("res://scripts/sim/duel.gd")
const NpcAI := preload("res://scripts/sim/npc_ai.gd")
const Coop := preload("res://scripts/net/coop.gd")
const WolfAmbush := preload("res://scripts/sim/wolf_ambush.gd")
const Fire := preload("res://scripts/sim/dragon_fire.gd")

const KINDS := ["lobo", "ciervo", "oso"]
# ---- manadas
const PACK_MIN := 3
const PACK_MAX := 7
const BEAR_PACK := 5 # manadas de 5+ se atreven con un oso
const ALPHA_SC := 1.15 # el alfa es algo mayor
const ALPHA_HP := 1.35
const PREY_SCAN := 60.0 # el alfa busca presas en este radio
const SCAN_EVERY := 1.5
const STALK_SPD := 0.45 # × velocidad al acechar
const STALK_R := 15.0 # radio del abanico al acechar
const POUNCE_D := 20.0 # el alfa a esta distancia de la presa: ¡a por ella!
const STALK_MAX := 14.0 # s acechando como mucho
const CHASE_MUL := 1.3 # sprint de caza (lobo 7.4 → 9.6; ciervo 9.5 hasta cansarse)
const GIVE_UP := 25.0 # s persiguiendo sin éxito
const GIVE_UP_BEAR := 45.0 # contra un oso aguantan más
const REST_T := 20.0 # s sin cazar tras rendirse
const REGROUP_T := 5.0 # s reagrupándose junto al alfa tras una caza
const FLEE_T := 7.0 # s huyendo del oso tras perder a la mitad de la manada
const LUNGE_VY := 3.6 # salto al morder a una presa
const RING_R := 5.5 # cerco alrededor del jugador
const RING_SPIN := 0.25 # rad/s que gira el cerco
const DARTS := 2 # lobos que entran a morder a la vez
const BEAR_RING := 2.4 # + radio del oso: distancia del cerco al oso
const EAT_T := 22.0 # s comiendo
const FED_T := 70.0 # s saciados (no cazan animales)
const HOWL_HEAR := 90.0 # el jugador oye los aullidos a esta distancia
# ---- ciervos
const HERD_MIN := 3
const HERD_MAX := 6
const DEER_SENSE_WOLF := 24.0
const STALK_SEEN := 0.55 # × alcance: un lobo que acecha agachado se nota mucho más tarde
const DEER_SENSE_BEAR := 14.0
const DEER_SENSE_PLAYER := 16.0
const DEER_ALARM := 28.0 # la alarma corre por el rebaño en este radio
const DEER_STAM := 7.0 # s de sprint antes de cansarse
const DEER_TIRED := 0.72 # × velocidad cansado
const DEER_HOP_T := 0.7 # s entre saltos al huir
const DEER_HOP_VY := 3.2
const HERD_KEEP := 9.0 # vuelven hacia el centro del rebaño más allá de esto
# ---- osos
const BEAR_REAR_T := 1.3 # s erguido rugiendo
const BEAR_CHARGE_MIN := 7.0 # carga si el objetivo está más lejos que esto
const BEAR_CHARGE_T := 2.2 # s de carga
const BEAR_CHARGE_MUL := 1.45 # × velocidad (7 → 10 m/s)
const BEAR_WOLF_R := 9.0 # se encara con lobos a esta distancia
const BEAR_SWIPE_MUL := 0.85 # × daño del oso contra lobos
# ---- carroña
const CARCASS_T := 90.0


# ======================================================================= hooks
static func drives(o: Dictionary) -> bool:
	return KINDS.has(o.kind) and not o.tame and not o.boss and o.camp == null and not o.get("folk", false) and not o.has("guard")


## Grupos al aparecer (spawn_tick): manada de lobos con alfa (y a veces un rebaño de ciervos cerca),
## rebaño de ciervos. Devuelve true si se ha encargado del spawn.
static func spawn_group(w, kind: String, x: float, z: float) -> bool:
	if not w.fauna:
		return false
	var Mobs = load("res://scripts/sim/mobs.gd")
	var Prof = load("res://scripts/data/creature_profiles.gd")
	var role: String = Prof.pick_role(kind, w.r()) if not Prof.of(kind).get("roles", {}).is_empty() else ""
	if kind == "lobo" and role != "pack": # lobo solitario o acechador (creature_roles.gd)
		Mobs.mk_mob(w, "lobo", x, z, null, {"role": role})
		return true
	if kind == "lobo":
		var n := PACK_MIN + int(w.r() * (PACK_MAX - PACK_MIN + 1))
		spawn_pack(w, x, z, n)
		if w.r() < 0.4: # presas a la vista
			var a: float = w.r() * TAU
			spawn_herd(w, x + sin(a) * 40, z + cos(a) * 40, HERD_MIN + int(w.r() * (HERD_MAX - HERD_MIN + 1)))
		return true
	if kind == "ciervo":
		spawn_herd(w, x, z, HERD_MIN + int(w.r() * (HERD_MAX - HERD_MIN + 1)))
		return true
	if kind == "oso" or role != "":
		Mobs.mk_mob(w, kind, x, z, null, {"role": role})
		return true
	return false


static func spawn_pack(w, x: float, z: float, n: int, opt: Dictionary = {}) -> Dictionary:
	var Mobs = load("res://scripts/sim/mobs.gd")
	var pk := new_pack(w)
	for i in n:
		var a := i * 2.4
		var r := 1.5 + i * 0.7
		var po := opt.duplicate()
		po.role = "pack"
		var o: Dictionary = Mobs.mk_mob(w, "lobo", x + sin(a) * r, z + cos(a) * r, null, po)
		join(w, pk, o)
	return pk


static func spawn_herd(w, x: float, z: float, n: int, opt: Dictionary = {}) -> Array:
	var Mobs = load("res://scripts/sim/mobs.gd")
	var hid: String = "h" + str(w.uid())
	var out: Array = []
	for i in n:
		var a := i * 2.1
		var r := 1.2 + i * 0.9
		var o: Dictionary = Mobs.mk_mob(w, "ciervo", x + sin(a) * r, z + cos(a) * r, null, opt)
		o.herd = hid
		out.append(o)
	return out


static func new_pack(w) -> Dictionary:
	var pk := {"id": "p" + str(w.uid()), "alpha": "", "ids": [], "st": "roam", "prey": "", "t": 0.0, "fed": 0.0,
		"scan": 0.0, "ring": w.r() * TAU, "cx": 0.0, "cz": 0.0, "n0": 0, "tq": "", "peel": []}
	w.packs[pk.id] = pk
	return pk


static func join(w, pk: Dictionary, o: Dictionary) -> void:
	o.pack = pk.id
	pk.ids.append(o.id)
	if pk.alpha == "":
		_make_alpha(pk, o)


static func _make_alpha(pk: Dictionary, o: Dictionary) -> void:
	pk.alpha = o.id
	if not o.get("alpha", false):
		o.alpha = true
		o.vscale = float(o.vscale) * ALPHA_SC
		o.r = float(o.r) * ALPHA_SC
		o.cy = float(o.cy) * ALPHA_SC
		o.max = JS.js_round(float(o.max) * ALPHA_HP)
		o.hp = minf(float(o.max), float(o.hp) * ALPHA_HP)


## Lobo sin manada (invocado, aullido del Lobo Alfa, partida vieja): se une a una cercana o funda una.
static func _ensure_pack(w, o: Dictionary) -> Dictionary:
	var pk = w.packs.get(String(o.get("pack", "")))
	if pk != null:
		return pk
	for p in w.packs.values():
		if p.ids.size() >= PACK_MAX:
			continue
		var a = w.find_ent(p.alpha)
		if a != null and JS.hypot(a.pos.x - o.pos.x, a.pos.z - o.pos.z) < 30:
			join(w, p, o)
			return p
	var np := new_pack(w)
	join(w, np, o)
	return np


static func _alive(o) -> bool:
	return o != null and not o.gone and not o.dead and float(o.hp) > 0 and not o.tame and String(o.get("cap", "")) == ""


# ======================================================================= world tick
static func tick(w, dt: float) -> void:
	if not Coop.auth(w):
		return
	Fire.tick_patches(w, dt)
	load("res://scripts/sim/afflictions.gd").tick(w, dt) # derribos, forcejeos, sangrado, veneno
	if w.fauna:
		load("res://scripts/sim/creature_roles.gd").tick(w, dt)
		load("res://scripts/sim/crowd.gd").tick(w, dt) # choque de cuerpos
	for c in w.carcasses.duplicate():
		c.t -= dt
		if c.t <= 0:
			w.carcasses.erase(c)
	if w.P.adm.noai:
		return
	for id in w.packs.keys():
		_pack_tick(w, w.packs[id], dt)


static func members(w, pk: Dictionary) -> Array:
	var out: Array = []
	for id in pk.ids:
		var o = w.find_ent(id)
		if _alive(o) and o.get("pack", "") == pk.id:
			out.append(o)
	return out


static func _pack_tick(w, pk: Dictionary, dt: float) -> void:
	var ms := members(w, pk)
	if ms.is_empty():
		w.packs.erase(pk.id)
		return
	pk.ids = ms.map(func(e): return e.id)
	var a: Dictionary = ms[0]
	for e in ms:
		if e.id == pk.alpha:
			a = e
	if a.id != pk.alpha:
		_make_alpha(pk, a)
	pk.t += dt
	pk.fed = maxf(0.0, float(pk.fed) - dt)
	pk.ring = fmod(float(pk.ring) + dt * RING_SPIN, TAU)
	# Players: a roaming pack goes for whoever the alpha sees (farther at night), or anyone
	# already hurt. A pack busy with a prey (stalk / chase / flee) keeps it; a blow peels some.
	var Mobs = load("res://scripts/sim/mobs.gd")
	var tf: Array = Mobs.target_for(w, a)
	var q = tf[0]
	var d: float = tf[1]
	var angry := false
	for e in ms:
		if float(e.angry) > 0:
			angry = true
	var rng: float = (36.0 if w.is_night() else 24.0) * NpcAI.animal_sense(w, q)
	var busy: bool = pk.st == "stalk" or pk.st == "chase" or pk.st == "flee"
	if busy:
		_pack_peel(w, pk, ms, q)
	elif q != null and (d < rng or (angry and d < 70)) and (pk.st != "eat" or angry or d < 10.0):
		if pk.st != "player":
			_set_state(w, pk, "player", a)
			if not WolfAmbush.enabled(w,a) or angry or d<7.:
				howl(w, a)
		pk.tq = q.id
		pk.peel = []
		return
	else:
		pk.peel = []
	if pk.st == "player":
		_set_state(w, pk, "roam", a)
	var prey = w.find_ent(String(pk.prey)) if pk.prey != "" else null
	match String(pk.st):
		"roam":
			pk.scan -= dt
			if pk.scan <= 0 and pk.fed <= 0:
				pk.scan = SCAN_EVERY
				var p = find_prey(w, a, ms.size())
				if p != null:
					pk.prey = p.id
					pk.n0 = ms.size()
					_set_state(w, pk, "stalk", a)
		"stalk":
			if not _alive(prey):
				_set_state(w, pk, "roam", a)
			elif JS.hypot(prey.pos.x - a.pos.x, prey.pos.z - a.pos.z) < POUNCE_D or float(prey.get("flee_t", 0.0)) > 0 or pk.t > STALK_MAX or prey.kind == "oso":
				_set_state(w, pk, "chase", a)
				howl(w, a)
		"chase":
			if not _alive(prey):
				_set_state(w, pk, "roam", a)
			elif pk.t > (GIVE_UP_BEAR if prey.kind == "oso" else GIVE_UP) or ms.size() * 2 <= int(pk.n0) - 1 or (prey.kind == "oso" and ms.size() < 3):
				# se rinden (y huyen del oso tras perder a la mitad)
				pk.fed = REST_T
				var fx: float = a.pos.x - prey.pos.x
				var fz: float = a.pos.z - prey.pos.z
				var fl := maxf(0.01, JS.hypot(fx, fz))
				pk.fx = fx / fl
				pk.fz = fz / fl
				_set_state(w, pk, "flee" if prey.kind == "oso" else "regroup", a)
		"flee":
			if pk.t > FLEE_T:
				_set_state(w, pk, "regroup", a)
				howl(w, a)
		"regroup":
			if pk.t > REGROUP_T:
				_set_state(w, pk, "roam", a)
		"eat":
			if pk.t > EAT_T:
				pk.fed = FED_T
				_set_state(w, pk, "regroup", a)
				howl(w, a)


static func _set_state(w, pk: Dictionary, st: String, _a: Dictionary) -> void:
	pk.st = st
	pk.t = 0.0
	if st == "roam" or st == "player":
		pk.prey = ""
	if st != "stalk" and st != "chase" and st != "flee":
		pk.peel = []
	for id in pk.ids:
		var o = w.find_ent(id)
		if o != null:
			o.dart = 0.0
			o.eat = false


## Presa más cercana al alfa: ciervos siempre; osos solo para manadas de BEAR_PACK o más.
## While the pack is on a prey, a player blow (angry > 0; animal fights do not set it) peels
## the wolves that were hit plus the nearest others, capped at about half the pack.
static func _pack_peel(w, pk: Dictionary, ms: Array, q) -> void:
	var hurt: Array = []
	for e in ms:
		if float(e.angry) > 0.0:
			hurt.append(e)
	if hurt.is_empty() or q == null:
		pk.peel = []
		return
	var n: int = ms.size()
	var half: int = int(ceil(float(n) / 2.0))
	var cap: int = 1 if n <= 1 else maxi(hurt.size(), mini(n, maxi(2, half)))
	var ids: Array = []
	for e in hurt:
		ids.append(String(e.id))
	if ids.size() < cap:
		var rest: Array = []
		for e in ms:
			if float(e.angry) <= 0.0:
				rest.append(e)
		rest.sort_custom(func(a, b):
			var da: float = JS.hypot(a.pos.x - q.pos.x, a.pos.z - q.pos.z)
			var db: float = JS.hypot(b.pos.x - q.pos.x, b.pos.z - q.pos.z)
			return da < db
		)
		for e in rest:
			if ids.size() >= cap:
				break
			ids.append(String(e.id))
	pk.peel = ids
	pk.tq = q.id


static func find_prey(w, a: Dictionary, n: int):
	var best = null
	var bd := PREY_SCAN
	for e in w.ents:
		if not _alive(e) or e.boss:
			continue
		if e.kind != "ciervo" and not (e.kind == "oso" and n >= BEAR_PACK):
			continue
		var dd := JS.hypot(e.pos.x - a.pos.x, e.pos.z - a.pos.z)
		if e.kind == "oso":
			dd += 15.0 # prefieren ciervos
		if dd < bd:
			bd = dd
			best = e
	return best


static func howl(w, a: Dictionary) -> void:
	if float(a.get("howl_cd", 0.0)) > w.T:
		return
	a.howl_cd = w.T + 6.0
	a.pose = 4
	a.pose_t = 1.4
	w.fx({"k": "aullido", "x": a.pos.x, "z": a.pos.z, "id": a.id})
	if JS.hypot(w.P.pos.x - a.pos.x, w.P.pos.z - a.pos.z) < HOWL_HEAR and float(w.get_meta("howl_msg", -99.0)) < w.T - 20.0:
		w.set_meta("howl_msg", w.T)
		w.msg("Se oyen aullidos de lobos…")


# ======================================================================= per creature
## [mx, mz, sp, face] for update_mobs; face=true: girar hacia o.face.
static func ai(w, o: Dictionary, dt: float, t: float, night: bool) -> Array:
	if o.kind != "lobo" and o.pose_t > 0: # los lobos ya los lleva mobs.gd (jawed)
		o.pose_t = maxf(0.0, o.pose_t - dt)
		if o.pose_t <= 0:
			o.pose = 0
	match String(o.kind):
		"lobo":
			return _wolf(w, o, dt, t, night)
		"ciervo":
			return _deer(w, o, dt, t)
		"oso":
			return _bear(w, o, dt, t, night)
	return [0.0, 0.0, 0.0, false]


static func _seek(o: Dictionary, tx: float, tz: float, spd: float, stop := 0.6, arrive := true) -> Array:
	var dx: float = tx - o.pos.x
	var dz: float = tz - o.pos.z
	var l := JS.hypot(dx, dz)
	if l < stop:
		return [0.0, 0.0, 0.0]
	return [dx / l, dz / l, minf(spd, maxf(1.2, (l - stop) * 2.0)) if arrive else spd]


static func _wander(w, o: Dictionary, dt: float, spd: float) -> Array:
	o.wt -= dt
	if o.wt <= 0:
		o.wt = 2 + w.r() * 4
		o.wh = w.r() * 6.283
		o.wmove = w.r() < 0.6
	if o.wmove:
		return [sin(o.wh), cos(o.wh), spd]
	return [0.0, 0.0, 0.0]


static func _face_to(o: Dictionary, x: float, z: float) -> void:
	o.face = atan2(x - o.pos.x, z - o.pos.z)


# ---------------------------------------------------------------- lobo
static func _wolf(w, o: Dictionary, dt: float, t: float, night: bool) -> Array:
	var pk := _ensure_pack(w, o)
	var def: Dictionary = Ref.mob("lobo")
	var spd := float(def.spd)
	var ids: Array = pk.ids
	var i := maxi(0, ids.find(o.id))
	var n := maxi(1, ids.size())
	var a = w.find_ent(pk.alpha)
	var is_alpha: bool = a == null or a == o
	o.eat = false
	var peel: Array = pk.get("peel", [])
	if not peel.is_empty() and peel.has(String(o.id)) and String(pk.st) != "player":
		return _wolf_vs_player(w, o, pk, i, n, dt)
	match String(pk.st):
		"player":
			return _wolf_vs_player(w, o, pk, i, n, dt)
		"stalk", "chase":
			var prey = w.find_ent(String(pk.prey))
			if _alive(prey):
				return _wolf_hunt(w, o, pk, prey, i, n, dt)
		"regroup":
			# se juntan en corro alrededor del alfa, que espera quieto
			if is_alpha:
				return [0.0, 0.0, 0.0, false]
			var ga: float = i * TAU / n
			var rg := _seek(o, a.pos.x + sin(ga) * 2.6, a.pos.z + cos(ga) * 2.6, spd * 1.1, 0.5)
			if rg[2] == 0.0:
				_face_to(o, a.pos.x, a.pos.z)
				return [0.0, 0.0, 0.0, true]
			return [rg[0], rg[1], rg[2], false]
		"flee":
			var side := (i - (n - 1) / 2.0) * 0.25
			var fdx: float = float(pk.get("fx", 0.0)) + float(pk.get("fz", 0.0)) * side
			var fdz: float = float(pk.get("fz", 1.0)) - float(pk.get("fx", 0.0)) * side
			var fl := maxf(0.01, JS.hypot(fdx, fdz))
			return [fdx / fl, fdz / fl, spd * CHASE_MUL, false]
		"eat":
			var ang: float = float(pk.ring) * 0.2 + i * TAU / n
			var tx: float = pk.cx + sin(ang) * 1.7
			var tz: float = pk.cz + cos(ang) * 1.7
			var s := _seek(o, tx, tz, spd, 0.5)
			_face_to(o, pk.cx, pk.cz)
			o.eat = s[2] == 0.0
			return [s[0], s[1], s[2], true]
	# roam: el alfa pasea; los demás le siguen en formación suelta
	if is_alpha:
		var wd := _wander(w, o, dt, 2.4 if night else 2.0)
		return [wd[0], wd[1], wd[2], false]
	var back := 2.6 + (i % 3) * 1.5
	var side := (1.0 if i % 2 else -1.0) * (1.2 + (i / 2) * 0.8)
	var f: float = a.rot_y
	var tx2: float = a.pos.x - sin(f) * back + cos(f) * side
	var tz2: float = a.pos.z - cos(f) * back - sin(f) * side
	var s2 := _seek(o, tx2, tz2, spd * 1.1, 1.0)
	return [s2[0], s2[1], s2[2], false]


static func _wolf_hunt(w, o: Dictionary, pk: Dictionary, prey: Dictionary, i: int, n: int, dt: float) -> Array:
	var spd := float(Ref.mob("lobo").spd)
	var px: float = prey.pos.x
	var pz: float = prey.pos.z
	var a = w.find_ent(pk.alpha)
	var ax: float = a.pos.x if a != null else o.pos.x
	var az: float = a.pos.z if a != null else o.pos.z
	var base := atan2(ax - px, az - pz) # lado de la manada
	var spread := (i - (n - 1) / 2.0) * (2.6 / maxf(1.0, n - 1.0)) # abanico de ±75°
	_face_to(o, px, pz)
	if pk.st == "stalk":
		var tx: float = px + sin(base + spread) * STALK_R
		var tz: float = pz + cos(base + spread) * STALK_R
		var s := _seek(o, tx, tz, spd * STALK_SPD, 1.0)
		if WolfAmbush.enabled(w,o): return WolfAmbush.stalk(w,o,s,false)
		return [s[0], s[1], s[2], true]
	var d := JS.hypot(px - o.pos.x, pz - o.pos.z)
	var reach: float = float(o.r) + float(prey.r) * 0.75 + 0.6
	if prey.kind == "oso":
		# cerco alrededor del oso; entran a morder por detrás o cuando el oso mira a otro
		var ring: float = float(prey.r) + BEAR_RING
		var ang := base + spread * 1.4 + float(pk.ring)
		if float(o.get("dart", 0.0)) > 0:
			o.dart -= dt
			if d < reach and o.atk <= 0:
				_bite(w, o, prey)
				o.dart = 0.0
				o.atk = float(Ref.mob("lobo").cd) * 1.6
			var sd := _seek(o, px, pz, spd * CHASE_MUL, 0.2, false)
			return [sd[0], sd[1], sd[2], true]
		var bf: float = prey.rot_y
		var to_me := atan2(o.pos.x - px, o.pos.z - pz)
		var behind := absf(JS.wrap_a(to_me - bf)) > 1.6
		if o.atk <= 0 and absf(d - ring) < 1.8 and (behind or w.r() < dt * 0.6) and _darting(w, pk) < DARTS:
			o.dart = 1.0
		var sr := _seek(o, px + sin(ang) * ring, pz + cos(ang) * ring, spd * CHASE_MUL, 0.6)
		return [sr[0], sr[1], sr[2], true]
	if prey.kind=="ciervo" and d>reach and d<WolfAmbush.MAX_COMMIT and WolfAmbush.begin(w,o,prey,dt):
		return WolfAmbush.step(w,o,dt)
	# ciervo: el alfa va directo, los flancos apuntan por delante de la presa para cortarle el paso
	var lead := 0.0 if o.id == pk.alpha else 0.7
	var off := 0.0 if o.id == pk.alpha else spread * 1.6
	var vx: float = prey.vx
	var vz: float = prey.vz
	var tx3: float = px + vx * lead + cos(base) * off
	var tz3: float = pz + vz * lead - sin(base) * off
	if d < 4.0:
		tx3 = px
		tz3 = pz
	if d < reach and o.atk <= 0:
		_bite(w, o, prey)
		o.atk = float(Ref.mob("lobo").cd)
	var sc := _seek(o, tx3, tz3, spd * CHASE_MUL, 0.2, false)
	return [sc[0], sc[1], sc[2], true]


static func _darting(w, pk: Dictionary) -> int:
	var c := 0
	for id in pk.ids:
		var e = w.find_ent(id)
		if e != null and float(e.get("dart", 0.0)) > 0:
			c += 1
	return c


static func _bite(w, o: Dictionary, prey: Dictionary) -> void:
	o.pose = 1
	o.pose_t = 0.36
	if float(o.y) <= 0.0: # salto a por la presa
		o.vy = LUNGE_VY
	var dx: float = prey.pos.x - o.pos.x
	var dz: float = prey.pos.z - o.pos.z
	var l := maxf(0.01, JS.hypot(dx, dz))
	var dmg: float = float(o.dm) if float(o.get("dm", 0.0)) > 0 else float(Ref.mob("lobo").dmg)
	if prey.kind == "ciervo":
		prey.slow = maxf(float(prey.slow), 0.6) # le muerden los corvejones
	nat_hurt(w, prey, dmg, dx / l * 1.2, dz / l * 1.2, o)


static func _wolf_vs_player(w, o: Dictionary, pk: Dictionary, i: int, n: int, dt: float) -> Array:
	var spd := float(Ref.mob("lobo").spd)
	var q = null
	for c in w.targets():
		if c.id == pk.tq:
			q = c
	if q == null or not q.alive:
		return [0.0, 0.0, 0.0, false]
	var dx: float = q.pos.x - o.pos.x
	var dz: float = q.pos.z - o.pos.z
	var d := maxf(0.01, JS.hypot(dx, dz))
	o.face = atan2(dx, dz)
	var reach: float = float(o.r) + 1.4
	var wolf_v2:=WolfAmbush.enabled(w,o)
	if wolf_v2 and not q.has("pet") and d>maxf(reach-.4,1.8) and d<6.4 and float(o.get("angry",0.))<=0. and float(o.get("wolf_lunge_ready",0.))<=float(w.T):
		var facing:=float(w.P.yaw) if q.get("local",false) else float(q.get("face",0.))
		if absf(JS.wrap_a(atan2(-dx,-dz)-facing))>1.55 and NpcAI.los(w,o.pos+Vector3(0,.65,0),q.pos+Vector3(0,.90,0)):
			if WolfAmbush.begin(w,o,q,dt):
				return WolfAmbush.step(w,o,dt)
			if d>3.45:
				return WolfAmbush.stalk(w,o,[dx/d,dz/d,spd])
	var solo := n == 1
	if solo or float(o.get("dart", 0.0)) > 0:
		o.dart = float(o.get("dart", 0.0)) - dt
		if d < reach and o.atk <= 0 and absf(q.pos.y - o.pos.y) < 2.2:
			_strike_player(w, o, q, dx / d, dz / d)
			o.dart = 0.0
			if not solo:
				o.atk = float(Ref.mob("lobo").cd) * 1.6
		if d > float(o.r) + 1:
			return [dx / d, dz / d, spd * 1.15, true]
		return [0.0, 0.0, 0.0, true]
	var ang: float = float(pk.ring) + i * TAU / n
	var tx: float = q.pos.x + sin(ang) * RING_R
	var tz: float = q.pos.z + cos(ang) * RING_R
	var slot_d := JS.hypot(tx - o.pos.x, tz - o.pos.z)
	if o.atk <= 0 and slot_d < 2.5 and _darting(w, pk) < DARTS and w.r() < dt * 1.6:
		o.dart = 1.4
	var s := _seek(o, tx, tz, spd * 1.1, 0.4)
	return [s[0], s[1], s[2], true]


static func _strike_player(w, o: Dictionary, q, nx: float, nz: float) -> void:
	o.atk = float(Ref.mob(o.kind).cd)
	if o.kind == "lobo":
		o.pose = 1
		o.pose_t = 0.36
	else:
		o.pose = 1
		o.pose_t = 0.45
	var hd: float = (float(o.dm) if float(o.get("dm", 0.0)) > 0 else float(Ref.mob(o.kind).dmg)) * (0.75 if o.poi else 1.0)
	load("res://scripts/audio/sfx.gd").play(w, "creature", o.pos + Vector3(0, float(o.cy), 0), {"kind": String(o.kind), "what": "bite"}) # scripts/audio/sfx.gd
	var hres: String = Capture.mob_strike(w, o, q, hd, nx, nz)
	o.kx -= nx * 2
	o.kz -= nz * 2
	Duel.after_mob_hit(w, o, hres, nx, nz)


# ---------------------------------------------------------------- ciervo
static func _herd_mates(w, o: Dictionary) -> Array:
	var out: Array = []
	var hid := String(o.get("herd", ""))
	for e in w.ents:
		if e == o or e.kind != "ciervo" or not _alive(e):
			continue
		if (hid != "" and String(e.get("herd", "")) == hid) or (hid == "" and JS.hypot(e.pos.x - o.pos.x, e.pos.z - o.pos.z) < 20):
			out.append(e)
	return out


static func _deer(w, o: Dictionary, dt: float, _t: float) -> Array:
	var spd := float(Ref.mob("ciervo").spd)
	if not o.has("stam"):
		o.stam = DEER_STAM
	if String(o.get("herd", "")) == "":
		for e in _herd_mates(w, o):
			if String(e.get("herd", "")) != "":
				o.herd = e.herd
				break
		if String(o.get("herd", "")) == "":
			o.herd = "h" + String(o.id)
	o.flee_t = maxf(0.0, float(o.get("flee_t", 0.0)) - dt)
	o.graze = false
	# amenazas: lobos, osos, jugadores (o quien le acaba de herir)
	var fx := 0.0
	var fz := 0.0
	for e in w.ents:
		if e == o or e.gone or e.dead or e.tame:
			continue
		var r := 0.0
		if e.kind == "lobo" or e.kind == "alfa":
			r = DEER_SENSE_WOLF
			var epk = w.packs.get(String(e.get("pack", "")))
			if (epk != null and epk.st == "stalk") or int(e.get("pose", 0)) == 8: # agazapado (creature_roles.gd)
				r *= STALK_SEEN
		elif e.kind == "oso":
			r = DEER_SENSE_BEAR
		else:
			continue
		var ex: float = o.pos.x - e.pos.x
		var ez: float = o.pos.z - e.pos.z
		var dd := JS.hypot(ex, ez)
		if dd < r and dd > 0.01:
			fx += ex / dd * (r - dd) / r
			fz += ez / dd * (r - dd) / r
	for q in w.plist():
		if not q.alive:
			continue
		var ex2: float = o.pos.x - q.pos.x
		var ez2: float = o.pos.z - q.pos.z
		var d2 := JS.hypot(ex2, ez2)
		var r2: float = DEER_SENSE_PLAYER * NpcAI.animal_sense(w, q)
		if (d2 < r2 or (float(o.angry) > 0 and d2 < 60)) and d2 > 0.01:
			var wgt := maxf(0.3, (r2 - d2) / r2) if d2 < r2 else 0.5
			fx += ex2 / d2 * wgt
			fz += ez2 / d2 * wgt
	var fl := JS.hypot(fx, fz)
	if fl > 0.01:
		o.flee_t = 4.0
		o.fdx = fx / fl
		o.fdz = fz / fl
		for m in w.ents: # la alarma corre por el rebaño y por los ciervos de al lado: estampida
			if m == o or m.kind != "ciervo" or m.gone or m.tame:
				continue
			if JS.hypot(m.pos.x - o.pos.x, m.pos.z - o.pos.z) < DEER_ALARM and float(m.get("flee_t", 0.0)) < 2.5:
				m.flee_t = 3.0
				m.fdx = o.fdx
				m.fdz = o.fdz
	var mates := _herd_mates(w, o)
	var cx: float = o.pos.x
	var cz: float = o.pos.z
	if not mates.is_empty():
		cx = 0.0
		cz = 0.0
		for m in mates:
			cx += m.pos.x
			cz += m.pos.z
		cx /= mates.size()
		cz /= mates.size()
	if float(o.flee_t) > 0:
		o.stam = float(o.stam) - dt
		var dx: float = float(o.get("fdx", 0.0))
		var dz: float = float(o.get("fdz", 1.0))
		# un poco de cohesión: el rebaño huye junto
		var hx: float = cx - o.pos.x
		var hz: float = cz - o.pos.z
		var hl := JS.hypot(hx, hz)
		if hl > 4:
			dx += hx / hl * 0.35
			dz += hz / hl * 0.35
		var l := maxf(0.01, JS.hypot(dx, dz))
		o.wt = 0.0
		# huye a saltos (cada vez más cortos cuando se cansa)
		o.hop_t = float(o.get("hop_t", 0.0)) - dt
		if o.hop_t <= 0 and float(o.y) <= 0.0 and float(o.slow) <= 0:
			o.hop_t = DEER_HOP_T
			o.vy = DEER_HOP_VY if o.stam > 0 else DEER_HOP_VY * 0.6
		return [dx / l, dz / l, spd * (1.0 if o.stam > 0 else DEER_TIRED), false]
	o.stam = minf(DEER_STAM, float(o.stam) + dt * 0.5)
	if not mates.is_empty() and JS.hypot(cx - o.pos.x, cz - o.pos.z) > HERD_KEEP:
		var s := _seek(o, cx, cz, 2.2, HERD_KEEP * 0.6)
		return [s[0], s[1], s[2], false]
	var wd := _wander(w, o, dt, 1.2)
	o.graze = wd[2] == 0.0
	return [wd[0], wd[1], wd[2], false]


# ---------------------------------------------------------------- oso
static func _bear(w, o: Dictionary, dt: float, _t: float, night: bool) -> Array:
	var def: Dictionary = Ref.mob("oso")
	var spd := float(def.spd)
	# erguido rugiendo: quieto mirando a la amenaza
	if float(o.get("rear_t", 0.0)) > 0:
		o.rear_t -= dt
		o.pose = 3
		o.pose_t = 0.0
		if o.rear_t <= 0:
			o.pose = 0
		return [0.0, 0.0, 0.0, true]
	o.calm = float(o.get("calm", 0.0)) + dt
	o.wolf_t = maxf(0.0, float(o.get("wolf_t", 0.0)) - dt)
	# A player blow (angry; wolf bites do not set it) pulls the bear off a wolf fight.
	var Mobs = load("res://scripts/sim/mobs.gd")
	var tf: Array = Mobs.target_for(w, o)
	var q = tf[0]
	var d: float = tf[1]
	var hit: bool = q != null and float(o.angry) > 0.0 and d < 70.0
	# lobos encima: pelea con el más cercano, salvo que el jugador le haya pegado
	var wolf = null
	var wd := BEAR_WOLF_R
	for e in w.ents:
		if e.kind != "lobo" or not _alive(e):
			continue
		var pk = w.packs.get(String(e.get("pack", "")))
		var hunting: bool = pk != null and pk.prey == o.id and pk.st == "chase"
		var dd := JS.hypot(e.pos.x - o.pos.x, e.pos.z - o.pos.z)
		if (hunting or (o.wolf_t > 0 and dd < float(o.r) + 3.0)) and dd < wd:
			wd = dd
			wolf = e
	if wolf != null and not hit:
		if _rear(w, o, wolf.pos):
			return [0.0, 0.0, 0.0, true]
		o.calm = 0.0
		var dx: float = wolf.pos.x - o.pos.x
		var dz: float = wolf.pos.z - o.pos.z
		var l := maxf(0.01, JS.hypot(dx, dz))
		o.face = atan2(dx, dz)
		if l < float(o.r) + float(wolf.r) + 0.9 and o.atk <= 0:
			o.atk = float(def.cd)
			o.pose = 1
			o.pose_t = 0.45
			nat_hurt(w, wolf, float(o.dm) * BEAR_SWIPE_MUL, dx / l * 5, dz / l * 5, o)
		if l > float(o.r) + float(wolf.r) + 0.4:
			return [dx / l, dz / l, spd * 0.85, true]
		return [0.0, 0.0, 0.0, true]
	# jugadores: rango de la referencia (14 de día, 16 de noche), menor si te escondes.
	# hit: ya le pegaste mientras peleaba con lobos, así que ahora vas tú.
	if q != null and (d < (16.0 if night else 14.0) * NpcAI.animal_sense(w, q) or hit):
		if _rear(w, o, q.pos):
			return [0.0, 0.0, 0.0, true]
		o.calm = 0.0
		var dx2: float = q.pos.x - o.pos.x
		var dz2: float = q.pos.z - o.pos.z
		var l2 := maxf(0.01, JS.hypot(dx2, dz2))
		o.face = atan2(dx2, dz2)
		# carga: una arrancada rápida tras erguirse si la presa está lejos
		if not o.get("charged", false) and d > BEAR_CHARGE_MIN:
			o.charged = true
			o.charge_t = BEAR_CHARGE_T
		o.charge_t = maxf(0.0, float(o.get("charge_t", 0.0)) - dt)
		o.charging = o.charge_t > 0 and d > float(o.r) + 1.5
		if d < float(o.r) + 1.4 and o.atk <= 0 and absf(q.pos.y - o.pos.y) < 2.6:
			_strike_player(w, o, q, dx2 / l2, dz2 / l2)
			o.charge_t = 0.0
		if d > float(o.r) + 1:
			return [dx2 / l2, dz2 / l2, spd * (BEAR_CHARGE_MUL if o.charging else 1.0), true]
		return [0.0, 0.0, 0.0, true]
	o.charging = false
	if o.calm > 8.0:
		o.reared = false
		o.charged = false
	var wn := _wander(w, o, dt, 1.5)
	return [wn[0], wn[1], wn[2], false]


## Primera vez que ve pelea: se yergue sobre las patas traseras y ruge (BEAR_REAR_T s).
static func _rear(w, o: Dictionary, at: Vector3) -> bool:
	if o.get("reared", false):
		return false
	o.reared = true
	o.rear_t = BEAR_REAR_T
	o.pose = 3
	o.face = atan2(at.x - o.pos.x, at.z - o.pos.z)
	w.fx({"k": "oso_ruge", "x": o.pos.x, "z": o.pos.z, "id": o.id})
	return true


# ======================================================================= daño entre animales
## Daño de un animal (o del fuego del dragón) a una criatura: sin números, sin experiencia para el jugador.
static func nat_hurt(w, v: Dictionary, dmg: float, kx: float = 0.0, kz: float = 0.0, by = null) -> void:
	if v.gone or v.dead or v.boss or v.tame or v.get("folk", false):
		return
	v.hp = maxf(0.0, float(v.hp) - dmg)
	v.flash = 0.18
	v.bar_t = 5.0
	v.kx += kx
	v.kz += kz
	load("res://scripts/sim/retaliation.gd").mark(w, v, by)
	if v.kind == "oso" and by != null and by.kind == "lobo":
		v.wolf_t = 6.0
	if v.kind == "ciervo":
		v.flee_t = 4.0
		if by != null:
			var ex: float = v.pos.x - by.pos.x
			var ez: float = v.pos.z - by.pos.z
			var l := maxf(0.01, JS.hypot(ex, ez))
			v.fdx = ex / l
			v.fdz = ez / l
	w.fx({"k": "burst", "p": Vector3(v.pos.x, v.pos.y + float(v.cy), v.pos.z), "c": "#8a0a0a"})
	if v.hp <= 0:
		nat_die(w, v, by)


static func nat_die(w, v: Dictionary, by = null) -> void:
	var c := Vector3(v.pos.x, v.pos.y + float(v.cy), v.pos.z)
	w.fx({"k": "die", "p": c, "c": v.col})
	var car := {"kind": v.kind, "x": v.pos.x, "y": v.pos.y, "z": v.pos.z, "rot": float(v.rot_y), "sc": float(v.vscale), "t": CARCASS_T, "id": "c" + str(w.uid())}
	w.carcasses.append(car)
	if Ref.mob(v.kind).has("loot"):
		Combat.drop_loot(w, String(Ref.mob(v.kind).loot), 1, c)
	# la manada que lo cazaba se pone a comer
	if by != null and by.kind == "lobo":
		var pk = w.packs.get(String(by.get("pack", "")))
		if pk != null:
			pk.cx = v.pos.x
			pk.cz = v.pos.z
			_set_state(w, pk, "eat", by)
	load("res://scripts/sim/mobs.gd").remove_ent(w, v)
