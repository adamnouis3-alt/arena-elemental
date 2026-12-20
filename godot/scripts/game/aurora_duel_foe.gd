extends RefCounted

const GuardSkin := preload("res://scripts/game/oath_skins.gd")
const Weapons := preload("res://scripts/game/oath_weapons.gd")
const BLADE_LENGTH := .90
const BLADE_HEEL := Vector3(0., .07, 0.)
const BLADE_TIP := Vector3(0., .07 + BLADE_LENGTH, 0.)
# Arm pitch, arm roll, elbow pitch and torso twist for the existing strikes.
const READY := Vector4(-.90, .20, -.48, .0)
const GUARD := Vector4(-1.35, -.27, -.76, -.10)
const WIND := {
	"sl": Vector4(-1.48, .91, -.64, .30),
	"ov": Vector4(-2.87, .11, -.47, .00),
	"pk": Vector4(-.49, .24, -1.79, .29),
}
const END := {
	"sl": Vector4(-1.43, -.73, -.29, -.39),
	"ov": Vector4(-.69, .08, -.15, -.02),
	"pk": Vector4(-1.67, .02, -.08, -.15),
}


static func pose(o: Dictionary, release_time := -1.0) -> Dictionary:
	var a: Dictionary = o.get("ml", {})
	var kind: String = a.get("ty", "sl")
	var side := signf(float(a.get("sd", 1.0)))
	var ph: String = a.get("ph", "") if release_time < 0.0 else "rel"
	var elapsed: float = float(a.get("t", 0.0)) if release_time < 0.0 else release_time
	var wind: Vector4 = WIND[kind]
	var end: Vector4 = END[kind]
	if kind == "sl":
		wind.y *= side
		wind.w *= side
		end.y *= side
		end.w *= side
	var guard := bool(a.get("g", false))
	var base := GUARD if guard else READY
	var blade_idle := Vector3(.70, .72, .12) if guard else Vector3(.14, .92, .37)
	var blade_start := direction(kind, 0., side)
	var blade_end := direction(kind, 1., side)
	var arm := base
	var blade := blade_idle
	match ph:
		"wind":
			var amount := smoothstep(0., float(a.wu) * .75, elapsed)
			arm = base.lerp(wind, amount)
			blade = blade_idle.normalized().slerp(blade_start, amount)
		"rel":
			var amount := smoothstep(0., float(a.rl), elapsed)
			arm = wind.lerp(end, amount)
			blade = direction(kind, amount, side)
		"rec":
			var amount := smoothstep(0., float(a.rc), elapsed)
			arm = end.lerp(base, amount)
			blade = blade_end.slerp(blade_idle.normalized(), amount)
		_:
			if float(o.get("stun", 0.0)) > 0.0 or float(a.get("stg", 0.0)) > 0.0:
				arm = READY.lerp(Vector4(-.48, .55, -.34, .18), .68)
	return {"arm": arm, "blade": blade.normalized()}


static func direction(kind: String, phase: float, side: float) -> Vector3:
	match kind:
		"ov":
			var pitch := lerpf(2.40, -.86, phase)
			return Vector3(.05, sin(pitch), cos(pitch)).normalized()
		"pk":
			return Vector3(lerpf(.18, -.07, phase), lerpf(.18, -.11, phase), 1.).normalized()
	var yaw := lerpf(1.86, -1.42, phase) * side
	return Vector3(sin(yaw), .09 - phase * .20, cos(yaw)).normalized()


static func hand_frame(arm: Vector4) -> Transform3D:
	var torso := Transform3D(Basis.from_euler(Vector3(.15, arm.w, 0.)), Vector3.UP * GuardSkin.HIP_H)
	var body := Transform3D(Basis(Vector3.RIGHT, GuardSkin.UNLEAN), Vector3.ZERO)
	var shoulder := Transform3D(Basis.from_euler(Vector3(arm.x, 0., arm.y)), Vector3(GuardSkin.SHOULDER_HALF, GuardSkin.SHOULDER - .03, 0.))
	var elbow := Transform3D(Basis(Vector3.RIGHT, arm.z), Vector3.DOWN * GuardSkin.UPPER_ARM_L)
	var fist := Transform3D(Basis.IDENTITY, Vector3(0., -GuardSkin.FOREARM_L - .035, .01))
	return torso * body * shoulder * elbow * fist


static func blade_frame(o: Dictionary, f: Dictionary) -> Transform3D:
	var wrist := hand_frame(f.arm)
	var tip: Vector3 = f.blade
	var frame := Transform3D(Basis(Quaternion(Vector3.UP, tip)), wrist * Vector3(0., 0., .01))
	return Transform3D(Basis(Vector3.UP, float(o.rot_y)).scaled_local(Vector3.ONE * float(o.vscale)), o.pos) * frame


static func closest(o: Dictionary, from_time: float, to_time: float, player: Vector3) -> Vector3:
	var lower := player + Vector3.UP * .72
	var upper := player + Vector3.UP * 1.57
	var steps := maxi(1, ceili((to_time - from_time) / .006))
	for i in steps + 1:
		var frame := blade_frame(o, pose(o, lerpf(from_time, to_time, float(i) / steps)))
		var points := Geometry3D.get_closest_points_between_segments(frame * BLADE_HEEL, frame * BLADE_TIP, lower, upper)
		if points[0].distance_squared_to(points[1]) <= .32 * .32:
			return points[0]
	return Vector3.INF


static func draw(visual: Node3D, o: Dictionary) -> void:
	var ex: Dictionary = visual.get_meta("mm_extra", {})
	if not ex.has("aR") or not ex.has("torso"):
		return
	var arm_node: Node3D = ex.aR
	var weapon := arm_node.get_node_or_null("Elbow/HandR/Weapon") as Node3D
	if weapon == null:
		return
	if not weapon.has_meta("aurora_sword"):
		for child in weapon.get_children():
			child.hide()
		weapon.add_child(Weapons.build("Arming sword", BLADE_LENGTH))
		weapon.set_meta("aurora_sword", true)
	var plan := pose(o)
	var arm: Vector4 = plan.arm
	visual.rotation = Vector3(0., float(o.rot_y), 0.)
	visual.position = o.pos
	ex.torso.rotation = Vector3(.15, arm.w, 0.)
	arm_node.rotation = Vector3(arm.x, 0., arm.y)
	arm_node.get_node("Elbow").rotation.x = arm.z
	weapon.global_transform = blade_frame(o, plan)
