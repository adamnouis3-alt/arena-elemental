## Swordsman poses for NPCs (duel_ai.gd fighter state, read from o.af so co-op clients see the same; not in
## the reference). Applied by creature_visual.gd after the body animation on the procedural humanoids (arms
## ex.aR / ex.aL, torso): a readable wind-up per attack type (overhead: blade raised high behind the head;
## stab: elbow drawn back, shoulder turned away; slash: blade cocked to the side it will come from), a fast
## release (chop down / thrust out / sweep across), a slower recovery, the feint (pulled back to the guard),
## the guard (blade across the body), the riposte (lower, quicker cock) and the stagger (arms thrown out,
## torso rocked back). Rigs (glTF humanoids) get a hold point of their Attack clip per state (hold_for).
extends RefCounted

const AF_GUARD := 1
const AF_WIND := 2
const AF_REL := 512
const AF_REC := 1024
const AF_STAG := 2048
const AF_FEINT := 4096
const AF_OV := 8192
const AF_PK := 16384
const AF_LEFT := 32768
const AF_RIP := 65536
const AF_HEAVY := 131072
const AF_MELEE := AF_WIND | AF_REL | AF_REC | AF_STAG | AF_FEINT


static func ty_of(af: int) -> String:
	if af & AF_OV:
		return "ov"
	if af & AF_PK:
		return "pk"
	return "sl"


## Target arm / torso angles {aR: Vector2(x, z), aL: Vector2(x, z), tw: torso yaw, lean: forward lean (the
## node's own pitch, creature_visual.gd), rate: how fast to get there (per second)} for a state, or {} when the swordsman layer has nothing to say.
static func target(af: int) -> Dictionary:
	var ty := ty_of(af)
	var sd := -1.0 if af & AF_LEFT else 1.0
	var heavy := (af & AF_HEAVY) != 0
	if af & AF_STAG:
		return {"aR": Vector2(-0.6, -0.7), "aL": Vector2(-0.5, 0.7), "tw": 0.0, "lean": -0.35, "rate": 14.0}
	if af & AF_FEINT:
		return {"aR": Vector2(-1.25, 0.55), "aL": Vector2(-1.0, -0.3), "tw": 0.15, "lean": 0.0, "rate": 18.0}
	if af & AF_WIND:
		var hv := 1.2 if heavy else 1.0
		var r := 9.0 if af & AF_RIP else 5.0 # a riposte cocks quicker
		match ty:
			"ov":
				return {"aR": Vector2(-3.05 * minf(hv, 1.05), -0.15), "aL": Vector2(-2.6, 0.35), "tw": 0.0, "lean": -0.16 * hv, "rate": r}
			"pk":
				return {"aR": Vector2(-0.75, 0.35), "aL": Vector2(-1.2, -0.2), "tw": 0.55 * hv, "lean": -0.05, "rate": r}
		return {"aR": Vector2(-2.1, 1.15 * sd * hv), "aL": Vector2(-0.8, 0.3), "tw": 0.6 * sd * hv, "lean": -0.04, "rate": r}
	if af & AF_REL:
		match ty:
			"ov":
				return {"aR": Vector2(-0.35, -0.1), "aL": Vector2(-0.4, 0.3), "tw": 0.0, "lean": 0.32, "rate": 26.0}
			"pk":
				return {"aR": Vector2(-1.6, 0.0), "aL": Vector2(-0.4, 0.2), "tw": -0.35, "lean": 0.22, "rate": 28.0}
		return {"aR": Vector2(-1.45, -1.1 * sd), "aL": Vector2(-0.5, 0.2), "tw": -0.7 * sd, "lean": 0.15, "rate": 24.0}
	if af & AF_REC:
		return {"aR": Vector2(-0.9, -0.3 * sd), "aL": Vector2(-0.4, 0.2), "tw": -0.2 * sd, "lean": 0.08, "rate": 6.0}
	if af & AF_GUARD:
		return {"aR": Vector2(-1.25, 0.55), "aL": Vector2(-1.0, -0.3), "tw": 0.2, "lean": 0.0, "rate": 16.0}
	return {}


## Drives the procedural humanoid's arms / torso towards the state's pose. Returns true if it did.
static func apply(ex: Dictionary, torso: Node3D, af: int, dt: float) -> bool:
	var tg := target(af)
	if tg.is_empty() or not ex.has("aR"):
		for kk in ["aR", "aL"]:
			if ex.get(kk) is Node3D and (ex[kk] as Node3D).has_meta("ml_pose"):
				(ex[kk] as Node3D).remove_meta("ml_pose")
		if torso != null and absf(torso.rotation.y) > 0.001:
			torso.rotation.y = lerpf(torso.rotation.y, 0.0, 1.0 - exp(-6.0 * maxf(dt, 0.0)))
		return false
	var k := 1.0 - exp(-float(tg.rate) * maxf(dt, 0.0))
	# the pose keeps its own state (the body animation sets the arms every frame before this)
	var aR: Node3D = ex.aR
	var a: Vector2 = tg.aR
	var cur: Vector2 = aR.get_meta("ml_pose", Vector2(aR.rotation.x, aR.rotation.z))
	cur = cur.lerp(a, k)
	aR.set_meta("ml_pose", cur)
	aR.rotation.x = cur.x
	aR.rotation.z = cur.y
	var aL = ex.get("aL")
	if aL is Node3D:
		var nl := aL as Node3D
		var b: Vector2 = tg.aL
		var cl: Vector2 = nl.get_meta("ml_pose", Vector2(nl.rotation.x, nl.rotation.z))
		cl = cl.lerp(b, k)
		nl.set_meta("ml_pose", cl)
		nl.rotation.x = cl.x
		nl.rotation.z = cl.y
	if torso != null:
		torso.rotation.y = lerpf(torso.rotation.y, float(tg.tw), k)
	return true


## Hold point (share of the Attack clip) for rigged humanoids, -1 = play normally.
static func hold_for(af: int) -> float:
	if af & AF_STAG:
		return 0.05
	if af & AF_WIND:
		match ty_of(af):
			"ov":
				return 0.36
			"pk":
				return 0.24
		return 0.3
	if af & (AF_GUARD | AF_FEINT):
		return 0.15
	return -1.0
