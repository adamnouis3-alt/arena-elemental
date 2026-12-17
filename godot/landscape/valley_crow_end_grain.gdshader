shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * .1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float wood_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(vec2(0.), vec2(1.), fract(p));
	return mix(mix(hash21(cell), hash21(cell + vec2(1., 0.)), f.x),
		mix(hash21(cell + vec2(0., 1.)), hash21(cell + 1.), f.x), f.y);
}

void fragment() {
	// Anillos de bajo contraste, interrumpidos por la pátina del corte.
	vec2 p = UV + vec2(.028, -.014);
	float weather = wood_noise(p * 16.) * .75 + wood_noise(p * 58.) * .25;
	float radius = length(p * vec2(1., 1.22));
	float phase = radius * 342. + 2.6 * wood_noise(p * 23.);
	float rings = sin(phase) * (1. - smoothstep(.55, 2.9, fwidth(phase)));
	float fissure = smoothstep(.80, .97, wood_noise(normalize(p + vec2(.00001, 0.)) * 11.));
	fissure *= smoothstep(.055, .21, radius);
	float tone = .88 + .17 * weather + .055 * rings - .13 * fissure;
	vec3 aged = COLOR.rgb * tone;
	ALBEDO = OUTPUT_IS_SRGB ? aged : mix(aged / 12.92, pow((aged + .055) / 1.055, vec3(2.4)), step(vec3(.04045), aged));
	ROUGHNESS = mix(.94, .99, weather);
	SPECULAR = .13;
}
