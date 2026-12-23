// Nubes con volumen del clima (valley_weather.gd) sobre el cielo del valle. Se recorre una capa curva con pasos,
// densidad de un ruido 3D que se repite, luz del sol atenuada dentro de la nube y ambiente por altura.
uniform sampler3D wx_noise : filter_linear_mipmap, repeat_enable;
uniform float wx_cover = 0.;    // 0 despejado .. 1 cubierto
uniform float wx_dark = 0.;     // 0 nube blanca .. 1 nubarrón de tormenta
uniform float wx_dust = 0.;     // tormenta de arena
uniform float wx_haze = 0.;     // cuánto tapa la bruma el horizonte
uniform vec3 wx_haze_col = vec3(.5);
uniform vec3 wx_sun_col = vec3(1., .95, .85); // luz que llega a las nubes
uniform vec3 wx_amb_col = vec3(.45, .55, .7);
uniform vec2 wx_drift = vec2(0.);
uniform float wx_flash = 0.;
uniform vec3 wx_flash_dir = vec3(0., .3, 1.);
uniform float wx_bow = 0.;
uniform float wx_aurora = 0.;
uniform float wx_clock = 0.;

const float WX_R = 900000.;

float wx_fbm3(vec3 p) { return textureLod(wx_noise, p, 0.).r; }

float wx_dens(vec3 p, float h, bool fine) {
	vec3 q = p + vec3(wx_drift.x, 0., wx_drift.y);
	float big = wx_fbm3(vec3(q.xz / 15000., .13).xzy);
	float mid = wx_fbm3(q / vec3(5200., 4200., 5200.) + .37);
	float n = big * .48 + mid * .52;
	float th = mix(.70, .27, wx_cover);
	float b = clamp((n - th) / .13, 0., 1.);
	b *= smoothstep(0., .10, h) * smoothstep(1., mix(.45, .75, wx_dark), h);
	if (b <= 0.) return 0.;
	if (fine) {
		float d = wx_fbm3(q / 1350. + .71) * .65 + wx_fbm3(q / 470. + .19) * .35;
		b = clamp(b - (1. - d) * 1.05 * (1. - b * .7), 0., 1.);
	}
	return b;
}
float wx_shell(float dy, float h) { return -WX_R * dy + sqrt(WX_R * WX_R * dy * dy + 2. * WX_R * h + h * h); }
float wx_hg(float c, float g) { float g2 = g * g; return (1. - g2) / pow(1. + g2 - 2. * g * c, 1.5) * .0796; }

vec4 wx_clouds(vec3 d, vec3 ld, bool cube, vec2 px) {
	if (d.y < .004) return vec4(0.);
	float y0 = mix(1500., 850., wx_dark), y1 = y0 + mix(1300., 2300., wx_dark);
	float t0 = wx_shell(d.y, y0), t1 = min(wx_shell(d.y, y1), t0 + 14000.);
	int n = cube ? 8 : 26;
	float dt = (t1 - t0) / float(n);
	float jit = cube ? .5 : fract(52.9829189 * fract(dot(px, vec2(.06711056, .00583715))) + fract(wx_clock * 7.3));
	float c = dot(d, ld);
	float ph = wx_hg(c, .72) * .55 + wx_hg(c, .15) * .9 + .045;
	float T = 1.;
	vec3 L = vec3(0.);
	float far = 0., wsum = 0.;
	float fl = wx_flash * exp(-pow(max(0., 1. - dot(normalize(vec3(d.x, .25, d.z)), normalize(vec3(wx_flash_dir.x, .25, wx_flash_dir.z)))), 1.) * 9.);
	for (int i = 0; i < n; i++) {
		float t = t0 + dt * (float(i) + jit);
		vec3 p = d * t;
		float h = clamp((p.y + t * t / (2. * WX_R) - y0) / (y1 - y0), 0., 1.);
		float s = wx_dens(p, h, !cube);
		if (s <= .003) continue;
		float k = s * mix(.0042, .0060, wx_dark);
		float od = 0.; // cuánta nube hay hacia el sol
		vec3 lp = p;
		float ls = 90.;
		int ln = cube ? 2 : 4;
		for (int j = 0; j < ln; j++) {
			lp += ld * ls;
			float lh = h + (lp.y - p.y) / (y1 - y0);
			if (lh > 1.) break;
			od += wx_dens(lp, clamp(lh, 0., 1.), false) * ls * mix(.0042, .0075, wx_dark);
			ls *= 1.9;
		}
		float beer = exp(-od) + .28 * exp(-od * .28) + .10 * exp(-od * .09); // el resto rebota dentro de la nube
		float powder = 1. - .55 * exp(-s * 5.);
		vec3 lit = wx_sun_col * beer * ph * powder * 3.1;
		// panza de la nube: bultos y claros, que es lo que se ve bajo un techo cerrado
		vec3 uq = p + vec3(wx_drift.x, 0., wx_drift.y);
		float und = wx_fbm3(vec3(uq.x / 5200., uq.z / 3900., .3)) * .55 + wx_fbm3(vec3(uq.x / 1700., uq.z / 1500., .7)) * .30 + wx_fbm3(vec3(uq.x / 560., uq.z / 520., .1)) * .15;
		und = mix(1., .22 + 1.45 * smoothstep(.36, .66, und), smoothstep(.45, .85, wx_cover) * (1. - h * .6));
		lit += wx_amb_col * mix(mix(.62, .34, wx_dark), 1.05, pow(h, .8)) * und;
		lit += vec3(.62, .74, 1.) * fl * (.25 + 1.2 * s) * 1.1;
		float a = 1. - exp(-k * dt);
		L += lit * a * T;
		far += t * a * T; wsum += a * T;
		T *= 1. - a;
		if (T < .015) break;
	}
	float dist = wsum > 0. ? far / wsum : t0;
	float air = 1. - exp(-dist / 26000.);
	L = mix(L, wx_haze_col * (1. - T), clamp(air, 0., 1.)); // las nubes lejanas se pierden en el aire
	return vec4(L, 1. - T);
}

