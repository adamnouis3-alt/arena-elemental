## Dismemberment (not in the reference; user request; after the user's Oathless prototype: severed limbs fly
## off, then lie where they fell — scripts/combat/severed_limb.gd HEIGHTS). Humanoid mobs only (npc_ai.gd
## is_humanoid: goblin / race kinds, orcs, caballero_espectral); players are never dismembered.
##
## o.parts bitmask: ARM_L (off / shield arm: no more guard nor shield), ARM_R (weapon arm: drops the weapon,
## no more attacks, it flees — npc_ai.gd), HEAD and LEGS (killing blows only).
## Rules (on_hit, host only, from combat.gd melee_hit after the blow): only sharp weapons (SHARP: espada,
## hacha, mandoble, katana) and only heavy (big) or overhead ("ov") strikes. Arms: chance
## ARM_BASE + dmg / max hp × ARM_DMG + missing hp fraction × ARM_MISSING (+ OV_BONUS overhead), at most
## ARM_MAX. Killing blow: HEAD_P (+ HEAD_OV overhead) for the head, else LEGS_P for the legs. Blunt weapons,
## fists, daggers, spears, spells, kicks and creatures never sever. Rolls hash the mob id and the sim time
## (no w.rnd draws). Off (Opciones → Desmembramiento, `enabled`): nothing is severed.
## Fallen parts (gibs): w meta "gibs", ballistic with bounces on w.ground_at, lie still, vanish after GIB_TTL s;
## at most MAX_GIBS (oldest go first). They are cosmetic and simulated on every peer: co-op clients spawn their
## own copies when a mob's part mask grows (protocol.gd ent_row "parts").
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")
const NpcAI := preload("res://scripts/sim/npc_ai.gd")

const ARM_L := 1
const ARM_R := 2
const HEAD := 4
const LEGS := 8
const SHARP := ["espada", "hacha", "mandoble", "katana", "elfica"] # elfica: espadas élficas (elf_gear.gd)
const ARM_BASE := 0.1
const ARM_DMG := 1.2
const ARM_MISSING := 0.3
const ARM_MAX := 0.6
const OV_BONUS := 0.1
const HEAD_P := 0.35
const HEAD_OV := 0.25
const LEGS_P := 0.15
const GIB_TTL := 30.0
const MAX_GIBS := 24
const GRAVITY := 20.0
## start height of each piece as it comes away (× the mob's scale), from Oathless SeveredLimb.HEIGHTS
const HEIGHTS := {ARM_L: 1.3, ARM_R: 1.3, HEAD: 1.7, LEGS: 0.6}
const NAMES := {ARM_L: "¡Brazo cortado!", ARM_R: "¡Le cortas el brazo del arma!", HEAD: "¡Decapitado!", LEGS: "¡Partido en dos!"}

static var enabled := true


static func gibs(w) -> Array:
	if not w.has_meta("gibs"):
		w.set_meta("gibs", [])
	return w.get_meta("gibs")


static func can_sever(e: Dictionary, wt: String, m: Dictionary) -> bool:
	if not enabled or not NpcAI.is_humanoid(String(e.get("kind", ""))) or e.get("tame", false) or e.get("folk", false):
		return false
	if not SHARP.has(wt):
		return false
	return bool(m.get("big", false)) or String(m.get("st", "")) == "ov"


## Chance to cut an arm off with a blow of `dmg` on a mob that had hp_before.
static func arm_chance(e: Dictionary, dmg: float, hp_before: float, ov: bool) -> float:
	var mx := maxf(1.0, float(e.max))
	var c := ARM_BASE + dmg / mx * ARM_DMG + (1.0 - clampf(hp_before / mx, 0.0, 1.0)) * ARM_MISSING + (OV_BONUS if ov else 0.0)
	return clampf(c, 0.0, ARM_MAX)


static func _roll(w, e: Dictionary, salt: int) -> float:
	return NpcAI.hrand(e, salt * 7919 + int(float(w.T) * 1000.0))


## combat.gd melee_hit, after hurt(): may sever a part. Returns the bit cut (0 = none).
static func on_hit(w, e: Dictionary, m: Dictionary, wt: String, dmg: float, hp_before: float, from: Vector3) -> int:
	if not can_sever(e, wt, m):
		return 0
	var ov := String(m.get("st", "")) == "ov"
	var parts: int = int(e.get("parts", 0))
	var killed: bool = float(e.hp) <= 0 or bool(e.get("gone", false))
	var bit := 0
	if killed:
		if _roll(w, e, 1) < HEAD_P + (HEAD_OV if ov else 0.0):
			bit = HEAD
		elif _roll(w, e, 2) < LEGS_P:
			bit = LEGS
	else:
		if (parts & (ARM_L | ARM_R)) == (ARM_L | ARM_R):
			return 0
		if _roll(w, e, 3) < arm_chance(e, dmg, hp_before, ov):
			var right := _roll(w, e, 4) < 0.55
			bit = ARM_R if right else ARM_L
			if parts & bit:
				bit = ARM_L if bit == ARM_R else ARM_R
	if bit == 0:
		return 0
	sever(w, e, bit, from)
	return bit


