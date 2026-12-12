## Repaso de luz y color: los shaders nuevos compilan (agua con fresnel/espuma/luz, hierba con manchas, follaje con
## variación de tono), el post-proceso anime es suave y la luz de noche/ocaso deja leer el paisaje.
extends RefCounted

const FxSky := preload("res://scripts/game/fx_sky.gd")
const Props := preload("res://scripts/game/world_props.gd")
const Weather := preload("res://scripts/sim/weather.gd")


func run(h) -> void:
	var ws := Shader.new()
	ws.code = FxSky.WATER_ANIME_SHADER
	h.ok(ws.get_shader_uniform_list().any(func(u): return u.name == "lum"), "agua anime: uniform lum (apagado de noche)")
	h.ok(ws.get_shader_uniform_list().any(func(u): return u.name == "sky_col"), "agua anime: uniform sky_col (fresnel)")
	h.ok(Props.GRASS_SHADER.contains("vGV"), "hierba con manchas de tono")
	var ts := Props.toon_variant(Props.TREE_SHADER)
	h.ok(ts.code.contains("tv") and ts.code.contains("TOON_LEAFY"), "follaje con variación de tono por árbol")
	var env := Environment.new()
	FxSky.apply_anime_post(env)
	h.ok(env.adjustment_contrast <= 1.08 and env.adjustment_saturation >= 1.08, "post anime: contraste suave, color vivo")
	h.ok(env.glow_intensity <= 0.3, "bloom suave")
	var gt: GradientTexture1D = env.adjustment_color_correction
	h.ok(gt != null and gt.gradient.get_point_count() == 3, "gradación con medios tonos (sombras frías, luces cálidas)")
	var fog_n: Color = Weather.FOG_NIGHT
	h.ok(fog_n.b > fog_n.r, "niebla de noche azulada")
	h.finished = true