vec3 wx_sky(vec3 col, vec3 d, vec3 ld, bool cube, vec2 px) {
	if (wx_aurora > .01 && d.y > .03) {
		// cortinas: la misma línea ondulada vista a varias alturas, así salen los rayos en vertical
		int an = cube ? 6 : 22;
		vec3 au = vec3(0.);
		for (int i = 0; i < an; i++) {
			float f = (float(i) + .5) / float(an);
			vec2 q = d.xz / (d.y + .12) * (1. + f * .55);
			float w = wx_fbm3(vec3(q.x * .055 + wx_clock * .0012, q.y * .042, wx_clock * .0016));
			float w2 = wx_fbm3(vec3(q.y * .031 + .4, q.x * .047, wx_clock * .0013 + .5));
			float b = exp(-pow((w - .50) * 46., 2.)) + .6 * exp(-pow((w2 - .53) * 40., 2.));
			float ray = wx_fbm3(vec3(q.x * .62 + wx_clock * .006, q.y * .62, .3 + wx_clock * .004));
			vec3 ac = mix(vec3(.10, .85, .38), vec3(.42, .14, .62), smoothstep(.30, .95, f));
			au += ac * b * (.12 + 14. * pow(ray, 4.)) * smoothstep(0., .08, f) * exp(-f * 2.3);
		}
		col += au / float(an) * wx_aurora * smoothstep(.04, .28, d.y) * .85;
	}
	if (wx_cover > .02) {
		vec4 c = wx_clouds(d, ld, cube, px);
		// bajo un techo cerrado lo de detrás también es nube: así no asoma el azul entre los pasos
		float solid = smoothstep(.62, .92, wx_cover);
		vec3 deck = wx_amb_col * mix(.60, .24, wx_dark) + wx_sun_col * mix(.05, .015, wx_dark);
		col = mix(col, deck, solid * smoothstep(-.02, .10, d.y));
		col = col * (1. - c.a) + c.rgb;
	}
	if (wx_bow > .01 && d.y > -.02) { // arcoíris: 42° alrededor del punto opuesto al sol, y el segundo a 51°
		float an = degrees(acos(clamp(dot(d, -normalize(vec3(ld.x, max(ld.y, .05), ld.z))), -1., 1.)));
		float x = (an - 40.4) / 2.1;
		vec3 bow = clamp(vec3(1.5 - abs(x - .85) * 3., 1.4 - abs(x - .5) * 3.4, 1.4 - abs(x - .15) * 3.4), 0., 1.);
		float x2 = (53.2 - an) / 3.;
		bow += .28 * clamp(vec3(1.5 - abs(x2 - .85) * 3., 1.4 - abs(x2 - .5) * 3.4, 1.4 - abs(x2 - .15) * 3.4), 0., 1.);
		col += bow * wx_bow * .16 * smoothstep(-.02, .06, d.y);
		col *= 1. + wx_bow * .10 * smoothstep(40.6, 38., an);
	}
	col += vec3(.55, .66, 1.) * wx_flash * .03;
	// bruma del horizonte: del mismo color que la niebla del suelo, para que el valle se funda con el cielo
	float hz = wx_haze * exp(-max(d.y, 0.) * mix(9., .55, wx_haze * wx_haze));
	col = mix(col, wx_haze_col, clamp(hz, 0., 1.));
	if (wx_dust > .01) {
		float pl = wx_fbm3(vec3(d.x * .9 + wx_clock * .012, d.y * 1.6, d.z * .9)) - .5;
		col = mix(col, wx_haze_col * (1. + pl * .5 + max(d.y, 0.) * .35), clamp(wx_dust * 1.05, 0., 1.));
	}
	return col;
}