static func sever(w, e: Dictionary, bit: int, from: Vector3 = Vector3.INF) -> void:
	e.parts = int(e.get("parts", 0)) | bit
	var ax := sin(float(e.rot_y))
	var az := cos(float(e.rot_y))
	if from != Vector3.INF:
		var dx: float = e.pos.x - from.x
		var dz: float = e.pos.z - from.z
		var l := JS.hypot(dx, dz)
		if l > 0.01:
			ax = dx / l
			az = dz / l
	var c := Vector3(e.pos.x, e.pos.y + float(e.cy) * 1.6, e.pos.z)
	var ichor: bool = e.kind == "caballero_espectral"
	var sc: float = float(e.get("vscale", 1.0))
	spawn_gib(w, bit, String(e.kind), String(e.get("col", "#888888")), sc, e.pos, float(e.rot_y), ax, az)
	# the fx carries the piece so co-op clients (coop.gd boss_fx) drop the same one
	w.fx({"k": "sever", "p": c, "c": "#1a1a2e" if ichor else "#8a0a0a", "ichor": ichor, "part": bit, "kind": String(e.kind),
		"col": String(e.get("col", "#888888")), "sc": snappedf(sc, 0.01), "x": snappedf(e.pos.x, 0.01), "y": snappedf(e.pos.y, 0.01),
		"z": snappedf(e.pos.z, 0.01), "ry": snappedf(float(e.rot_y), 0.01), "ax": snappedf(ax, 0.01), "az": snappedf(az, 0.01)})
	w.fx({"k": "floater", "p": c + Vector3(0, 0.5, 0), "n": NAMES.get(bit, ""), "e": ""})
	if bit == ARM_R:
		e.press = false
		e.gd = false
		e.ai_t = 0.0
		e.sw = 0.0
	elif bit == ARM_L:
		e.gd = false
	if bit == HEAD and float(e.hp) > 0 and not e.get("gone", false):
		e.hp = 0.0
		load("res://scripts/sim/combat.gd").kill(w, e)


## A fallen piece: flies off away from the blow (ax, az), then rests on the ground.
static func spawn_gib(w, bit: int, kind: String, col: String, sc: float, at: Vector3, ry: float, ax: float, az: float) -> Dictionary:
	var side := -1.0 if bit == ARM_L else (1.0 if bit == ARM_R else 0.0)
	var sx := cos(ry) * side * -0.4
	var sz := -sin(ry) * side * -0.4
	var g := {"part": bit, "kind": kind, "col": col, "sc": sc,
		"pos": Vector3(at.x + sx, at.y + float(HEIGHTS.get(bit, 1.0)) * sc, at.z + sz),
		"vel": Vector3(ax * 3.2 + sx * 3, 3.5, az * 3.2 + sz * 3), "rot": Vector3(0, ry, 0),
		"spin": Vector3(7.0, 2.0 * side, 3.0), "t": 0.0, "rest": false, "ichor": kind == "caballero_espectral",
		"weapon": bit == ARM_R}
	# a stable key for main.gd's mesh map (a Dictionary key hashes by value, and the piece moves)
	var n: int = int(w.get_meta("gib_n", 0)) + 1
	w.set_meta("gib_n", n)
	g.gid = n
	var G := gibs(w)
	G.append(g)
	while G.size() > MAX_GIBS:
		G.remove_at(0)
	return g


## Co-op client: the host's "sever" fx (bfx) → the same piece here.
static func gib_from_fx(w, m: Dictionary) -> void:
	var f := func(k: String) -> float: return float(m.get(k, 0.0)) if (m.get(k) is float or m.get(k) is int) else 0.0
	spawn_gib(w, int(f.call("part")), String(m.get("kind", "")), String(m.get("col", "#888888")), maxf(0.1, f.call("sc")),
		Vector3(f.call("x"), f.call("y"), f.call("z")), f.call("ry"), f.call("ax"), f.call("az"))


## Every peer, every frame (world.gd sim).
static func update(w, dt: float) -> void:
	var G := gibs(w)
	if G.is_empty():
		return
	for g in G.duplicate():
		g.t = float(g.t) + dt
		if float(g.t) > GIB_TTL:
			G.erase(g)
			continue
		if g.rest:
			continue
		var v: Vector3 = g.vel
		v.y -= GRAVITY * dt
		var p: Vector3 = g.pos + v * dt
		g.rot = g.rot + g.spin * dt
		var gy: float = w.ground_at(p.x, p.z, p.y + 0.5) + 0.08
		if p.y <= gy:
			p.y = gy
			if absf(v.y) < 2.0:
				v = Vector3.ZERO
				g.rest = true
				g.rot = Vector3(PI / 2, float(g.rot.y), 0.0)
			else:
				v = Vector3(v.x * 0.5, -v.y * 0.3, v.z * 0.5)
				g.spin = g.spin * 0.5
		g.pos = p
		g.vel = v


## Co-op client: the mob's part mask from the host (the pieces come with the "sever" bfx).
static func apply_mask(_w, e: Dictionary, mask: int) -> void:
	e.parts = mask
