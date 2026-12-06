extends Node3D

const FlyerShape := preload("res://scripts/game/flyer_shape.gd")

## Proporciones por jefe (petición del usuario; flyer_shape.gd): el Dragón Negro, más corpulento (cuerpo,
## cuello, cola y patas gruesos; alas algo más cortas respecto al cuerpo), aletea pesado; el wyvern, más
## ligero (cuerpo y patas finos, alas más largas) y con aleteo más rápido y amplio.
const LOOKS := {
	"dragon_negro": {
		"thick": {"Pelvis": Vector3(1.35, 1.0, 1.35), "Spine": Vector3(1.4, 1.0, 1.4), "Chest": Vector3(1.4, 1.05, 1.4),
			"Neck.Base": Vector3(1.45, 1.0, 1.45), "Neck.Upper": Vector3(1.35, 1.0, 1.35), "Head": Vector3(1.15, 1.1, 1.15),
			"Tail.01": Vector3(1.35, 1.0, 1.35), "Tail.02": Vector3(1.25, 1.0, 1.25), "Tail.03": Vector3(1.15, 1.0, 1.15),
			"Thigh.L": Vector3(1.45, 1.0, 1.45), "Thigh.R": Vector3(1.45, 1.0, 1.45), "Shin.L": Vector3(1.4, 1.0, 1.4), "Shin.R": Vector3(1.4, 1.0, 1.4),
			"Foot.L": Vector3(1.3, 1.1, 1.3), "Foot.R": Vector3(1.3, 1.1, 1.3),
			"Fore.Upper.L": Vector3(1.45, 1.0, 1.45), "Fore.Upper.R": Vector3(1.45, 1.0, 1.45),
			"Fore.Lower.L": Vector3(1.4, 1.0, 1.4), "Fore.Lower.R": Vector3(1.4, 1.0, 1.4),
			"Fore.Paw.L": Vector3(1.3, 1.1, 1.3), "Fore.Paw.R": Vector3(1.3, 1.1, 1.3)},
		"grow": {"Wing.Arm.L": Vector3.ONE * 0.9, "Wing.Arm.R": Vector3.ONE * 0.9},
		"amp": 1.0, "beat": 0.8,
	},
	"wyvern": {
		"thick": {"Pelvis": Vector3(0.8, 1.0, 0.8), "Spine": Vector3(0.78, 1.0, 0.78), "Chest": Vector3(0.82, 1.0, 0.82),
			"Neck.Base": Vector3(0.8, 1.0, 0.8), "Neck.Upper": Vector3(0.82, 1.0, 0.82),
			"Tail.01": Vector3(0.8, 1.0, 0.8), "Tail.02": Vector3(0.82, 1.0, 0.82),
			"Thigh.L": Vector3(0.75, 1.0, 0.75), "Thigh.R": Vector3(0.75, 1.0, 0.75), "Shin.L": Vector3(0.75, 1.0, 0.75), "Shin.R": Vector3(0.75, 1.0, 0.75)},
		"grow": {"Wing.Arm.L": Vector3.ONE * 1.15, "Wing.Arm.R": Vector3.ONE * 1.15},
		"amp": 1.3, "beat": 1.6,
	},
}

var kind := "" # "wyvern" / "dragon_negro" (creature_visual.gd lo pone antes de add_child)
var player: AnimationPlayer
var shape: FlyerShape
var mouth: Node3D # punta del hocico (BoneAttachment3D del hueso Head)
var glow: OmniLight3D # garganta encendida (aviso del aliento)
var glow_k := 0.0
var _last_action: StringName
var _flash_surfaces: Array[Dictionary] = []
var _flashing := false
var _t := 0.0


func _ready() -> void:
	if _last_action == &"":
		play_action(&"Idle")
	_dress()


func _dress() -> void:
	if shape != null or not LOOKS.has(kind):
		return
	var sk := find_child("*", true, false) as Skeleton3D
	for c in find_children("*", "Skeleton3D", true, false):
		sk = c as Skeleton3D
	if sk == null:
		return
	var L: Dictionary = LOOKS[kind]
	shape = FlyerShape.new()
	shape.name = "Proporciones"
	shape.thick = L.thick
	shape.grow = L.grow
	shape.wing_amp = L.amp
	sk.add_child(shape)
	var head := sk.find_bone("Head")
	if head >= 0:
		var ba := BoneAttachment3D.new()
		ba.name = "Cabeza"
		ba.bone_name = "Head"
		sk.add_child(ba)
		mouth = Node3D.new()
		mouth.name = "Boca"
		ba.add_child(mouth)
		mouth.position = _mouth_local(sk, head)
		glow = OmniLight3D.new()
		glow.name = "Garganta"
		glow.light_color = Color("#ff6a20")
		glow.omni_range = 7.0
		glow.light_energy = 0.0
		glow.shadow_enabled = false
		glow.visible = false
		mouth.add_child(glow)


