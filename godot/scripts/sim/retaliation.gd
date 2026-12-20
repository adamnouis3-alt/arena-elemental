## Reacción inmediata al daño: el herido encara al agresor y sus aliados cercanos se suman.
extends RefCounted

const JS := preload("res://scripts/core/jsmath.gd")
const Ref := preload("res://scripts/data/ref_data.gd")

const RADIUS := 18.0
const DURATION := 10.0


static func mark(w, victim: Dictionary, by = null) -> void:
	if victim.get("aurora_duel", false):
		return
	if victim.gone or victim.dead or float(victim.get("flee", 0.0)) > 0.0 or float(victim.get("flee_t", 0.0)) > 0.0:
		return
	if victim.tame and String(victim.get("pord", {}).get("o", "seg")) == "pas":
		return
	var attacker = _attacker(w, by)
	if attacker == null or attacker == victim:
		return
	load("res://scripts/sim/neutrals.gd").offend(w, victim, attacker) # colina, elfos y enanos: el grupo se enfada con quien golpea
	var vf := _faction(victim)
	var af := _faction(attacker) if attacker is Dictionary else ""
	if vf != "" and af != "" and load("res://scripts/sim/race_wars.gd").hostile(vf, af):
		return # race_wars mantiene su duelo y su sistema de retirada entre facciones
	_mark_one(w, victim, attacker)
	var fac := vf
	var pack := String(victim.get("pack", ""))
	var herd := String(victim.get("herd", ""))
	for ally in w.ents:
		if ally == victim or ally.gone or ally.dead or ally.get("folk", false):
			continue
		if ally.tame and String(ally.get("pord", {}).get("o", "seg")) == "pas":
			continue
		var same := fac != "" and _faction(ally) == fac
		same = same or (pack != "" and String(ally.get("pack", "")) == pack) or (herd != "" and String(ally.get("herd", "")) == herd)
		if same and JS.hypot(ally.pos.x - victim.pos.x, ally.pos.z - victim.pos.z) <= RADIUS:
			_mark_one(w, ally, attacker)


static func _mark_one(w, victim: Dictionary, attacker) -> void:
	if victim.kind == "ciervo" or victim.kind == "caballo":
		_flee(victim, attacker)
		return
	victim.retaliate = String(attacker.id)
	victim.retaliate_t = float(w.T) + DURATION
	victim.angry = maxf(float(victim.get("angry", 0.0)), 15.0)
	victim.eng = true
	victim.pose = 2
	victim.aw = 2.0
	victim.aws = 2


static func _flee(victim: Dictionary, attacker) -> void:
	var dx: float = victim.pos.x - attacker.pos.x
	var dz: float = victim.pos.z - attacker.pos.z
	var l := maxf(0.01, JS.hypot(dx, dz))
	victim.flee_t = 5.0
	victim.fdx = dx / l
	victim.fdz = dz / l
	victim.retaliate = ""
const L_TACTICS := preload("res://scripts/sim/tactics.gd")


static func steer(w, o: Dictionary, dt: float) -> Array:
	if o.get("aurora_duel", false):
		return []
	if String(o.get("retaliate", "")) == "" or float(o.get("retaliate_t", 0.0)) < float(w.T):
		return []
	o.ret_cd = maxf(0.0, float(o.get("ret_cd", 0.0)) - dt)
	var target = _attacker(w, String(o.retaliate))
	if target == null:
		o.retaliate = ""
		return []
	var dx: float = target.pos.x - o.pos.x
	var dz: float = target.pos.z - o.pos.z
	var d := JS.hypot(dx, dz)
	var reach: float = maxf(3.0, float(o.r) + (float(target.get("r", 0.5)) if target.has("r") else 0.5) + 1.5)
	o.face = atan2(dx, dz)
	if d <= reach:
		o.vx = JS.lerp_js(float(o.vx), 0.0, minf(1.0, dt * 6.0))
		o.vz = JS.lerp_js(float(o.vz), 0.0, minf(1.0, dt * 6.0))
		if float(o.ret_cd) <= 0.0:
			var def: Dictionary = Ref.mob(String(o.kind))
			o.ret_cd = float(def.get("cd", 1.2))
			o.atk = maxf(float(o.get("atk", 0.0)), float(o.ret_cd))
			o.pose = 1
			o.pose_t = 0.36
			load("res://scripts/audio/sfx.gd").play(w, "creature", o.pos + Vector3(0, float(o.cy), 0), {"kind": String(o.kind), "what": "attack"})
			if target.has("id") and String(target.id) == "me":
				load("res://scripts/sim/combat.gd").hit_target(w, target, float(o.get("dm", def.get("dmg", 8.0))), dx / maxf(0.01, d), dz / maxf(0.01, d), "", o)
			elif target.has("pet"):
				load("res://scripts/sim/combat.gd").hit_target(w, target, float(o.get("dm", def.get("dmg", 8.0))), dx / maxf(0.01, d), dz / maxf(0.01, d), "", o)
			elif target is Dictionary:
				load("res://scripts/sim/combat.gd").hurt(w, target, float(o.get("dm", def.get("dmg", 8.0))), "", 0.0, 0.0, 0.0, o)
		return [0.0, 0.0, 0.0, target]
	var rspd: float = float(Ref.mob(String(o.kind)).get("spd", 5.0))
	var via = L_TACTICS.go_to(w, o, target.pos, rspd, dt) # puertas y rodeos si hay un muro en medio (tactics.gd)
	if via is Array:
		return [via[0], via[1], via[2], target]
	return [dx / d, dz / d, rspd, target]


static func _attacker(w, by):
	if by == null:
		return {"id": "me", "pos": w.P.pos, "r": 0.5, "alive": w.P.dead <= 0, "local": true}
	if by is Dictionary:
		if by.has("npc"):
			return by.npc
		if by.has("pet"):
			return by.pet
		if by.has("id") and by.has("pos"):
			return by
		return by
	if not (by is String or by is StringName):
		return null
	var id := String(by)
	if id == "" or id == "me":
		return {"id": "me", "pos": w.P.pos, "r": 0.5, "alive": w.P.dead <= 0, "local": true}
	var e = w.find_ent(id)
	if e != null and not e.gone and not e.dead:
		return e
	for q in w.targets():
		if String(q.get("id", "")) == id and q.alive:
			return q
	return null


static func _faction(o: Dictionary) -> String:
	if o.has("rwp") or o.has("rwd") or o.has("rwg") or o.has("rec"):
		return load("res://scripts/sim/race_wars.gd").fac_of(o)
	return load("res://scripts/sim/npc_ai.gd").faction(String(o.get("kind", "")))
