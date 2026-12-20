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
## Getting on and off (user request "make the mounting better"; not in the reference): instead of snapping into
## the saddle you walk to the mount's side (at WALK_SPD, up to WALK_MAX s), set a foot in the stirrup and swing
## up (MOUNT_DUR s); H again swings a leg over and steps down beside it (DISMOUNT_DUR s). The mount stands still
## meanwhile. State: P meta "mnt" {id, kind, up, t, dur, walk (s of it), at (the mount's spot), a (its facing),
## from, pk (pose progress, -1 while walking)}; held each step by mount_tick (called from horses.gd tick, which
## world.gd sim() runs after the player's own update). Pose: takedowns.gd pose_state → freerun_pose.gd.
## Forced dismounts (swimming, flying, death: player_sim.gd) stay instant.
const MOUNT_DUR := 1.3
const DISMOUNT_DUR := 0.95
const WALK_SPD := 3.2
const WALK_MAX := 1.2
const STIRRUP_SIDE := 0.8
const TAME_SCALE := 1.3
const TAME_XP := 50


## Pet bite damage (updateMobs tamed branch): TAME[kind].dmg*(1+((lvl||1)-1)*.05)*(1+.5*(pb||0))
static func pet_damage(kind: String, lvl: int, pb: int) -> float:
	return float(Ref.tame(kind).dmg) * (1 + ((lvl if lvl else 1) - 1) * 0.05) * (1 + 0.5 * (pb if pb else 0))


## La doma depende de la dificultad, el nivel relativo y la habilidad «Doma».
static func tame_chance(P, o: Dictionary) -> float:
	var T: Dictionary = Ref.tame(String(o.kind))
	var delta := int(P.lvl) - int(o.get("lvl", 1))
	var skill: float = float(P.skv("dom")) if P.has_method("skv") else 0.0
	var class_bonus := 0.2 if P.cls == "domador" else 0.0
	return clampf(0.76 - 0.08 * float(T.get("difficulty", 1)) + 0.035 * delta + 0.08 * skill + class_bonus, 0.08, 1.0)


static func tame_roll(w, o: Dictionary, roll: float) -> bool:
	if roll >= tame_chance(w.P, o):
		o.angry = maxf(float(o.get("angry", 0.0)), 1.5)
		w.msg("El %s se resiste. Probabilidad: %d %%" % [String(Ref.mob(o.kind).n).to_lower(), roundi(tame_chance(w.P, o) * 100)])
		return false
	tame_ent(w, o, Coop.my_net_id(w))
	add_pet(w, o.id, o.kind)
	return true


static var _c_combat = null


static func _combat():
	if _c_combat == null:
		_c_combat = load("res://scripts/sim/combat.gd")
	return _c_combat


static var _c_mobs = null


static func _mobs():
	if _c_mobs == null:
		_c_mobs = load("res://scripts/sim/mobs.gd")
	return _c_mobs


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
		if String(o.get("wrider", "")) != "" or String(o.get("hrider", "")) != "" or String(o.get("hrides", "")) != "":
			continue # caballería montada: primero debe caer o bajarse el jinete
		if String(o.get("srider", "")) != "" or String(o.get("slead", "")) != "": # a shadow steed with its rider (shadow_riders.gd)
			continue
		# a riderless armoured boar (boar_riders.gd o.bfree) is tamed at any hp, like the horse
		if not o.get("grat", false) and o.kind != "caballo" and o.kind != "wyvern_gris" and not o.get("bfree", false) and o.hp > o.max * load("res://scripts/sim/attributes.gd").tame_frac(P, TAME_HP_FRAC): # domador: 50 %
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
		tame_roll(w, o, w.r())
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


static func pet_hurt(w, o: Dictionary, d: float, by = null) -> void:
	if not Coop.auth(w) or o.gone:
		return
	if o.has("rec"): # hill-town recruits: guard and armour (recruits.gd)
		var md = load("res://scripts/sim/recruits.gd").mitigate(w, o, d)
		if md is float:
			d = md
	o.hp -= d
	o.flash = 0.18
	o.bar_t = 5.0
	load("res://scripts/sim/retaliation.gd").mark(w, o, by if by != null else "me")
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
	load("res://scripts/sim/pet_orders.gd").on_died(w, id) # its saddlebags fall where it died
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
	if P.has_meta("mnt"):
		return
	if P.mount != null:
		_dismount_start(w)
		return
	var o = near_pet(w)
	if o == null:
		w.msg("Acércate a tu mascota para montarla" if P.pets.size() else "Primero doma un lobo o un jabalí")
		return
	if P.swim:
		return
	if P.fly:
		load("res://scripts/sim/player_sim.gd").set_fly(w, false)
	var a: float = float(o.rot_y)
	var stir := _stirrup(o.pos, a)
	var preview := OS.get_cmdline_user_args().has("--armored-horse-playtest") and String(o.id)=="horse4_aurora_playtest"
	if preview:stir=o.get("aurora_stirrup",stir)
	var walk := minf(WALK_MAX, Vector2(P.pos.x - stir.x, P.pos.z - stir.z).length() / WALK_SPD)
	P.set_meta("mnt", {"id": o.id, "kind": o.kind, "up": true, "t": 0.0, "dur": walk + (4.7667 if preview else MOUNT_DUR), "walk": walk,
			"at": o.pos, "a": a, "from": P.pos, "pk": -1.0})
	if preview:
		var delta:Vector3=stir-o.pos
		delta.y=0.
		P.get_meta("mnt")["stir_local"]=delta.rotated(Vector3.UP,-a)


