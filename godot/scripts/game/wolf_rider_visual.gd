## Sienta al jinete orco en la silla de su lobo corrupto: sigue al hueso de la columna (bota con la marcha) y le
## da la pose de montar y el tajo (rider_legs.gd).
extends RefCounted

const RiderLegs := preload("res://scripts/game/rider_legs.gd")
const SINK := 0.04 # la cadera se hunde un poco en la silla
const AF_WIND := 2 # npc_ai.gd


## creature_visual.gd, antes de animar el cuerpo: montado, el orco no hace sus clips de a pie (tajo con zancada, giros
## sobre los pies); de eso se encarga rider_legs.gd. Devuelve la entidad que debe ver su rig.
static func calm(v: Node3D, o: Dictionary) -> Dictionary:
	if v.has_meta("orc_glb"):
		v.get_meta("orc_glb").yaw = v.rotation.y
	var c := o.duplicate()
	c.atk = 0.0
	c.af = 0
	return c


static func seat_rider(v: Node3D, o: Dictionary, dt: float) -> void:
	var par := v.get_parent()
	var vis = par.get("visuals") if par != null else null
	var mv = (vis as Dictionary).get(String(o.wrides)) if vis is Dictionary else null
	if not (mv is Node3D) or not (mv as Node3D).is_inside_tree() or not v.is_inside_tree():
		return
	var model := (mv as Node3D).get_node_or_null("LoboCorruptoGLB") as Node3D
	if model == null or not model.has_meta("seat"):
		return
	var seat: Dictionary = model.get_meta("seat")
	var sk: Skeleton3D = seat.sk
	var rider := rider_data(v)
	if rider.is_empty():
		return
	var pose := sk.get_bone_global_pose(int(seat.bone))
	var rest := sk.get_bone_global_rest(int(seat.bone))
	var move := pose * rest.affine_inverse() # cuánto se ha movido el lomo respecto al reposo
	var at: Vector3 = sk.global_transform * (move * (seat.point as Vector3))
	var wolf_b := (mv as Node3D).global_transform.basis.orthonormalized()
	var sk_b := sk.global_transform.basis.orthonormalized()
	var lean := Quaternion((sk_b * move.basis.orthonormalized() * sk_b.inverse()).orthonormalized())
	var b := Basis(Quaternion.IDENTITY.slerp(lean, 0.5)) * wolf_b
	var sc := v.scale
	# la cadera de la pose de este fotograma (los clips la suben y la bajan), no la de reposo
	var rsk: Skeleton3D = rider.sk
	var hip: float = (v.global_transform.affine_inverse() * (rsk.global_transform * rsk.get_bone_global_pose(int(rider.leg)).origin)).y
	v.global_transform = Transform3D(b * Basis.from_scale(sc), at - b.y * (hip * sc.y + SINK))
	# el tajo sale de o.af (carga) y de o.atk (el golpe), que también llegan a los invitados
	var atk := float(o.get("atk", 0.0))
	var wind := (int(o.get("af", 0)) & AF_WIND) != 0
	var release: bool = atk > float(rider.atk) + 0.2 or (bool(rider.wind) and not wind)
	rider.atk = atk
	rider.wind = wind
	(rider.mod as RiderLegs).drive(wind, release, float((mv as Node3D).get_meta("ent", {}).get("mv", 0.0)), dt)


## Esqueleto del jinete, altura de su cadera (sin la escala de la criatura) y el modificador de la pose.
static func rider_data(v: Node3D) -> Dictionary:
	if v.has_meta("wolf_rider"):
		return v.get_meta("wolf_rider")
	var sk := v.find_child("Skeleton3D", true, false) as Skeleton3D
	if sk == null:
		return {}
	var leg := sk.find_bone("Thigh.L")
	if leg < 0:
		return {}
	var hip: float = (v.global_transform.affine_inverse() * (sk.global_transform * sk.get_bone_global_rest(leg).origin)).y
	var mod := RiderLegs.new()
	mod.body = v
	var sword = v.get_meta("orc_glb").sword if v.has_meta("orc_glb") else null
	if sword is Node3D:
		mod.blade = (sword as Node3D).transform.basis.y.normalized() # la hoja es el eje Y de la espada, en la mano
	sk.add_child(mod)
	var d := {"sk": sk, "hip": hip, "mod": mod, "leg": leg, "atk": 0.0, "wind": false}
	v.set_meta("wolf_rider", d)
	return d
