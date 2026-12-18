// Velo de La Puerta (valley_portal.gd): el aire entre los pilares ondula y refracta lo de detrás, con un
// remolino lento, hilos de luz y un borde que se desvanece contra la piedra.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform vec3 col : source_color = vec3(0.45, 0.85, 1.0);
uniform float power = 1.0; // 0..1 (de día menos)

float h21(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p){
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p){ return vn(p) * .5 + vn(p * 2.03 + 7.1) * .3 + vn(p * 4.1 + 3.3) * .2; }

void fragment(){
	vec2 uv = UV;
	vec2 c = (uv - vec2(.5, .48)) * vec2(1., 1.35);
	float rad = length(c);
	float ang = atan(c.y, c.x);
	float t = TIME;
	// remolino: el ángulo gira más deprisa cerca del centro
	float sw = ang + t * .35 + 1.6 / (rad * 6. + 1.);
	float swirl = fbm(vec2(sw * 1.6, rad * 5. - t * .6));
	float threads = pow(fbm(vec2(sw * 4.0, rad * 14. - t * 1.1)), 3.) * 2.2;
	// borde: se apaga contra los pilares, el dintel y el suelo
	float e = min(min(uv.x, 1. - uv.x) * 1.6, min(uv.y, 1. - uv.y) * 1.2);
	float edge = smoothstep(0., .22, e);
	float rim = smoothstep(.0, .1, e) * (1. - smoothstep(.1, .28, e));
	vec2 off = vec2(cos(sw), sin(sw)) * (swirl - .5) * .028 * edge;
	vec3 behind = textureLod(screen, SCREEN_UV + off, 1.5).rgb;
	float core = 1. - smoothstep(.0, .55, rad);
	vec3 glow = col * (swirl * .55 + threads * .8 + core * .35);
	vec3 o = mix(behind, behind * mix(vec3(1.), col, .45) + glow * .55 * power, edge);
	o += col * rim * .35 * power;
	ALBEDO = o;
	ALPHA = edge * .96;
}
