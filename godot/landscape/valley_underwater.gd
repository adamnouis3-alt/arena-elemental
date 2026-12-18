## Vista bajo el agua: cuando la cámara queda por debajo de la superficie (nadando, buceando, vadeando
## hondo) el mundo se tiñe de verde azulado con niebla corta, el techo del agua se ve desde abajo con su
## ventana de luz y cáusticas, y flotan motas en suspensión. Solo visual. Se apaga con --sin-subacuatico.
extends Node3D

const Land := preload("res://landscape/valley_data.gd")
const WaterMotion := preload("res://landscape/water_motion.gd")
const SHADER := preload("res://landscape/valley_underwater.gdshader")

var main
var ceiling: MeshInstance3D
var motes: CPUParticles3D
var mat: ShaderMaterial
var u := 0.0 # 0 = fuera, 1 = sumergido del todo (suavizado)
var surface_y := 0.0
var t := 0.0
var base := {}


static func enabled() -> bool:
	return not OS.get_cmdline_user_args().has("--sin-subacuatico") and DisplayServer.get_name() != "headless"


static func install(main_node):
	if not enabled(): return null
	var n = load("res://landscape/valley_underwater.gd").new()
	n.main = main_node
	n.name = "ValleyUnderwater"
	main_node.add_child(n)
	return n


func _ready() -> void:
	mat = ShaderMaterial.new()
	mat.shader = SHADER
	var plane := PlaneMesh.new()
	plane.size = Vector2(900, 900)
	plane.subdivide_width = 1
	plane.subdivide_depth = 1
	ceiling = MeshInstance3D.new()
	ceiling.mesh = plane
	ceiling.material_override = mat
	ceiling.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ceiling.set_meta("no_toon", true)
	ceiling.extra_cull_margin = 16384.0
	ceiling.visible = false
	add_child(ceiling)
	motes = CPUParticles3D.new()
	motes.amount = 260
	motes.lifetime = 6.0
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(9, 5, 9)
	motes.direction = Vector3.UP
	motes.spread = 180.0
	motes.gravity = Vector3(0, .04, 0)
	motes.initial_velocity_min = .02
	motes.initial_velocity_max = .12
	motes.local_coords = false
	motes.emitting = false
	var q := QuadMesh.new()
	q.size = Vector2(.035, .035)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(.8, 1.0, .95, .55)
	q.material = m
	motes.mesh = q
	add_child(motes)


## Altura de la superficie del agua bajo la cámara, o NO_SURFACE.
func _surface(p: Vector3) -> float:
	var w = main.world
	if w == null or not w.has_meta("valley_water"): return WaterMotion.NO_SURFACE
	var water: WaterMotion = w.get_meta("valley_water")
	var ground := Land.ground(p.x, p.z)
	return water.surface_at(Vector2(p.x, p.z), ground)


func _process(dt: float) -> void:
	if main == null or main.world == null or main.cam == null: return
	t += dt
	var cam: Camera3D = main.cam
	var cp := cam.global_position
	var sy := _surface(cp)
	var under := sy != WaterMotion.NO_SURFACE and cp.y < sy - .02
	if under:
		surface_y = sy
	u = move_toward(u, 1.0 if under else 0.0, dt * (7.0 if under else 5.0))
	var show := u > .01
	ceiling.visible = under
	if under:
		ceiling.global_position = Vector3(cp.x, surface_y, cp.z)
	mat.set_shader_parameter("t", t)
	motes.emitting = under
	if under:
		motes.global_position = cp
	_env(show)


func _env(show: bool) -> void:
	var env: Environment = main.env
	if env == null or env.fog_mode == Environment.FOG_MODE_DEPTH: return # mina
	if not show:
		if not base.is_empty():
			env.fog_density = base.density
			env.fog_light_color = base.color
			env.fog_sky_affect = base.sky
			env.adjustment_enabled = base.adj
			env.adjustment_saturation = base.sat
			env.adjustment_brightness = base.bri
			base = {}
		return
	if base.is_empty():
		base = {"density": env.fog_density, "color": env.fog_light_color, "sky": env.fog_sky_affect, "adj": env.adjustment_enabled, "sat": env.adjustment_saturation, "bri": env.adjustment_brightness}
	# Más profundo = más oscuro y cerrado.
	var depth := clampf(surface_y - main.cam.global_position.y, 0.0, 12.0)
	var dark := 1.0 - clampf(depth / 14.0, 0.0, .6)
	env.fog_density = lerpf(float(base.density), .055 + depth * .004, u)
	env.fog_light_color = (base.color as Color).lerp(Color(.05, .28, .32) * dark, u)
	env.fog_sky_affect = lerpf(float(base.sky), 1.0, u)
	env.adjustment_enabled = true
	env.adjustment_saturation = lerpf(float(base.sat), 1.15, u)
	env.adjustment_brightness = lerpf(float(base.bri), .92, u)
