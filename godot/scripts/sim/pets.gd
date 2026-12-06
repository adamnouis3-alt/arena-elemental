## Taming, pets and mounts: findTarget (tame branch), interact (tame), tameEnt, addPet, petHurt/petDie,
## nearPet, mountPress, dismount, spawnMyPets (mundo.html ~1483-1506, ~1597-1616).
## Rules (verbatim from the reference):
##  - tamable kinds = keys of TAME (lobo, jabali, ciervo, oso); target must be wild, hp <= 40 % of max,
##    within 3.8 m (horizontal) of the player, player not mounted;
##  - pets owned < maxPets() = min(4, 1+floor(lvl/5)+bonus.pet);
##  - food: first of TAME.food the player has >= TAME.n of; that many are consumed;
##  - on tame: hp=max=TAME.hp, model scale (sc||1)*1.3, +50 XP, quest event 'tame';
##  - mount: nearest own pet not ridden within 4.5 m horizontal and 2.5 m vertical; not while swimming;
##    mounted speed = MOUNT.spd (walk) / MOUNT.run (Space held: freerun.gd), jump MOUNT.jump (Space tap).
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const Coop := preload("res://scripts/net/coop.gd")
const Terrain := preload("res://scripts/world/terrain.gd")


## Thresholds from findTarget / nearPet / tameEnt / addPet (checked by tests/test_parity.gd)
const TAME_HP_FRAC := 0.4
const TAME_DIST := 3.8
const MOUNT_DIST := 4.5
const MOUNT_DY := 2.5
const TAME_SCALE := 1.3
const TAME_XP := 50


## Pet bite damage (updateMobs tamed branch): TAME[kind].dmg*(1+((lvl||1)-1)*.05)*(1+.5*(pb||0))
static func pet_damage(kind: String, lvl: int, pb: int) -> float:
	return float(Ref.tame(kind).dmg) * (1 + ((lvl if lvl else 1) - 1) * 0.05) * (1 + 0.5 * (pb if pb else 0))


static func _combat():
	return load("res://scripts/sim/combat.gd")


static func _mobs():
	return load("res://scripts/sim/mobs.gd")


## Tame branch of findTarget(): the closest tamable wild creature, or null.
static func find_tame_target(w):
	var P = w.P
	if P.dead > 0 or P.mount != null:
		return null
	var best = null
	var bd := 9.0
	for o in w.ents:
		if Ref.tame(o.kind).is_empty() or o.tame or o.gone or String(o.get("cap", "")) != "":
			continue
		# an animal you freed from a cell (capture.gd o.grat) lets you tame it at any hp
		# wild horses (horses.gd) are tamed by walking up to them calmly, at any hp
		if String(o.get("rider", "")) != "": # an armoured boar still carrying its dwarf rider (boar_riders.gd)
			continue
		if String(o.get("srider", "")) != "" or String(o.get("slead", "")) != "": # a shadow steed with its rider (shadow_riders.gd)
			continue
		# a riderless armoured boar (boar_riders.gd o.bfree) is tamed at any hp, like the horse
		if not o.get("grat", false) and o.kind != "caballo" and not o.get("bfree", false) and o.hp > o.max * load("res://scripts/sim/attributes.gd").tame_frac(P, TAME_HP_FRAC): # domador: 50 %
			continue
		var d := JS.hypot(o.pos.x - P.pos.x, o.pos.z - P.pos.z)
		if d < TAME_DIST and d < bd:
			bd = d
			best = o
	return best


## interact() — taming part; other interactions (gather, chests, NPC...) are in world_interact once ported.
static func interact(w) -> void:
	var P = w.P
	if not w.playing or w.ui_open or P.dead > 0:
		return
	var o = find_tame_target(w)
	if o == null:
		if ResourceLoader.exists("res://scripts/sim/interact.gd"):
			load("res://scripts/sim/interact.gd").interact_other(w)
		return
	if P.gather_cd > 0:
		return
	P.gather_cd = 0.4
	P.cast_t = 0.25
	P.face_t = 0.4
	var T: Dictionary = Ref.tame(o.kind)
	P.face = atan2(o.pos.x - P.pos.x, o.pos.z - P.pos.z)
	if P.pets.size() >= P.max_pets():
		w.msg("Ya tienes %d mascota%s: sube de nivel para tener más" % [P.pets.size(), "s" if P.pets.size() > 1 else ""])
		return
	var food = null
	var need: int = maxi(1, int(T.n) / 2) if o.get("grat", false) else int(T.n) # grateful: half the food
	for k in T.food:
		if P.inv[k] >= need:
			food = k
			break
	if food == null:
		w.msg("Necesitas %s para domarlo" % T.d)
		return
	if Coop.auth(w):
		P.inv[food] -= need
		tame_ent(w, o, Coop.my_net_id(w))
		add_pet(w, o.id, o.kind)
	else: # co-op client: pendingTame + send({t:'tame',id}); the host replies
		Coop.of(w).request_tame(o, food, int(T.n))


## Label shown for the interact prompt: `Domar lobo (1 carne)`
static func tame_label(o: Dictionary) -> String:
	return "Domar %s (%s)" % [String(Ref.mob(o.kind).n).to_lower(), Ref.tame(o.kind).d]