## Punta del hocico en el espacio del hueso Head: el extremo delantero (-Z del modelo) del cráneo.
func _mouth_local(sk: Skeleton3D, head: int) -> Vector3:
	var tip := Vector3(0, 3.4, -2.6)
	for mi in find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if String(m.name).contains("Skull") and m.mesh != null:
			var a := m.get_aabb()
			var c := a.get_center()
			tip = m.transform * Vector3(c.x, c.y - a.size.y * 0.12, a.position.z + a.size.z * 0.08)
	return sk.get_bone_global_rest(head).affine_inverse() * tip


func play_action(action: StringName, restart := false) -> void:
	if player == null:
		player = find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player == null or not player.has_animation(action) or (action == _last_action and not restart):
		return
	var clip := player.get_animation(action)
	clip.loop_mode = Animation.LOOP_NONE if action == &"Roar" else Animation.LOOP_LINEAR
	if restart and action == _last_action:
		player.stop()
	player.play(action, 0.14 if _last_action != &"" else 0.0)
	_last_action = action


## La simulación del jefe usa +Z como frente. El giro del modelo está en wyvern.tscn.
## Poses: 0 normal, 1 rugido / aviso (cabeza en alto, garganta encendida), 2 picado, 3 escupiendo fuego.
## Movimiento (petición del usuario): se inclina en los giros (alabeo según la velocidad de giro), se
## encabrita al despegar y al aterrizar (cuerpo erguido y aleteo más fuerte cerca del suelo), el dragón
## aletea lento y pesado y el wyvern rápido y nervioso, más deprisa cuanto más corre.
const MOTION := {
	"dragon_negro": {"bank": 0.32, "bank_k": 2.5, "beat": 0.75, "beat_fast": 1.25, "flare": -0.55, "climb_pitch": 0.05},
	"wyvern": {"bank": 0.75, "bank_k": 7.0, "beat": 1.5, "beat_fast": 2.3, "flare": -0.35, "climb_pitch": 0.09},
	"": {"bank": 0.4, "bank_k": 4.0, "beat": 1.0, "beat_fast": 1.4, "flare": -0.3, "climb_pitch": 0.05},
}
var bank := 0.0 # alabeo actual (rotation.z)
var flare := 0.0 # 0..1: despegue / aterrizaje
var _last_yaw := INF
var _last_y := INF
var yaw_rate := 0.0
var climb := 0.0 # m/s vertical (suavizado)


func motion() -> Dictionary:
	return MOTION.get(kind, MOTION[""])


