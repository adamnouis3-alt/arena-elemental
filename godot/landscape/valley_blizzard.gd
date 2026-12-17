## Ventisca de las cumbres: por encima de ~90 m nieva y sopla el viento; hacia los 125 m es un
## temporal blanco (copos horizontales, ráfagas, niebla cerrada). Solo visual, no toca la simulación.
## Se apaga con --sin-ventisca. Usa su propio ruido (nada de w.rnd).
extends Node3D

const LOW := 88.0
const HIGH := 126.0
const FLAKES := 5000

var main
var snow: CPUParticles3D
var haze: CPUParticles3D
var k := 0.0 # intensidad suavizada 0..1
var t := 0.0
var base_density := -1.0
var base_color := Color.WHITE
var _noise := FastNoiseLite.new()

static func enabled() -> bool:
	return not OS.get_cmdline_user_args().has("--sin-ventisca") and DisplayServer.get_name() != "headless"

static func install(main_node, _world, _env = null):
	if not enabled(): return null
	var b = load("res://landscape/valley_blizzard.gd").new()
	b.main = main_node
	b.name = "ValleyBlizzard"
	main_node.add_child(b)
	return b

## 0..1 según la altura del suelo bajo el jugador (suelo del valle, sin el nivel del agua).
static func altitude_k(y: float) -> float:
	return smoothstep(LOW, HIGH, y)

func _ready() -> void:
	_noise.seed = 4411
	_noise.frequency = 0.045
	snow = _make_flakes(FLAKES, Vector2(0.16, 0.16), 1.0, 1.1)
	haze = _make_flakes(90, Vector2(5.0, 3.0), 0.05, 1.6) # jirones grandes y suaves de nieve en suspensión
	add_child(snow)
	add_child(haze)

func _make_flakes(n: int, size: Vector2, alpha: float, life: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = n
	p.lifetime = life
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(20, 9, 20)
	p.direction = Vector3.DOWN
	p.spread = 14.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.0
	p.local_coords = false
	p.emitting = false
	var q := QuadMesh.new()
	q.size = size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.no_depth_test = false
	m.albedo_texture = _soft_disc()
	q.material = m
	p.mesh = q
	p.color = Color(1, 1, 1, alpha)
	return p

func _soft_disc() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var tx := GradientTexture2D.new()
	tx.gradient = g
	tx.fill = GradientTexture2D.FILL_RADIAL
	tx.fill_from = Vector2(.5, .5)
	tx.fill_to = Vector2(1, .5)
	tx.width = 32
	tx.height = 32
	return tx

func _process(dt: float) -> void:
	if main == null or main.world == null or snow == null: return
	t += dt
	var pos: Vector3 = main.world.P.pos
	var target := altitude_k(pos.y)
	k += (target - k) * minf(1.0, dt * 0.6)
	# Ráfagas: el temporal sube y baja con un ruido lento, nunca se calma del todo en lo alto.
	var gust := 0.55 + 0.45 * (_noise.get_noise_1d(t * 6.0) * 0.5 + 0.5) * 1.6
	gust = clampf(gust, 0.3, 1.0)
	var strength := k * gust
	var on := k > 0.02
	snow.emitting = on
	haze.emitting = on and strength > 0.45
	var cam: Camera3D = main.cam
	var at: Vector3 = (cam.global_position if cam != null else pos)
	snow.global_position = at + Vector3(0, 6, 0)
	haze.global_position = at + Vector3(0, 3, 0)
	# Viento del oeste con deriva lenta; en lo alto casi horizontal.
	var ang := 0.35 * sin(t * 0.07) + 0.2 * _noise.get_noise_1d(t * 3.0)
	var wind := Vector3(cos(ang), 0, sin(ang)) * (4.0 + 26.0 * strength)
	snow.gravity = Vector3(wind.x, -(2.2 + 2.0 * (1.0 - strength)), wind.z)
	snow.initial_velocity_min = 1.0 + 3.0 * strength
	snow.initial_velocity_max = 3.0 + 6.0 * strength
	snow.color = Color(0.96, 0.98, 1.0, clampf(0.45 + 0.5 * strength, 0.0, 0.95))
	haze.gravity = Vector3(wind.x * 1.2, -0.6, wind.z * 1.2)
	haze.color = Color(0.95, 0.97, 1.0, 0.03 + 0.05 * strength)
	_fog(strength)

func _fog(strength: float) -> void:
	var env: Environment = main.env
	if env == null or env.fog_mode == Environment.FOG_MODE_DEPTH: return # dentro de una mina
	if strength < 0.01 and base_density < 0.0: return
	if strength < 0.01:
		env.fog_density = base_density
		env.fog_light_color = base_color
		base_density = -1.0
		return
	if base_density < 0.0:
		base_density = env.fog_density
		base_color = env.fog_light_color
	# Cada fotograma se parte de la niebla de base: si el cielo la cambia, se vuelve a leer al calmarse.
	env.fog_density = base_density * (1.0 + 9.0 * strength) + 0.004 * strength
	env.fog_light_color = base_color.lerp(Color(0.80, 0.85, 0.92), clampf(strength * 0.85, 0.0, 0.85))