## In the saddle (the end of the climb).
static func _ride_on(w, o: Dictionary, stir_local:Vector3=Vector3.ZERO) -> void:
	var P = w.P
	P.mount = {"id": o.id, "kind": o.kind}
	if stir_local.length_squared()>.001:P.mount["stir_local"]=stir_local
	if Coop.auth(w):
		o.ridden = true
	else:
		Coop.of(w).send_ride(o.id, true)
	P.face = o.rot_y
	P.vis_rot = o.rot_y
	P.turn_v = 0.0
	w.msg("Montas a tu %s" % String(Ref.mob(o.kind).n).to_lower())


## Where you stand to get on: beside the mount, at the stirrup (ground height).
static func _stirrup(at: Vector3, a: float) -> Vector3:
	var x := at.x + cos(a) * STIRRUP_SIDE - sin(a) * 0.05
	var z := at.z - sin(a) * STIRRUP_SIDE - cos(a) * 0.05
	return Vector3(x, Terrain.ground(x, z), z)


## H while riding: the mount stays where it is and you swing down beside it.
static func _dismount_start(w) -> void:
	var P = w.P
	var id: String = P.mount.id
	var kind: String = P.mount.kind
	var o = w.find_ent(id)
	if o == null:
		dismount(w)
		return
	var preview := OS.get_cmdline_user_args().has("--armored-horse-playtest") and id=="horse4_aurora_playtest"
	var a: float = float(P.vis_rot if preview else P.face)
	var at := Vector3(P.pos.x, Terrain.ground(P.pos.x, P.pos.z), P.pos.z)
	var landing:=Vector3.ZERO
	if preview:
		if not P.on_ground:
			w.msg("Espera a que el caballo toque el suelo")
			return
		at.y=w.cols.stand_at(at.x,at.z,P.pos.y)
		# The marker seen before mounting was in the old world's coordinates.
		# Rebuild from its saddle-space offset and the CURRENT horse pose.
		var local:Vector3=P.mount.get("stir_local",Vector3(STIRRUP_SIDE,0.,-.05))
		landing=at+local.rotated(Vector3.UP,a)
		landing.y=w.cols.stand_at(landing.x,landing.z,at.y)
		var clear:Vector2=w.cols.push_boxes_xz(landing.x,landing.z,.38,landing.y+.03,1.75)
		if absf(landing.y-at.y)>.60 or w.cols.blocked(landing.x,landing.z,.38,landing.y+.03) or w.cols.ledge_blocked(landing.x,landing.z,landing.y) or clear.distance_to(Vector2(landing.x,landing.z))>.02:
			w.msg("No hay sitio para desmontar aquí")
			return
	P.mount = null
	if Coop.auth(w):
		o.ridden = false
		o.pos = at
		o.rot_y = a
	else:
		Coop.of(w).send_ride(id, false, at.x, at.z)
	P.set_meta("mnt", {"id": id, "kind": kind, "up": false, "t": 0.0, "dur": (4.30 if preview else DISMOUNT_DUR), "walk": 0.0,
			"at": at, "a": a, "from": at, "pk": 0.0})
	if preview:P.get_meta("mnt")["landing"]=landing


## Every step (horses.gd tick): holds you and the mount through getting on or off.
static func mount_tick(w, dt: float) -> void:
	var P = w.P
	if not P.has_meta("mnt"):
		return
	var M: Dictionary = P.get_meta("mnt")
	var o = w.find_ent(String(M.id))
	if o == null or o.gone or P.dead > 0 or P.mount != null or (bool(M.up) and (P.swim or P.fly)):
		P.remove_meta("mnt")
		return
	M.t = float(M.t) + dt
	var a: float = float(M.a)
	var at: Vector3 = M.at
	var stir := _stirrup(at, a)
	if M.has("landing"):
		stir=M.landing
	elif bool(M.up) and M.has("stir_local"):
		stir=at+(M.stir_local as Vector3).rotated(Vector3.UP,a)
	var seat := float(Ref.mount(String(M.kind)).get("seat", 1.0))
	var to_side := atan2(-cos(a), sin(a)) # facing the mount's flank
	# the mount stands for it
	o.pos = at
	o.rot_y = a
	for key in ["vx", "vz", "kx", "kz"]:
		if o.has(key):
			o[key] = 0.0
	P.vel = Vector3.ZERO
	var walk := float(M.walk)
	if bool(M.up) and float(M.t) < walk: # walking up to the stirrup
		var from: Vector3 = M.from
		var k := float(M.t) / maxf(walk, 1e-4)
		var p := from.lerp(stir, k)
		P.pos = Vector3(p.x, Terrain.ground(p.x, p.z), p.z)
		var d := Vector2(stir.x - from.x, stir.z - from.z)
		if d.length() > 0.05:
			P.face = atan2(d.x, d.y)
		P.vis_rot = P.face
		P.hs = WALK_SPD
		M.pk = -1.0
		return
	var q := clampf((float(M.t) - walk) / (float(M.dur) - walk), 0.0, 1.0)
	var u := q if bool(M.up) else 1.0 - q # 0 standing at the stirrup .. 1 in the saddle
	M.pk = q
	P.hs = 0.0
	var over := JS.smooth(0.4, 0.85, u)
	var p := stir.lerp(Vector3(at.x, stir.y, at.z), over)
	P.pos = Vector3(p.x, lerpf(stir.y, at.y, over) + seat * JS.smooth(0.25, 0.8, u), p.z)
	P.face = lerp_angle(to_side, a, JS.smooth(0.45, 0.9, u))
	P.vis_rot = P.face
	if q >= 1.0:
		P.remove_meta("mnt")
		if bool(M.up):
			P.pos = at
			_ride_on(w, o, M.get("stir_local",Vector3.ZERO))
		else:
			P.pos = stir
			P.face = to_side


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
