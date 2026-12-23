// Cielo de noche del valle (valley_night.gd): el mismo panorama del cielo del día, apagado y azulado, más un
// degradado nocturno, estrellas que titilan, una Vía Láctea tenue y la luna donde estaba la luz del preset.
shader_type sky;
uniform sampler2D hdr : source_color, filter_linear_mipmap, repeat_enable;
uniform float rotation_u = .38923069;
uniform float hdr_k = .1; // cuánto queda del cielo de día
uniform float night = 1.; // 0 día … 1 noche cerrada
uniform vec3 moon_dir = vec3(0., .6, .8);
uniform bool gold = true; // preset dorado (golden_sky.gdshader) o de día (PanoramaSkyMaterial, energía .72)
uniform float dusk = 0.; // ocaso: banda cálida en el horizonte del lado de la luz

float h31(vec3 p){
	p = fract(p * vec3(.1031, .1030, .0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}
float n3(vec3 p){
	vec3 i = floor(p), f = fract(p); f = f * f * (3. - 2. * f);
	return mix(mix(mix(h31(i), h31(i + vec3(1,0,0)), f.x), mix(h31(i + vec3(0,1,0)), h31(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(h31(i + vec3(0,0,1)), h31(i + vec3(1,0,1)), f.x), mix(h31(i + vec3(0,1,1)), h31(i + vec3(1,1,1)), f.x), f.y), f.z);
}


#include "res://landscape/weather_clouds.gdshaderinc"

void sky() {
	vec3 d = normalize(EYEDIR);
	vec3 base;
	if (gold) { // igual que golden_sky.gdshader
		vec2 uv = vec2(fract(.5 + atan(d.x, d.z) * .159154943 + rotation_u), acos(clamp(d.y, -1., 1.)) * .318309886);
		base = texture(hdr, uv).rgb * .77;
		float peak = max(base.r, max(base.g, base.b));
		base /= 1. + max(0., peak - 1.10) * .36;
		base = AT_CUBEMAP_PASS ? min(base, vec3(3.5)) : min(base, vec3(18.));
	} else { // igual que PanoramaSkyMaterial
		base = texture(hdr, SKY_COORDS).rgb * .72;
	}
	base *= hdr_k;
	base = mix(base, vec3(dot(base, vec3(.3, .59, .11))) * vec3(.55, .7, 1.1), night); // de noche el color se va al azul
	float up = clamp(d.y, 0., 1.);
	vec3 grad = mix(vec3(.030, .045, .085), vec3(.006, .010, .026), pow(up, .45)); // horizonte algo más claro
	vec3 col = base + grad * night;
	// ocaso: naranja y rosa pegados al horizonte, más fuertes hacia donde se fue la luz
	vec3 sh = normalize(vec3(moon_dir.x, 0., moon_dir.z) + 1e-4);
	float side = pow(max(dot(normalize(vec3(d.x, 0., d.z) + 1e-4), sh), 0.), 2.);
	float hor = exp(-max(d.y, 0.) * 7.) * smoothstep(-.08, .02, d.y);
	col += mix(vec3(.55, .22, .30), vec3(1.25, .55, .22), side) * hor * (.25 + .75 * side) * dusk;
	col += vec3(.18, .10, .22) * exp(-max(d.y, 0.) * 2.2) * dusk * .5; // malva alto
	float sk = smoothstep(.35, .9, night) * smoothstep(-.02, .12, d.y); // las estrellas no bajan del horizonte
	if (!AT_CUBEMAP_PASS && sk > 0.) {
		// Vía Láctea: una banda inclinada de polvo luminoso
		vec3 axis = normalize(vec3(.35, .25, -.9));
		float band = 1. - smoothstep(0., .32, abs(dot(d, axis)));
		float dust = n3(d * 9.) * .6 + n3(d * 23.) * .4;
		col += vec3(.05, .055, .075) * band * smoothstep(.35, .85, dust) * sk;
		// estrellas: una por celda como mucho, con titileo
		vec3 p = d * 140.;
		vec3 c = floor(p);
		float r = h31(c);
		float dens = mix(.035, .09, band);
		if (r < dens) {
			vec3 o = vec3(h31(c + 7.1), h31(c + 3.7), h31(c + 9.3)) * .6 + .2;
			float dist = length(fract(p) - o);
			float mag = pow(h31(c + 1.3), 3.);
			float tw = .75 + .25 * sin(TIME * (1.5 + 3. * h31(c + 5.5)) + r * 60.);
			vec3 tint = mix(vec3(.75, .85, 1.), vec3(1., .88, .72), h31(c + 2.2));
			col += tint * smoothstep(.16 + .14 * mag, 0., dist) * (.35 + 2.6 * mag) * tw * sk;
		}
	}
	// luna con halo
	vec3 m = normalize(moon_dir);
	float cm = dot(d, m);
	float mk = smoothstep(.2, .7, night);
	if (!AT_CUBEMAP_PASS) {
		float disc = smoothstep(.99975, .99982, cm);
		vec3 lat = d - m * cm;
		float spots = n3(lat * 1400.) * .6 + n3(lat * 3100.) * .4;
		col += vec3(.95, .96, 1.) * disc * (2.2 - spots * .9) * mk;
	}
	col += vec3(.35, .42, .6) * (pow(max(cm, 0.), 900.) * .5 + pow(max(cm, 0.), 40.) * .06) * mk;
	col = wx_sky(col, d, normalize(moon_dir), AT_CUBEMAP_PASS, FRAGCOORD.xy); // clima: nubes, bruma, polvo, relámpagos, arcoíris y aurora
	COLOR = col;
}
