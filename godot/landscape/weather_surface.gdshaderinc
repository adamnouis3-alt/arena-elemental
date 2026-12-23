// Clima realista sobre cualquier superficie del valle: mojado, charcos con ondas de lluvia, nieve que cuaja
// donde da el cielo, hielo en ríos y lagos y vaivén de los árboles. Los valores son globales (project.godot
// [shader_globals]) y los pone landscape/valley_weather.gd una vez por fotograma.
global uniform float wx_wet;   // 0 seco .. 1 empapado
global uniform float wx_snow;  // 0 .. 1 nieve cuajada
global uniform float wx_ice;   // 0 .. 1 hielo en el agua
global uniform float wx_rain;  // 0 .. 1 lo que llueve ahora (ondas)
global uniform float wx_time;  // reloj propio (s)
global uniform vec4 wx_wind;   // xy dirección, z fuerza 0..1 (hasta 3,2 con «viento fuerte»: valley_weather.gd BLOW), w fase acumulada

float wx_h(vec2 p) { vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float wx_n(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3. - 2. * f);
	return mix(mix(wx_h(i), wx_h(i + vec2(1., 0.)), f.x), mix(wx_h(i + vec2(0., 1.)), wx_h(i + 1.), f.x), f.y);
}
float wx_f(vec2 p) { return wx_n(p) * .55 + wx_n(p * 2.3 + 7.1) * .29 + wx_n(p * 5.1 + 3.7) * .16; }

// Pendiente de los anillos que deja cada gota: una gota por celda, que cambia de sitio en cada ciclo.
vec2 wx_ring_layer(vec2 p, float t) {
	vec2 c = floor(p), f = fract(p) - .5;
	float r = wx_h(c + 11.3);
	float ph = t + r;
	float n = floor(ph); ph -= n;
	vec2 o = (vec2(wx_h(c + n * 1.7), wx_h(c + n * 2.9 + 5.)) - .5) * .5;
	vec2 d = f - o;
	float l = length(d);
	float w = l - ph * .30;
	return d / max(l, .02) * sin(w * 62.) * exp(-w * w * 420.) * (1. - ph) * (1. - ph) * step(wx_h(c + n * 3.3 + 9.), wx_rain * 1.1);
}
vec2 wx_rings(vec2 p, float dist) {
	if (wx_rain < .02 || dist > 34.) return vec2(0.);
	float k = 1. - smoothstep(16., 34., dist);
	return (wx_ring_layer(p * 2.1, wx_time * 1.35) + wx_ring_layer(p * 3.3 + 4.7, wx_time * 1.7) + wx_ring_layer(p * 4.7 + 1.9, wx_time * 2.1)) * k;
}
// Cuánta nieve hay aquí: primero en lo llano y a manchas, al final también en las laderas.
float wx_snow_at(vec3 at, float up) {
	if (wx_snow < .01) return 0.;
	float need = .10 + .50 * wx_f(at.xz * .55 + at.y * .3) + 1.15 * (1. - smoothstep(.12, .82, up));
	return smoothstep(need - .16, need + .16, wx_snow * 1.3);
}
// Bordes de celdas (grietas del hielo).
float wx_crack(vec2 p) {
	vec2 c = floor(p), f = fract(p);
	float a = 9., b = 9.;
	for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
		vec2 g = vec2(float(i), float(j));
		vec2 o = vec2(wx_h(c + g), wx_h(c + g + 17.7));
		float d = length(g + o - f);
		if (d < a) { b = a; a = d; } else if (d < b) b = d;
	}
	return b - a;
}
// Balanceo del árbol entero: h = altura sobre la raíz. Devuelve el desplazamiento en el mundo.
vec3 wx_sway(vec3 root, float h) {
	float hh = clamp(h, 0., 14.);
	float s = wx_wind.z * wx_wind.z;
	float ph = wx_wind.w + dot(root.xz, vec2(.071, .053));
	float g = .55 + .45 * sin(ph * .7) + .30 * sin(ph * 1.9 + 1.3);
	float a = hh * hh / (1. + hh * .12) * .0026 * s;
	return vec3(wx_wind.x, 0., wx_wind.y) * a * g + vec3(-wx_wind.y, 0., wx_wind.x) * a * .28 * sin(ph * 2.3);
}

