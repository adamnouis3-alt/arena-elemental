// Embudo del tornado con volumen: se recorre por dentro una caja y la densidad es ruido 3D enrollado al eje.
// La pared de polvo de la base y la cuna de la nube de arriba van en la misma función.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled;
uniform sampler3D noise3 : filter_linear, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 dims = vec3(110., 180., 110.);
uniform float clock = 0.;
uniform float tall = 1.; // estirado en vertical
uniform float strength = 1.;
uniform vec3 lit = vec3(.35);
uniform vec3 dark = vec3(.06);
uniform vec3 dirt = vec3(.16, .12, .08);
uniform vec3 sun_dir = vec3(0., 1., 0.);
varying vec3 lp;
void vertex() { lp = VERTEX; }

vec2 dens(vec3 p) { // x densidad, y cuánta tierra lleva
	float h = clamp((p.y + 70.) / 150., 0., 1.); // 0 suelo .. 1 nube
	vec2 bend = vec2(sin(h * 3.1 + clock * .33), cos(h * 2.6 + clock * .27)) * (6. * h * (1.3 - h)) ;
	vec2 c = p.xz - bend;
	float r = length(c), a = atan(c.y, c.x);
	float R = mix(4.2, 12., h) + 30. * pow(h, 5.);       // radio del embudo
	float spin = clock * (5.5 / (1. + r * .09)) ;
	vec3 q = vec3((a + spin) / 6.2832 * 2., h * 2.6 - clock * .10 + a * .16, r * .035);
	float n = texture(noise3, vec3(cos(a + spin) * .22 * (1. + r * .03), h * 1.5 - clock * .11, sin(a + spin) * .22 * (1. + r * .03))).r * .6 + texture(noise3, q * vec3(1., 1.7, 2.)).r * .4;
	float wall = smoothstep(R + 2.6, R - 1., r + (n - .5) * R * 1.15);
	float d = wall * (.55 + .9 * n);
	// falda de polvo y escombros
	float hm = max(p.y + 70., 0.) * tall; // metros sobre el suelo
	float n2 = texture(noise3, vec3(p.xz * .021 + vec2(cos(clock * .5), sin(clock * .5)) * .12, hm * .018 - clock * .10).xzy).r;
	float sr = 8. + 17. * exp(-hm * .07) + hm * .16; // ancha abajo, se cierra y vuelve a abrirse
	float sk = exp(-hm * .055) * smoothstep(sr, sr * .25, r + (n - .5) * 16. + (n2 - .5) * 46.) * smoothstep(.30, .62, n2 * .6 + n * .4);
	float cap = smoothstep(.86, 1., h) * smoothstep(54., 20., r + (n - .5) * 34.);
	float dn = max(max(d, sk * (.5 + n)), cap * n * 1.2);
	return vec2(dn, clamp(exp(-hm * .035) + sk, 0., 1.));
}
void fragment() {
	vec3 ro = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.)).xyz;
	vec3 rd = normalize(lp - ro);
	vec3 ib = 1. / rd, hb = dims * .5;
	vec3 ta = (-hb - ro) * ib, tb = (hb - ro) * ib;
	vec3 mn = min(ta, tb), mx = max(ta, tb);
	float t0 = max(max(max(mn.x, mn.y), mn.z), 0.), t1 = min(min(mx.x, mx.y), mx.z);
	float z = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2. - 1., z, 1.);
	t1 = min(t1, z > .000001 ? length(vp.xyz / vp.w) : 1e6);
	if (t1 <= t0) discard;
	const int N = 46;
	float dt = (t1 - t0) / float(N);
	float jit = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(.06711056, .00583715))) + fract(clock * 5.1));
	float T = 1.;
	vec3 L = vec3(0.);
	vec3 sd = normalize(sun_dir + vec3(0., .2, 0.));
	for (int i = 0; i < N; i++) {
		vec3 p = ro + rd * (t0 + dt * (float(i) + jit));
		vec2 s = dens(p);
		if (s.x < .01) continue;
		float shade = exp(-dens(p + sd * 5.).x * 1.7 - dens(p + sd * 12.).x * 1.1);
		vec3 c = mix(mix(dark, lit, shade), mix(dirt * .35, dirt * 1.35, shade), s.y * .8);
		float a = 1. - exp(-s.x * dt * .48 * strength);
		L += c * a * T; T *= 1. - a;
		if (T < .02) break;
	}
	float al = 1. - T;
	ALBEDO = al > .001 ? L / al : vec3(0.);
	ALPHA = al * smoothstep(0., .4, strength);
}
