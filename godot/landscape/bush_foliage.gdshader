shader_type spatial;
// Arbustos de tarjetas con recorte alfa (berry_bushes.gd, bush_cards.gd).
// INSTANCE_CUSTOM: xy = empuje en XZ del mundo (quien atraviesa la mata), z = sacudida 0..1,
// w = 1 con bayas / 0 recogido (las tarjetas de bayas pasan a la celda de hojas).
render_mode cull_disabled, diffuse_burley;
#include "res://landscape/weather_surface.gdshaderinc"

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float alpha_cut = 0.42;
uniform float wind_strength = 1.0;
uniform vec2 wind_dir = vec2(0.81, 0.58);
uniform float bush_height = 1.25;
uniform vec3 backlight_tint : source_color = vec3(0.32, 0.38, 0.16);

varying float vshade;
varying flat float berries;

float hash1(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float phase = hash1(floor(root.xz * 3.0)) * 6.2831;
	float h = clamp(VERTEX.y / bush_height, 0.0, 1.0);
	float bend = h * h * (0.6 + 0.4 * h);
	vec4 c = INSTANCE_CUSTOM;
	berries = c.w;
	// Viento: vaivén lento de la mata, ráfagas y temblor de las hojas (más en las puntas).
	float gust = 0.55 + 0.45 * sin(TIME * 0.43 + root.x * 0.021 + root.z * 0.017);
	float sway = sin(TIME * 1.6 + phase) * 0.045 + sin(TIME * 3.7 + phase * 1.7 + VERTEX.x * 2.1) * 0.016;
	vec3 off = vec3(wind_dir.x, 0.0, wind_dir.y) * sway * gust * wind_strength * (1. + .4 * wx_wind.z * wx_wind.z) * bend;
	float flutter = sin(TIME * 9.0 + dot(VERTEX, vec3(7.3, 5.1, 3.7)) + phase) * 0.012 * h * wind_strength;
	off += vec3(flutter, flutter * 0.6, -flutter);
	// Quien atraviesa la mata la abre y la aplasta un poco; al salir, se sacude.
	vec2 push = c.xy;
	off.xz += push * 0.42 * bend;
	off.y -= length(push) * 0.18 * bend;
	float shake = sin(TIME * 21.0 + phase + VERTEX.y * 7.0) * c.z * 0.07 * h;
	off += vec3(shake, 0.0, shake * 0.8) + vec3(-push.y, 0.0, push.x) * shake * 0.6;
	// Desplazamiento en el mundo → espacio local de la instancia (rotada y escalada).
	VERTEX += inverse(mat3(MODEL_MATRIX)) * off;
	vshade = COLOR.a;
}

void fragment() {
	vec2 uv = UV;
	// Mata ya recogida: las tarjetas de bayas (celda 2, abajo a la izquierda) se leen como hojas.
	if (berries < 0.5 && uv.x < 0.5 && uv.y > 0.5) uv.y -= 0.5;
	vec4 t = texture(atlas, uv);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	// El interior de la mata queda en penumbra (oclusión pintada por tarjeta).
	// Algo más apagado que el atlas: el resto del valle es de tonos terrosos.
	vec3 leaf = t.rgb * COLOR.rgb * mix(0.52, 1.0, vshade);
	ALBEDO = mix(vec3(dot(leaf, vec3(0.3, 0.59, 0.11))), leaf, 0.82) * 0.86;
	// Normales esféricas: sin invertirlas en la cara trasera la mata se ilumina como un volumen.
	if (!FRONT_FACING) NORMAL = -NORMAL;
	ROUGHNESS = 0.82;
	SPECULAR = 0.28;
	BACKLIGHT = backlight_tint * vshade;
	AO = mix(0.55, 1.0, vshade);
	AO_LIGHT_AFFECT = 0.35;
	WX_LEAF(.75, .75)
}