// Al final de fragment(): moja y nieva un material opaco (piedra, corteza, madera, hojas).
#define WX_COVER(porous, snow_k) { \
	if (wx_wet > .01 || wx_snow > .01) { \
		vec3 wx_p = (INV_VIEW_MATRIX * vec4(VERTEX, 1.)).xyz; \
		float wx_u = (INV_VIEW_MATRIX * vec4(NORMAL, 0.)).y; \
		float wx_w = wx_wet * smoothstep(-.6, .5, wx_u); \
		ALBEDO *= mix(1., porous, wx_w); \
		ROUGHNESS = mix(ROUGHNESS, ROUGHNESS * .46, wx_w); \
		SPECULAR = mix(SPECULAR, max(SPECULAR, .5), wx_w); \
		float wx_s = wx_snow_at(wx_p, wx_u) * (snow_k); \
		ALBEDO = mix(ALBEDO, vec3(.68, .725, .78), wx_s); \
		ROUGHNESS = mix(ROUGHNESS, .82, wx_s); \
		SPECULAR = mix(SPECULAR, .35, wx_s); \
	} \
}

// Lo mismo para copas y matas: la nieve cuaja en las hojas aunque la tarjeta esté de canto.
#define WX_LEAF(porous, snow_k) { \
	if (wx_wet > .01 || wx_snow > .01) { \
		vec3 wx_p = (INV_VIEW_MATRIX * vec4(VERTEX, 1.)).xyz; \
		float wx_u = (INV_VIEW_MATRIX * vec4(NORMAL, 0.)).y; \
		ALBEDO *= mix(1., porous, wx_wet); \
		ROUGHNESS = mix(ROUGHNESS, ROUGHNESS * .5, wx_wet); \
		float wx_s = smoothstep(.0, .5, wx_snow * 1.15 - .62 * wx_n(wx_p.xz * 1.9 + wx_p.y * 1.3) - .22 * (1. - abs(wx_u))) * (snow_k); \
		ALBEDO = mix(ALBEDO, vec3(.66, .70, .75), wx_s); \
		ROUGHNESS = mix(ROUGHNESS, .85, wx_s); \
	} \
}

// Al final de fragment() de las láminas de agua: el hielo crece desde las orillas y la nieve lo tapa.
#define WX_ICE(wpos, wdepth) { \
	if (wx_ice > .01) { \
		vec2 ip = (wpos).xz; \
		float ig = wx_f(ip * .22); \
		float im = smoothstep(-.10, .12, wx_ice * 1.35 - .22 * ig - .30 * smoothstep(.1, 2.6, wdepth) - .5 * (1. - smoothstep(0., .3, wx_ice))); \
		if (im > .002) { \
			float idist = length(CAMERA_POSITION_WORLD - (wpos)); \
			float inear = 1. - smoothstep(20., 70., idist); \
			vec2 iw = ip + (vec2(wx_n(ip * 1.3), wx_n(ip * 1.3 + 31.)) - .5) * .55; \
			float ic = (1. - smoothstep(.0, .035, wx_crack(iw * .33))) * inear; \
			float ic2 = (1. - smoothstep(.0, .05, wx_crack(iw * 1.15 + 5.))) * inear * smoothstep(.45, .65, wx_n(ip * .31 + 9.)); \
			float ifr = smoothstep(.36, .72, wx_f(ip * .9 + 2.)); \
			float isn = smoothstep(.0, .35, wx_snow * 1.25 - wx_f(ip * vec2(.21, .38)) * .85); \
			float ibub = smoothstep(.80, .92, wx_n(ip * 9.)) * inear * .35; \
			vec3 icol = mix(vec3(.055, .125, .155), vec3(.42, .55, .62), ifr * .62); \
			icol = mix(icol, vec3(.70, .80, .86), clamp(ic * .75 + ic2 * .5 + ibub, 0., 1.)); \
			icol = mix(icol, vec3(.64, .69, .75) * (.86 + .2 * ig), isn); \
			ALBEDO = mix(ALBEDO, icol, im); \
			EMISSION *= 1. - im * mix(.86, 1., max(isn, ifr)); \
			vec2 ib = (vec2(wx_n(ip * 2.1), wx_n(ip * 2.1 + 13.)) - .5) * (.05 + .10 * isn) + vec2(ic + ic2) * .05; \
			NORMAL = normalize(mix(NORMAL, normalize((VIEW_MATRIX * vec4(normalize(vec3(ib.x, 1., ib.y)), 0.)).xyz), im)); \
			ROUGHNESS = mix(ROUGHNESS, mix(.11 + .34 * ifr, .84, isn), im); \
			SPECULAR = mix(SPECULAR, mix(.55, .3, isn), im); \
		} \
	} \
}
