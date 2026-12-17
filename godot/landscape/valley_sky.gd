extends RefCounted

const GOLD_SHADER := preload("res://landscape/golden_sky.gdshader")
const DAY_HDR := preload("res://landscape/assets/puresky.hdr")
const GOLD_HDR := preload("res://landscape/assets/golden-sky.hdr")
const DAY_ROTATION := Vector3(-35.0, -62.0, 0.0)
const GOLD_ROTATION := Vector3(-19.07, -104.0, 0.0)


static func create(root: Node3D) -> Dictionary:
	var day_sky := Sky.new()
	var day := PanoramaSkyMaterial.new()
	day.panorama = DAY_HDR
	day.energy_multiplier = .63
	day_sky.sky_material = day
	var gold_sky := Sky.new()
	var gold := ShaderMaterial.new()
	gold.shader = GOLD_SHADER
	gold.set_shader_parameter("hdr", GOLD_HDR)
	gold_sky.sky_material = gold
	gold_sky.process_mode = Sky.PROCESS_MODE_QUALITY
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	# Tight contact around roots and rocks without wide, dark halos.
	env.ssao_radius = 1.18
	env.ssao_intensity = 1.34
	env.fog_enabled = true
	env.fog_sky_affect = 0.07
	env.volumetric_fog_density = 0.0

	var world := WorldEnvironment.new()
	world.environment = env
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.shadow_normal_bias = .70
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_max_distance = 145.0

	var state := {
		"env": env,
		"sun": sun,
		"sky_day": day_sky,
		"sky_gold": gold_sky,
	}
	apply(state, 0)
	root.add_child(world)
	root.add_child(sun)
	return state


static func apply(state: Dictionary, preset: int) -> void:
	var env: Environment = state["env"]
	var sun: DirectionalLight3D = state["sun"]
	var gold := preset != 0
	env.sky = state["sky_gold"] if gold else state["sky_day"]
	env.sky_rotation = Vector3.ZERO
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR if gold else Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color("#a6bacf") if gold else Color.WHITE
	env.ambient_light_energy = .63 if gold else .50
	env.ambient_light_sky_contribution = .10 if gold else .8
	# Keep the valley's longer sight lines; use Pinewater's color and sun alignment.
	env.fog_density = .00046 if gold else .00055
	env.fog_light_color = Color("#c1bba8") if gold else Color("#acb9bc")
	env.fog_sky_affect = .06 if gold else .15
	env.fog_sun_scatter = .055 if gold else .05
	sun.rotation_degrees = GOLD_ROTATION if gold else DAY_ROTATION
	sun.light_color = Color("#ffc78b") if gold else Color("#fff1d2")
	sun.light_energy = 1.37 if gold else 1.24
	sun.light_angular_distance = .77 if gold else .65
	sun.directional_shadow_max_distance = 133. if gold else 122.
	sun.light_volumetric_fog_energy = 1.18
	env.volumetric_fog_enabled = preset == 2
	env.volumetric_fog_density = 0.0
	env.volumetric_fog_length = 106.
	env.volumetric_fog_anisotropy = .40
