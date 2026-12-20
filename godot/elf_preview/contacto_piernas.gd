extends Node
var rig: Skeleton3D
var player: AnimationPlayer
var mats: Array[ShaderMaterial] = []
var float_mats: Array[ShaderMaterial] = []
var float_lag := 0.0
var float_speed := 0.0
var float_phase := 0.0
var float_amount := 0.0
const BONES := ["Thigh.L","Shin.L","Foot.L","Thigh.R","Shin.R","Foot.R"]
const KEYS := ["fit_hip_l","fit_knee_l","fit_ankle_l","fit_hip_r","fit_knee_r","fit_ankle_r"]
var ids: Array[int] = []

var avatar: Node3D
var outer_meshes: Array[MeshInstance3D] = []

func preparar(root: Node, owner_avatar: Node3D = null) -> void:
	avatar = owner_avatar
	player = root.find_children("*","AnimationPlayer",true,false)[0] as AnimationPlayer
	rig = root.find_children("*","Skeleton3D",true,false)[0] as Skeleton3D
	for id in BONES:
		ids.append(rig.find_bone(id))
	if ids.has(-1):
		return
	for part in ["vestido","bordado_hojas","bordado_nervios","vestido_exterior_2_L","vestido_exterior_2_R","vestido_exterior_3_L","vestido_exterior_3_R","velo_savia_L","velo_savia_R"]:
		var m := root.find_child(part,true,false) as MeshInstance3D
		if m == null or not (m.material_override is ShaderMaterial): continue
		var shader_mat := m.material_override as ShaderMaterial
		var margin := .005
		if part=="bordado_hojas": margin=.0074
		elif part=="bordado_nervios": margin=.0082
		elif String(part).begins_with("vestido_exterior_"): margin=.015
		elif String(part).begins_with("velo_savia_"): margin=.038
		shader_mat.set_shader_parameter("fit_margin",margin)
		if (String(part).begins_with("vestido_exterior_") or String(part).begins_with("velo_savia_")): outer_meshes.append(m)
		if not mats.has(shader_mat): mats.append(shader_mat)
		if (String(part).begins_with("vestido_exterior_") or String(part).begins_with("velo_savia_")) and not float_mats.has(shader_mat):
			float_mats.append(shader_mat)
	process_priority = 112
	_process(0.0)
	print("Argentum XII: leg clearance on ",mats.size()," skirt layers; body unchanged")

func _process(dt: float) -> void:
	if not is_instance_valid(rig) or mats.is_empty(): return
	var t := rig.global_transform
	for i in ids.size():
		var p := t * rig.get_bone_global_pose(ids[i]).origin
		for m in mats: m.set_shader_parameter(KEYS[i],p)
	var k1 := rig.get_bone_global_pose(ids[1]).origin
	var k2 := rig.get_bone_global_pose(ids[4]).origin
	var stride := smoothstep(.016, .100, maxf(absf(k1.z-k2.z),absf(rig.get_bone_global_pose(ids[2]).origin.z-rig.get_bone_global_pose(ids[5]).origin.z)))
	# The outer panels are anchored only up top. A slower spring follows
	# alternating steps, so the loose edge lags rather than copying the gown.
	var asleep := player.current_animation == "Loma_Dormir"
	var sitting := player.current_animation == "Loma_Sentada" # sentada: el faldón cae tal cual, sin la guarda de piernas de pie
	var idle := asleep or sitting or player.current_animation == "Idle_Vestido" or not player.is_playing() or is_zero_approx(player.speed_scale)
	var h := minf(dt,.032)
	var drive := 0.0 if idle else clampf((k1.z-k2.z)*8.0,-1.,1.)
	float_speed += ((drive-float_lag)*31.0-float_speed*7.6)*h
	float_lag += float_speed*h
	float_amount=lerpf(float_amount,0.0 if idle else .35+.65*stride,1.0-exp(-h*5.))
	if not idle: float_phase = fposmod(float_phase+h*(3.25+1.15*stride),TAU*25.)
	for m in float_mats:
		m.set_shader_parameter("outer_lag",float_lag)
		m.set_shader_parameter("outer_phase",float_phase)
		m.set_shader_parameter("outer_amount",float_amount)

	for m in mats:
		m.set_shader_parameter("fit_stride",stride)
		m.set_shader_parameter("fit_idle",idle)
		m.set_shader_parameter("fit_sleep",asleep)
		m.set_shader_parameter("fit_sit",sitting)
		if is_instance_valid(avatar):
			m.set_shader_parameter("fit_game_avatar",true)
			m.set_shader_parameter("fit_avatar_origin",avatar.global_position)
			m.set_shader_parameter("fit_avatar_up",avatar.global_basis.y.normalized())
		m.set_shader_parameter("fit_ready",true)
