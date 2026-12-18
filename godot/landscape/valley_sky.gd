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
	day.energy_multiplier = .72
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
	# Cine: brillo suave en lo más claro, un poco de contraste y color, y perspectiva aérea en la lejanía.
	env.glow_enabled = true
	env.glow_intensity = .38
	env.glow_bloom = .04
	env.glow_hdr_threshold = 1.05
	env.glow_hdr_scale = 1.6
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.07
	env.adjustment_saturation = 1.12
	env.fog_aerial_perspective = .18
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
	# Neblina de montaña: más fría y algo más fina, para que las cumbres no se laven en beige (vistas de los montes).
	env.fog_density = .00015 if gold else .0002
	env.fog_light_color = Color("#a8b5c1") if gold else Color("#a3b3bf")
	env.fog_sky_affect = .06 if gold else .15
	env.fog_sun_scatter = .05 if gold else .04 # menos velo claro al mirar hacia el sol desde lo alto
	sun.rotation_degrees = GOLD_ROTATION if gold else DAY_ROTATION
	sun.light_color = Color("#ffc78b") if gold else Color("#fff1d2")
	sun.light_energy = 1.37 if gold else 1.24
	sun.light_angular_distance = .77 if gold else .65
	sun.directional_shadow_max_distance = 190. if gold else 175.
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.shadow_blur = 1.5
	sun.light_volumetric_fog_energy = 1.18
	env.volumetric_fog_enabled = preset == 2
	env.volumetric_fog_density = 0.0
	env.volumetric_fog_length = 106.
	env.volumetric_fog_anisotropy = .40
