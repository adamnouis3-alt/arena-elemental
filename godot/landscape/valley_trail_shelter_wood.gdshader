shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://landscape/weather_surface.gdshaderinc"

float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * .1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float wood_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(cell), hash21(cell + vec2(1., 0.)), f.x),
		mix(hash21(cell + vec2(0., 1.)), hash21(cell + 1.), f.x), f.y);
}

float streak(float value, float low, float high) {
	float filter_width = min(fwidth(value), .45);
	return smoothstep(low - filter_width, high + filter_width, value) * (1. - filter_width);
}

void fragment() {
	// U cruza la fibra, V sigue la tabla. Cada pieza parte de una veta distinta.
	vec2 p = UV + vec2(UV2.y * .163, UV2.y * .713);
	vec2 knot_grid = p * vec2(5., 1.8);
	vec2 cell = floor(knot_grid);
	vec2 knot = fract(knot_grid) - vec2(.31 + hash21(cell) * .40, .33 + hash21(cell + 13.) * .33);
	float r = length(knot * vec2(2.5, 1.18));
	float burl = (1. - smoothstep(.08, .47, r)) * smoothstep(.27, .70, hash21(cell + 8.));
	float warped = p.x + .015 * wood_noise(p * vec2(20., 2.0)) + .029 * knot.x * burl;
	float bands = wood_noise(vec2(warped * 103., p.y * 3.5));
	float pores = wood_noise(vec2(warped * 289., p.y * 17.));
	float wear = wood_noise(p * vec2(12., 5.));
	float grain = .90 + .16 * bands - .23 * streak(pores, .70, .92);
	grain -= .24 * burl + .16 * burl * sin(r * 87. + warped * 20.);
	grain -= .14 * streak(wood_noise(vec2(warped * 58., p.y * 1.6)), .75, .90);
	grain += .14 * wear;

	// Testas concéntricas descentradas; pequeñas fendas radiales en los extremos.
	vec2 cut = UV + vec2(.028, -.014);
	float rings = length(cut * vec2(1., 1.27)) * 460. + 1.4 * wood_noise(cut * 44.);
	float arc = atan(cut.x, cut.y);
	float crack = streak(wood_noise(vec2(arc * 9., UV2.y)), .75, .91);
	float end_grain = .93 + .13 * sin(rings) * (1. - smoothstep(.9, 4.7, fwidth(rings)));
	end_grain -= crack * .23 * smoothstep(.015, .08, length(cut));
	float patina = mix(grain, end_grain, UV2.x);
	vec3 wood = mix(COLOR.rgb, vec3(dot(COLOR.rgb, vec3(.299, .587, .114))), wear * .34);
	vec3 aged = wood * patina;
	ALBEDO = OUTPUT_IS_SRGB ? aged : mix(aged / 12.92, pow((aged + .055) / 1.055, vec3(2.4)), step(vec3(.04045), aged));
	ROUGHNESS = mix(.98, .83, wear);
	SPECULAR = .22;
	WX_COVER(.55, .8)
}
