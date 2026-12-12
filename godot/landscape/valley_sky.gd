extends RefCounted

const CLOUD_SHADER := preload("res://landscape/valley_clouds.gdshader")
const DAY_HDR := "res://landscape/assets/puresky.hdr"
const GOLD_HDR := "res://landscape/assets/golden-sky.hdr"
const DAY_ROTATION := Vector3(-47.9, 34.2, 0.0)
const GOLD_ROTATION := Vector3(-19.07, -104.0, 0.0)


static func create(root: Node3D) -> Dictionary:
	var day := _load_panorama(DAY_HDR)
	var gold := _load_panorama(GOLD_HDR)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.ssao_radius = 1.6
	env.ssao_intensity = 1.1
	env.fog_enabled = true
	env.fog_sky_affect = 0.07
	env.volumetric_fog_density = 0.0

	var world := WorldEnvironment.new()
	world.environment = env
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 145.0

	var state := {
		"env": env,
		"sun": sun,
		"sky_day": _make_sky(day, 0.0, DAY_ROTATION, 0.54, 0.0),
		"sky_gold": _make_sky(gold, 0.38923069, GOLD_ROTATION, 0.50, 0.0),
		"sky_overcast": _make_sky(day, 0.0, DAY_ROTATION, 0.28, 1.0),
	}
	apply(state, 0)
	root.add_child(world)
	root.add_child(sun)
	return state


static func apply(state: Dictionary, preset: int) -> void:
	var env: Environment = state["env"]
	var sun: DirectionalLight3D = state["sun"]
	env.volumetric_fog_enabled = preset == 2
	env.volumetric_fog_density = 0.0

	match preset:
		1, 2:
			env.sky = state["sky_gold"]
			env.ambient_light_color = Color("#a6bacf")
			env.ambient_light_energy = 0.68
			env.fog_density = 0.00046
			env.fog_light_color = Color("#b9b8a2")
			sun.rotation_degrees = GOLD_ROTATION
			sun.light_color = Color("#ffc78b")
			sun.light_energy = 1.37
			sun.light_angular_distance = 0.68
		3:
			env.sky = state["sky_overcast"]
			env.ambient_light_color = Color("#b4c0cc")
			env.ambient_light_energy = 0.84
			env.fog_density = 0.00060
			env.fog_light_color = Color("#aeb8bf")
			sun.rotation_degrees = DAY_ROTATION
			sun.light_color = Color("#e1e8ef")
			sun.light_energy = 0.34
			sun.light_angular_distance = 8.0
		_:
			env.sky = state["sky_day"]
			env.ambient_light_color = Color("#b1c2d2")
			env.ambient_light_energy = 0.72
			env.fog_density = 0.00032
			env.fog_light_color = Color("#b9c4c8")
			sun.rotation_degrees = DAY_ROTATION
			sun.light_color = Color("#fff3e3")
			sun.light_energy = 1.22
			sun.light_angular_distance = 0.75


static func _load_panorama(path: String) -> Texture2D:
	if ResourceLoader.exists(path, "Texture2D"):
		return load(path) as Texture2D
	# Support the source HDR before an editor import has run.
	var image := Image.load_from_file(path)
	if image == null or image.is_empty():
		return null
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func _make_sky(
	panorama: Texture2D, rotation_u: float, sun_rotation: Vector3,
	cloud_threshold: float, overcast: float
) -> Sky:
	var material := ShaderMaterial.new()
	material.shader = CLOUD_SHADER
	material.set_shader_parameter("hdr", panorama)
	material.set_shader_parameter("rotation_u", rotation_u)
	material.set_shader_parameter("sun_direction", Basis.from_euler(sun_rotation * (PI / 180.0)).z)
	material.set_shader_parameter("cloud_threshold", cloud_threshold)
	material.set_shader_parameter("overcast", overcast)

	var sky := Sky.new()
	sky.sky_material = material
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	return sky
