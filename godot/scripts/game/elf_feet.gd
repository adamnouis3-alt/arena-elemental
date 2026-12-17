## Pies que pisan de verdad: mientras un pie carga peso se queda clavado en el suelo (posición y orientación), aunque
## el cuerpo gire; si el cuerpo se aleja o se tuerce demasiado, ese pie se levanta y da un paso hasta su sitio nuevo,
## de uno en uno. Se aplica cada fotograma encima del clip, con IK en las piernas.
extends RefCounted

const ST := preload("res://scripts/game/elf_stance.gd")
const DOWN := 0.06 # m sobre la altura del tobillo en reposo: el pie está apoyado
const LIFT := 0.10 # y a partir de aquí ya se ha levantado
const REACH := 0.30 # m de desvío que obligan a dar un paso
const TWIST := 1.0 # rad de torsión que obligan a dar un paso
const STEP_T := 0.16 # s de un paso forzado
const STEP_H := 0.09 # m que levanta

var _f := [{}, {}]


func reset() -> void:
	_f = [{}, {}]


func apply(sk: Skeleton3D, dt: float) -> void:
	if dt <= 0.0:
		return
	var xf := sk.global_transform
	var head := atan2(xf.basis.z.x, xf.basis.z.z)
	for j in 2:
		var s: String = ["L", "R"][j]
		if ST._b(sk, "Foot." + s) < 0:
			return
		var d: Dictionary = _f[j]
		var other: Dictionary = _f[1 - j]
		var clip: Transform3D = ST._g(sk, "Foot." + s)
		var at: Vector3 = xf * clip.origin
		var up := clip.origin.y - ST._rest(sk, "Foot." + s).origin.y
		var down: bool = up < (LIFT if d.has("lock") else DOWN)
		var to := at
		var yaw := 0.0
		if d.has("lock"):
			var off: Vector3 = d.lock - at
			off.y = 0.0
			var tw := wrapf(float(d.head) - head, -PI, PI)
			if off.length() > 1.5: # teletransporte: empezar de cero
				d.clear()
			else:
				var far: bool = off.length() > REACH or absf(tw) > TWIST
				var must: bool = off.length() > REACH * 1.8 or absf(tw) > TWIST * 1.6
				if not down or must or (far and not other.get("h", 0.0) > 0.0):
					d.erase("lock")
					d.off = off
					d.yaw = tw
					d.t = 0.0
					d.h = STEP_H if down else 0.0 # si aún estaba apoyado, se levanta para recolocarse
				else:
					to = at + off
					yaw = tw
		if not d.has("lock") and d.has("off"):
			d.t = float(d.t) + dt
			var u := clampf(float(d.t) / STEP_T, 0.0, 1.0)
			var k := u * u * (3.0 - 2.0 * u)
			to = at + (d.off as Vector3) * (1.0 - k) + Vector3.UP * float(d.h) * sin(PI * u)
			yaw = float(d.yaw) * (1.0 - k)
			if u >= 1.0:
				d.erase("off")
				d.h = 0.0
		elif not d.has("lock") and down:
			d.lock = at
			d.head = head
		if to.distance_to(at) < 0.002 and absf(yaw) < 0.005:
			continue
		var inv := xf.affine_inverse()
		var basis := inv.basis * Basis(Vector3.UP, yaw) * xf.basis * clip.basis
		ST._ik(sk, "Thigh." + s, "Shin." + s, "Foot." + s, inv * to, Vector3(sin(yaw * 0.5), 0.0, cos(yaw * 0.5)))
		ST._set_basis(sk, "Foot." + s, basis.orthonormalized())
