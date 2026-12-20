## El jinete se mueve con su montura (petición del usuario): lee cómo se mueve el lomo del caballo en este fotograma
## (oath_horse.gd Gait: seat_xf, fase, aire, cabeceo del cuello) y devuelve cuánto sube, baja y se mece el asiento,
## más el aire y la fase para que rider_legs.gd dé al cuerpo su postura (inclinación, vaivén, riendas).
## Solo aspecto: no cambia la simulación ni la red.
extends RefCounted

const H := preload("res://scripts/game/oath_horse.gd")
## Trote levantado: el jinete sube del asiento en uno de cada dos tiempos (m, a escala 1 del caballo).
const POST := 0.05
## Al galope va medio de pie en los estribos (m).
const HALF := 0.05
const HM := preload("res://scripts/game/horse_mesh.gd")


## {} si `mv` (el CreatureVisual de la montura) no es un caballo animado. Si no:
## off: desplazamiento del asiento (mundo), gait, ph (0..1), pitch/roll del lomo (rad), nod (cabeceo del cuello).
static func horse(mv) -> Dictionary:
	if mv == null or not is_instance_valid(mv) or not (mv as Node3D).has_meta("mm_extra"):
		return {}
	var g = (mv as Node3D).get_meta("mm_extra").get("horse")
	if g == null or g.root == null or not (g.root as Node3D).is_inside_tree():
		return {}
	var tr: Transform3D = g.seat_xf
	var delta: Vector3 = tr * H.SEAT - H.SEAT
	var gait := String(g.gait)
	var ph := float(g.phase)
	if gait == "trot":
		delta.y += POST * maxf(0.0, sin(ph * TAU * 2.0))
	elif gait == "gallop":
		delta.y += HALF
	var e := tr.basis.get_euler()
	var build: Vector3 = g.horse4.build_ratio
	var seat_delta := build.y-1.
	var back_delta := .05*(build.z-1.)
	var rearward := -(mv as Node3D).global_basis.z.normalized()
	var size_delta := Vector3.UP*seat_delta+rearward*back_delta
	return {"off": (g.root as Node3D).global_transform.basis * delta+size_delta, "seat_delta": seat_delta, "gait": gait, "ph": ph,
		"pitch": e.x, "roll": e.z, "nod": float(g.nod_now), "rear": float(g.rear),
		"pommel": (g.root as Node3D).global_transform * (tr * ((HM.horn()[1] as Vector3) - Vector3(0, 0.03, 0)))}
