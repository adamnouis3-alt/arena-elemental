// Piedra de La Puerta (valley_portal.gd): roca triplanar con su mapa de normales, caliza gris como la de los
// senderos, musgo en las caras altas y en el pie, tierra en el arranque y runas talladas que brillan en la cara
// interior de los pilares (solo si rune_side != 0).
shader_type spatial;
#include "res://landscape/weather_surface.gdshaderinc"
uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;   // cliff.jpg (se repite)
uniform sampler2D hgt_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable; // rock-micro-height.jpg
uniform float tex_scale = 0.42;
uniform float bump = 0.0; // el bump por derivadas sale en bloques de 2×2 píxeles en Compatibility: apagado
uniform float base_y = 0.0;      // suelo bajo la piedra (mundo)
uniform vec3 origin = vec3(0.);  // centro de La Puerta: el ruido se calcula cerca de 0 (precisión)
uniform float moss = 0.55;       // cuánto musgo
uniform float worn = 0.0;        // 1 = losa pisada (lisa y más clara)
uniform float rune_side = 0.0;   // +1/-1: cara local ±X con runas; 0 = sin runas
uniform float rune_h0 = 0.9;     // franja de runas (altura local)
uniform float rune_h1 = 3.2;
uniform vec3 rune_col : source_color = vec3(0.45, 0.85, 1.0);
uniform float rune_k = 1.0;      // brillo (pulso, noche)
varying vec3 wp;
varying vec3 wn;
varying vec3 lp;
varying vec3 ln;

float h21(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p){
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p){ return vn(p) * .5 + vn(p * 2.03 + 7.1) * .3 + vn(p * 4.1 + 3.3) * .2; }
float seg(vec2 p, vec2 a, vec2 b){ vec2 pa = p - a, ba = b - a; return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0., 1.)); }

// Una runa: 3 trazos entre puntos de una retícula de 3×3, elegidos por la celda.
float rune(vec2 uv, vec2 cell){
	float d = 9.;
	for (int k = 0; k < 3; k++){
		float r1 = h21(cell + float(k) * 3.7), r2 = h21(cell + float(k) * 9.1 + 1.3);
		vec2 a = vec2(floor(r1 * 3.), floor(fract(r1 * 7.) * 3.)) * .5;
		vec2 b = vec2(floor(r2 * 3.), floor(fract(r2 * 7.) * 3.)) * .5;
		if (distance(a, b) < .1) b = vec2(1.) - a;
		d = min(d, seg(uv, a, b));
	}
	return d;
}

void vertex(){
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	lp = VERTEX;
	ln = NORMAL;
}

void fragment(){
	vec3 n = normalize(wn);
	vec3 q = wp - origin;
	vec3 bw = pow(abs(n), vec3(4.)); bw /= bw.x + bw.y + bw.z + 1e-4;
	vec2 ux = wp.zy * tex_scale, uy = wp.xz * tex_scale, uz = wp.xy * tex_scale;
	vec3 c = texture(alb, ux).rgb * bw.x + texture(alb, uy).rgb * bw.y + texture(alb, uz).rgb * bw.z;
	float hh = texture(hgt_tex, ux * .6).r * bw.x + texture(hgt_tex, uy * .6).r * bw.y + texture(hgt_tex, uz * .6).r * bw.z;
	float r = mix(.97, .72, hh);
	// relieve con la altura (bump por derivadas de pantalla: no hace falta tangente con el triplanar)
	vec3 dpx = dFdx(wp), dpy = dFdy(wp);
	float dhx = dFdx(hh), dhy = dFdy(hh);
	vec3 r1 = cross(dpy, n), r2 = cross(n, dpx);
	float det = dot(dpx, r1);
	vec3 grad = sign(det) * (dhx * r1 + dhy * r2);
	vec3 nw = normalize(abs(det) * n - grad * bump * (1. - worn * .5) * 8.);
	c *= mix(.78, 1.08, hh);
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.)).xyz);
	// caliza gris templada, como las losas de los senderos
	float mineral = dot(c, vec3(.2126, .7152, .0722));
	// como trail_stone.gdshader: caliza (gris templado) con algo del color de la roca
	// (cliff.jpg es oscura: se toma solo su contraste y se lleva al tono de la piedra del valle)
	float m01 = clamp(mineral * 2.6, 0., 1.5);
	vec3 stone = mix(vec3(.60, .58, .53), c / max(mineral, .05) * .55, .18) * mix(.55, 1.12, m01);
	float strata = fbm(vec2(q.y * 3.1 + q.x * .4, q.z * .7));
	stone *= mix(vec3(.82, .79, .72), vec3(1.04, 1.03, .98), strata);
	stone = mix(stone, stone * 1.12 + .03, worn);
	// musgo: caras altas, grietas y el pie de la piedra
	float hgt = wp.y - base_y;
	float up = smoothstep(.25, .85, n.y);
	float patch = fbm(q.xz * 1.6 + q.y * .8);
	float crev = clamp((.42 - mineral) * 2.2, 0., 1.);
	float foot = 1. - smoothstep(0., .55 + patch * .5, hgt);
	float m = clamp((up * smoothstep(.45, .7, patch) * (1. - worn * .6) + foot * .7 + crev * .35 * patch) * moss, 0., 1.);
	vec3 moss_c = mix(vec3(.16, .21, .08), vec3(.30, .34, .13), fbm(q.xz * 5.3));
	vec3 col = mix(stone, moss_c, m);
	// tierra y sombra en el arranque
	col *= mix(.62, 1., smoothstep(-.05, .35, hgt));
	// líquenes claros sueltos
	float lich = smoothstep(.78, .83, fbm(q.xy * 3.7 + q.zx * 2.1)) * (1. - m);
	col = mix(col, vec3(.74, .72, .58), lich * .5);
	float rr = mix(clamp(r * 1.05, .55, 1.), .98, m);
	// runas en la cara interior del pilar
	vec3 em = vec3(0.);
	if (rune_side != 0. && ln.x * rune_side > .55 && lp.y > rune_h0 && lp.y < rune_h1 && abs(lp.z) < .17){
		float cs = .26;
		vec2 q = vec2(lp.z / cs + .5, (lp.y - rune_h0) / cs);
		vec2 cell = floor(q);
		vec2 f = fract(q);
		float d = rune((f - .18) / .64, cell + rune_side * 13.);
		float cut = 1. - smoothstep(.06, .11, d);
		float hot = 1. - smoothstep(.0, .07, d);
		col *= mix(1., .45, cut);
		float flick = .75 + .25 * sin(TIME * 1.3 + cell.y * 1.7);
		em = rune_col * hot * rune_k * flick * 2.4;
		rr = mix(rr, .6, cut);
	}
	ALBEDO = col;
	ROUGHNESS = rr;
	SPECULAR = .35;
	EMISSION = em;
	WX_COVER(.62, 1.)
}