## function tameEnt(o,owner)
static func tame_ent(w, o: Dictionary, owner: String) -> void:
	if o.tame:
		return
	o.tame = true
	o.owner = owner
	o.ridden = false
	o.angry = 0.0
	if Ref.tame(o.kind).is_empty(): # hill-town recruits (recruits.gd) mirrored on a co-op client: no pet stats
		return
	o.max = float(Ref.tame(o.kind).hp)
	if owner == Coop.my_net_id(w) and w.P.cls == "domador": # mascotas del domador: +25 % de vida
		o.max *= 1.0 + load("res://scripts/sim/attributes.gd").BONUS
	o.hp = o.max
	o.col = "#6aff8a"
	var def: Dictionary = Ref.mob(o.kind)
	var sc := float(def.get("sc", 1)) * TAME_SCALE
	o.vscale = sc
	if def.has("sc"):
		o.sc = sc
		o.cy = float(def.cy) * sc
		o.r = float(def.r) * sc
	w.fx({"k": "tame", "p": _combat().g_center(o)})


## function addPet(id,kind)
static func add_pet(w, id: String, kind: String) -> void:
	var P = w.P
	var has := false
	for p in P.pets:
		if p.id == id:
			has = true
	if not has:
		P.pets.append({"id": id, "kind": kind})
	w.stats.tamed += 1
	_combat().gain_xp(w, TAME_XP)
	_combat().q_event(w, "tame")
	w.msg("¡Has domado un %s! Pulsa H para montarlo" % String(Ref.mob(kind).n).to_lower())


static func pet_hurt(w, o: Dictionary, d: float) -> void:
	if not Coop.auth(w) or o.gone:
		return
	if o.has("rec"): # hill-town recruits: guard and armour (recruits.gd)
		var md = load("res://scripts/sim/recruits.gd").mitigate(w, o, d)
		if md is float:
			d = md
	o.hp -= d
	o.flash = 0.18
	o.bar_t = 5.0
	if o.hp <= 0:
		pet_die(w, o)


static func pet_die(w, o: Dictionary) -> void:
	w.fx({"k": "die", "p": _combat().g_center(o), "c": "#6aff8a"})
	if o.owner == Coop.my_net_id(w):
		on_pet_die(w, o.id, o.kind)
	else:
		Coop.of(w).send_petdie(o.owner, o.id, o.kind)
	_mobs().remove_ent(w, o)


static func on_pet_die(w, id: String, kind: String) -> void:
	var P = w.P
	P.pets = P.pets.filter(func(p): return p.id != id)
	if P.mount != null and P.mount.id == id:
		P.mount = null
	if load("res://scripts/sim/recruits.gd").on_died(w, id) == true: # a hill-town recruit: back to town later
		return
	w.msg("Tu %s ha caído…" % String(Ref.mob(kind).n).to_lower())


## function spawnMyPets(): recreate saved pets around the player (used after loading a save)
static func spawn_my_pets(w) -> void:
	var P = w.P
	if not Coop.auth(w): # client: send({t:'pets',list}) and let the host spawn them
		if P.pets.size():
			Coop.of(w).send(load("res://scripts/net/protocol.gd").pets(P.pets))
		return
	for i in P.pets.size():
		var p: Dictionary = P.pets[i]
		if w.find_ent(p.id) != null or Ref.tame(p.kind).is_empty():
			continue
		var a: float = i * 1.7 + 0.8
		var x: float = P.pos.x + sin(a) * 2.5
		var z: float = P.pos.z + cos(a) * 2.5
		tame_ent(w, _mobs().mk_mob(w, p.kind, x, z, p.id), "host")


static func near_pet(w):
	var P = w.P
	for o in w.ents:
		if o.tame and o.owner == Coop.my_net_id(w) and not o.ridden and not o.gone and not o.has("rec") and JS.hypot(o.pos.x - P.pos.x, o.pos.z - P.pos.z) < MOUNT_DIST and absf(o.pos.y - P.pos.y) < MOUNT_DY:
			return o
	return null


## function mountPress()
static func mount_press(w) -> void:
	var P = w.P
	if not w.playing or w.ui_open or P.dead > 0:
		return
	if P.mount != null:
		dismount(w)
		return
	var o = near_pet(w)
	if o == null:
		w.msg("Acércate a tu mascota para montarla" if P.pets.size() else "Primero doma un lobo o un jabalí")
		return
	if P.swim:
		return
	if P.fly:
		load("res://scripts/sim/player_sim.gd").set_fly(w, false)
	P.mount = {"id": o.id, "kind": o.kind}
	if Coop.auth(w):
		o.ridden = true
	else:
		Coop.of(w).send_ride(o.id, true)
	P.face = o.rot_y
	w.msg("Montas a tu %s" % String(Ref.mob(o.kind).n).to_lower())


## function dismount()
static func dismount(w) -> void:
	var P = w.P
	if P.mount == null:
		return
	var id: String = P.mount.id
	P.mount = null
	var o = w.find_ent(id)
	var x: float = P.pos.x + cos(P.face) * 1.4
	var z: float = P.pos.z - sin(P.face) * 1.4
	if o != null and Coop.auth(w):
		o.ridden = false
		o.pos = Vector3(x, Terrain.ground(x, z), z)
	if not Coop.auth(w):
		Coop.of(w).send_ride(id, false, x, z)
