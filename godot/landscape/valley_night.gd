## Noche del valle. El valle solo tenía cielos fijos (día, hora dorada, bruma: valley_sky.gd) y el reloj del juego
## no lo oscurecía nunca; ahora, según Weather.sky(world).day, cada preset se funde con la noche: el sol pasa a ser
## luz de luna plateada (desde donde estaba la luz del preset), ambiente y niebla azules, y un cielo de noche con
## estrellas y luna (valley_night_sky.gdshader) que entra cuando el cielo de día ya está casi apagado. De día no
## toca nada. main.gd: capture() tras cada ValleySky.apply y tick() en cada _update_sky. --sin-noche lo apaga.
extends RefCounted

const Weather := preload("res://scripts/sim/weather.gd")
const NIGHT_SKY := preload("res://landscape/valley_night_sky.gdshader")
const ElfNight := preload("res://elf_preview/elf_night.gd")
const MOON := Color(0.62, 0.72, 1.0)
const MOON_ENERGY := 0.34
const AMB_NIGHT := Color(0.36, 0.44, 0.66)
const FOG_NIGHT := Color(0.085, 0.11, 0.17)
const SWAP := 0.02 # a partir de aquí el cielo es el de noche (que reproduce el del preset y añade ocaso y estrellas)

static func enabled() -> bool:
	return not OS.get_cmdline_user_args().has("--sin-noche")

## Guarda los valores del preset recién aplicado (la noche se calcula siempre desde ellos).
static func capture(main) -> void:
	var env: Environment = main.env
	var sun: DirectionalLight3D = main.sun
	if env == null or sun == null: return
	main.set_meta("valley_night_base", {
		"sky": env.sky, "bg": env.background_energy_multiplier,
		"amb": env.ambient_light_color, "amb_e": env.ambient_light_energy, "amb_sky": env.ambient_light_sky_contribution,
		"fog": env.fog_light_color, "fog_sun": env.fog_sun_scatter, "exp": env.tonemap_exposure,
		"sun": sun.light_color, "sun_e": sun.light_energy, "gold": main.valley_mode != 0,
		"fog_d": env.fog_density, "fog_sky": env.fog_sky_affect, "sat": 1.12,
	})

static func night_k(world) -> float:
	return clampf(1.0 - float(Weather.sky(world).day), 0.0, 1.0)

static func tick(main) -> void:
	if not enabled() or main.world == null: return
	if not main.has_meta("valley_night_base"): capture(main)
	var b: Dictionary = main.get_meta("valley_night_base")
	var env: Environment = main.env
	var sun: DirectionalLight3D = main.sun
	var n := smoothstep(0.0, 1.0, night_k(main.world))
	_elf_lighting(main, n)
	var dusk := 4.0 * n * (1.0 - n)
	# sol → luna; en el paso, un poco de naranja
	sun.light_color = (b.sun as Color).lerp(Color(1.0, 0.6, 0.38), dusk * 0.45).lerp(MOON, smoothstep(0.35, 0.8, n))
	sun.light_energy = lerpf(float(b.sun_e), MOON_ENERGY, smoothstep(0.1, 0.75, n))
	env.ambient_light_sky_contribution = lerpf(float(b.amb_sky), 0.0, n)
	env.ambient_light_color = (b.amb as Color).lerp(Color(0.85, 0.62, 0.7), dusk * 0.35).lerp(AMB_NIGHT, n)
	env.ambient_light_energy = lerpf(float(b.amb_e), 0.38, n)
	env.fog_light_color = (b.fog as Color).lerp(Color(0.72, 0.52, 0.5), dusk * 0.3).lerp(FOG_NIGHT, n)
	env.fog_sun_scatter = lerpf(float(b.fog_sun), 0.02, n)
	env.tonemap_exposure = lerpf(float(b.exp), float(b.exp) * 1.18, n)
	# cielo: el de día se apaga; pasado SWAP entra el de noche, que sigue el mismo apagado
	var dim := lerpf(1.0, 0.1, smoothstep(0.0, 0.55, n)) * lerpf(1.0, 0.35, smoothstep(0.55, 1.0, n))
	if n < SWAP and main.get("valley_weather") == null: # con clima (valley_weather.gd) las nubes van siempre en el cielo de noche
		if env.sky != b.sky: env.sky = b.sky
		env.background_energy_multiplier = float(b.bg) * dim
		return
	var night_sky: Sky = main.get_meta("valley_night_sky") if main.has_meta("valley_night_sky") else null
	if night_sky == null:
		night_sky = Sky.new()
		night_sky.sky_material = ShaderMaterial.new()
		night_sky.sky_material.shader = NIGHT_SKY
		main.set_meta("valley_night_sky", night_sky)
	var m: ShaderMaterial = night_sky.sky_material
	var gold: bool = b.gold
	m.set_shader_parameter("hdr", load("res://landscape/assets/golden-sky.hdr" if gold else "res://landscape/assets/puresky.hdr"))
	m.set_shader_parameter("rotation_u", 0.38923069 if gold else 0.0)
	m.set_shader_parameter("hdr_k", dim * (1.0 if gold else 0.94))
	m.set_shader_parameter("night", smoothstep(0.45, 1.0, n))
	m.set_shader_parameter("gold", gold)
	m.set_shader_parameter("dusk", smoothstep(0.0, 0.25, n) * (1.0 - smoothstep(0.42, 0.78, n))) # el ocaso del cielo acaba antes
	m.set_shader_parameter("moon_dir", sun.global_transform.basis.z)
	if env.sky != night_sky: env.sky = night_sky
	env.background_energy_multiplier = float(b.bg)


# Keep night adaptation opt-out only for repeatable comparison; environment remains unchanged.
static func _elf_lighting(main, n:float) -> void:
	if OS.get_cmdline_user_args().has("--sin-luz-elfa-nocturna"):return
	var elf:Node3D=main.get("planta_elf")
	if not is_instance_valid(elf) or not elf.loaded:return
	var adapt:Node=elf.get_node_or_null("ElfNightAdaptation")
	if adapt==null:
		adapt=ElfNight.new()
		adapt.name="ElfNightAdaptation"
		elf.add_child(adapt)
		adapt.install(elf)
	adapt.update(elf, main.cam, n)