func anim_boss(entity: Dictionary, speed: float, dt: float) -> void:
	_t += dt
	var M := motion()
	var pose := int(entity.get("pose", 0))
	var y := float(entity.get("y", 0.0))
	var yaw := float(entity.get("rot_y", 0.0))
	if dt > 0.0:
		if _last_yaw != INF:
			yaw_rate = lerpf(yaw_rate, wrapf(yaw - _last_yaw, -PI, PI) / dt, 1.0 - exp(-6.0 * dt))
		if _last_y != INF:
			climb = lerpf(climb, (y - _last_y) / dt, 1.0 - exp(-5.0 * dt))
	_last_yaw = yaw
	_last_y = y
	var flying := y > 0.35 or speed > 0.4
	# despegue / aterrizaje: cerca del suelo y subiendo o bajando
	var near_ground := clampf(1.0 - (y - 0.3) / 6.0, 0.0, 1.0)
	var want_flare := near_ground * clampf(absf(climb) / 2.0, 0.0, 1.0) if flying and pose != 2 else 0.0
	flare = lerpf(flare, want_flare, 1.0 - exp(-5.0 * dt))
	var next: StringName = &"Wingbeat" if flying or pose == 2 else &"Idle"
	if pose == 1 or (pose == 3 and not flying):
		next = &"Roar"
	play_action(next)
	if player != null:
		if _last_action == &"Wingbeat":
			# aleteo: lento y pesado en crucero, más rápido al despegar, al subir o a gran velocidad
			var effort := clampf(maxf(flare, climb / 6.0) + speed / 40.0, 0.0, 1.0)
			player.speed_scale = lerpf(float(M.beat), float(M.beat_fast), effort) * (0.35 if pose == 2 else 1.0)
		else:
			player.speed_scale = 1.0
	# cabeceo: hacia delante en crucero, mucho en picado, erguido al despegar/aterrizar, hacia abajo
	# escupiendo en vuelo; sube la nariz al ascender
	var pitch := 0.62 if pose == 2 else (-0.12 if pose == 1 else (0.45 if pose == 3 and flying else (0.32 if flying else 0.0)))
	if flying and pose != 2:
		pitch -= clampf(climb * float(M.climb_pitch), -0.25, 0.3)
		pitch = lerpf(pitch, float(M.flare), flare)
	rotation.x = lerp_angle(rotation.x, pitch, 1.0 - exp(-6.0 * dt))
	# alabeo en los giros (ala de dentro abajo); en tierra, nada
	var want_bank := clampf(-yaw_rate * 0.45, -float(M.bank), float(M.bank)) if flying else 0.0
	bank = lerpf(bank, want_bank, 1.0 - exp(-float(M.bank_k) * dt))
	rotation.z = bank
	var k := 1.0 - exp(-10.0 * dt)
	var want_glow := 1.0 if pose == 3 else (0.7 if pose == 1 and kind == "dragon_negro" else 0.0)
	glow_k = lerpf(glow_k, want_glow, k)
	if shape != null:
		shape.jaw = lerpf(shape.jaw, 0.55 if pose == 3 else (0.3 if pose == 1 else 0.0), k)
		shape.neck_lift = lerpf(shape.neck_lift, (-0.18 if pose == 1 else (0.12 if pose == 3 else 0.0)) if kind == "dragon_negro" else 0.0, k)
	if glow != null:
		glow.visible = glow_k > 0.02
		glow.light_energy = glow_k * (5.0 + 2.0 * sin(_t * 23.0) + 1.5 * sin(_t * 37.0))
		glow.omni_range = 7.0 * maxf(1.0, global_transform.basis.get_scale().x if is_inside_tree() else 1.0)


## Boca en el mundo (para el chorro de fuego); null si el modelo no tiene hueso Head.
func mouth_pos():
	if mouth != null and mouth.is_inside_tree():
		return mouth.global_position
	return null


func hit_flash(intensity: float, tint: String) -> void:
	if intensity <= 0.0 and not _flashing:
		return
	if _flash_surfaces.is_empty():
		var unique := {}
		for child in find_children("*", "MeshInstance3D", true, false):
			var mesh_node := child as MeshInstance3D
			if mesh_node.mesh == null:
				continue
			for i in mesh_node.mesh.get_surface_count():
				var source := mesh_node.get_active_material(i)
				# StandardMaterial3D (estilo clásico) o el material toon del estilo anime (ShaderMaterial con emisión)
				var toon: bool = source is ShaderMaterial and source.shader != null and source.shader.code.contains("uniform float emission_energy")
				if not (source is StandardMaterial3D or toon):
					continue
				if not unique.has(source):
					var copy: Material = source.duplicate()
					unique[source] = copy
					_flash_surfaces.append({"local": copy, "base": source, "toon": toon})
				mesh_node.set_surface_override_material(i, unique[source])
	_flashing = intensity > 0.0
	for entry in _flash_surfaces:
		if entry.toon:
			var lt: ShaderMaterial = entry.local
			var bt: ShaderMaterial = entry.base
			lt.set_shader_parameter("emission", Color(tint) if _flashing else bt.get_shader_parameter("emission"))
			lt.set_shader_parameter("emission_energy", 4.0 * intensity if _flashing else bt.get_shader_parameter("emission_energy"))
			lt.set_shader_parameter("use_emission_tex", false if _flashing else bt.get_shader_parameter("use_emission_tex"))
			continue
		var local: StandardMaterial3D = entry.local
		var base: StandardMaterial3D = entry.base
		local.emission_enabled = true if _flashing else base.emission_enabled
		local.emission = Color(tint) if _flashing else base.emission
		local.emission_energy_multiplier = 4.0 * intensity if _flashing else base.emission_energy_multiplier
