## Fondo cinematográfico del menú principal (main_menu.gd): una sola pasada de shader a pantalla completa, sin texturas.
## De atrás adelante: cielo nocturno con estrellas, nebulosa violeta, el dragón escondido entre las nubes (solo se
## adivinan la cabeza oscura, las crestas y dos ojos violetas que laten y parpadean), cordillera lejana, castillo en
## el risco de la derecha con cascada, acantilados a los lados, cristales elementales, niebla en dos capas y motas
## mágicas. Encima, el suelo encantado en 3D (menu_stage.gd) con el altar y el círculo mágico bajo los botones.
## La «cámara» deriva despacio (paralaje por capa). La cinemática de Jugar (menu_cinematic.gd) mueve `zoom` hacia el
## círculo, sube `eye_k` (ojos), `energy` (rayos de energía alrededor de la cámara), `circle_k` (brillo del altar) y
## `dive` (la cámara 3D baja al círculo).
## Coste: ~14 octavas de ruido de valor por píxel; `scale` < 1 lo dibuja en un SubViewport más pequeño (calidad Baja).
extends Control

const MenuStage := preload("res://scripts/game/menu_stage.gd")

var mat: ShaderMaterial
var stage # menu_stage.gd: suelo encantado en 3D (altar, runas, menhires, cristales) encima del cielo
var rect: ColorRect
## Centro del círculo mágico en la pantalla (0..1); main_menu.gd lo pone bajo los botones.
var circle_at := Vector2(0.5, 0.88):
	set(v):
		circle_at = v
		if mat != null:
			mat.set_shader_parameter("circle_at", v)
		if stage != null:
			stage.target_y = v.y

const CODE := """
shader_type canvas_item;
uniform float zoom = 1.0;          // cinemática: acercamiento al círculo
uniform float eye_k = 1.0;         // intensidad de los ojos del dragón
uniform float energy = 0.0;        // rayos de energía alrededor de la cámara
uniform float circle_k = 1.0;      // brillo del círculo mágico
uniform vec2 circle_at = vec2(0.5, 0.88);
uniform float aspect = 1.7778;
uniform float t_off = 0.0;
uniform vec2 look = vec2(0.0);     // hacia dónde miran las pupilas (-1..1), sigue al ratón

const vec3 C_BG = vec3(0.035, 0.051, 0.110);   // #090D1C
const vec3 C_NIGHT = vec3(0.125, 0.176, 0.314); // #202D50
const vec3 C_VIO = vec3(0.475, 0.322, 0.800);   // #7952CC
const vec3 C_VIO_L = vec3(0.690, 0.518, 1.0);   // #B084FF
const vec3 C_GOLD = vec3(0.831, 0.718, 0.490);  // #D4B77D

float h21(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float h11(float x) { return fract(sin(x * 127.1) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), u.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p, int oct) {
	float s = 0.0, a = 0.5;
	for (int i = 0; i < oct; i++) { s += a * vnoise(p); p = p * 2.03 + vec2(17.1, 9.7); a *= 0.5; }
	return s;
}
float n1(float x) { float i = floor(x), f = fract(x); return mix(h11(i), h11(i + 1.0), f * f * (3.0 - 2.0 * f)); }
float ridge(float x, float s) { return n1(x * s) * 0.6 + n1(x * s * 2.3 + 7.0) * 0.28 + n1(x * s * 5.1 + 3.0) * 0.12; }
float peaks(float x) { float a = 1.0 - abs(n1(x) * 2.0 - 1.0); float b = 1.0 - abs(n1(x * 2.3 + 5.0) * 2.0 - 1.0); float c = 1.0 - abs(n1(x * 5.7 + 1.0) * 2.0 - 1.0); return a * 0.6 + b * 0.28 + c * 0.12; }
float box(vec2 p, vec2 b) { vec2 d = abs(p) - b; return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0); }
// almendra (vesica) de ancho w y alto h
float vesica(vec2 p, float w, float h) {
	p = abs(p);
	float r = (w * w + h * h) / (2.0 * h);
	float d = r - h;
	return (p.x * d > p.y * w) ? length(p - vec2(w, 0.0)) : length(p - vec2(0.0, -d)) - r;
}
mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(vec2(c, s), vec2(-s, c)); }

// punto de la escena a la profundidad d (0 = cielo, 1 = primer plano): deriva de cámara y acercamiento cinemático
vec2 cam(vec2 p, float d, vec2 f, float t) {
	vec2 drift = vec2(sin(t * 0.045) * 0.05, sin(t * 0.031) * 0.018) * d;
	float z = 1.0 + (zoom - 1.0) * (0.35 + 0.65 * d) + 0.012 * d * sin(t * 0.07);
	return f + (p - f) / z + drift;
}

float castle(vec2 p) {
	// risco con el castillo (a la derecha): torres con agujas
	float d = 1e3;
	d = min(d, box(p - vec2(0.0, 0.02), vec2(0.13, 0.05)));
	d = min(d, box(p - vec2(-0.06, 0.1), vec2(0.022, 0.1)));
	d = min(d, box(p - vec2(0.03, 0.13), vec2(0.026, 0.13)));
	d = min(d, box(p - vec2(0.1, 0.08), vec2(0.018, 0.08)));
	d = min(d, box(p - vec2(-0.12, 0.07), vec2(0.014, 0.06)));
	// agujas (triángulos)
	vec2 s[4] = vec2[](vec2(-0.06, 0.2), vec2(0.03, 0.26), vec2(0.1, 0.16), vec2(-0.12, 0.13));
	float sw[4] = float[](0.028, 0.032, 0.022, 0.018);
	float sh[4] = float[](0.09, 0.12, 0.07, 0.06);
	for (int i = 0; i < 4; i++) {
		vec2 q = p - s[i];
		float k = clamp(q.y / sh[i], 0.0, 1.0);
		float tri = max(abs(q.x) - sw[i] * (1.0 - k), max(-q.y, q.y - sh[i]));
		d = min(d, tri);
	}
	return d;
}

void fragment() {
	float t = TIME + t_off;
	vec2 uv = UV;
	vec2 p = (uv - 0.5) * vec2(aspect, 1.0);           // y hacia abajo
	vec2 f = (circle_at - 0.5) * vec2(aspect, 1.0);
	p.y = -p.y; f.y = -f.y;                             // y hacia arriba

	// ---- cielo y estrellas: resplandor violeta en el horizonte
	vec2 ps = cam(p, 0.0, f, t);
	float hz = clamp((ps.y + 0.05) * 1.6, 0.0, 1.0);
	vec3 col = mix(vec3(0.16, 0.12, 0.3), C_BG * 0.75, pow(hz, 0.7));
	vec2 sg = ps * 140.0;
	float sh = h21(floor(sg));
	float star = step(0.985, sh) * smoothstep(0.45, 0.0, length(fract(sg) - 0.5)) * (0.5 + 0.5 * sin(t * (1.0 + sh * 3.0) + sh * 40.0));
	col += vec3(0.8, 0.8, 1.0) * star * 0.6 * smoothstep(0.0, 0.3, ps.y);

	// ---- nubes de tormenta (el dragón está dentro): masas con el borde iluminado
	vec2 pn = cam(p, 0.12, f, t);
	vec2 wq = vec2(fbm(pn * 1.5 + vec2(t * 0.01, 0.0), 3), fbm(pn * 1.5 + vec2(5.2, -t * 0.008), 3));
	float neb = fbm(pn * 2.0 + wq * 1.8 + vec2(t * 0.012, 0.0), 4);
	float cl = smoothstep(0.38, 0.62, neb) * smoothstep(-0.2, 0.1, pn.y);
	vec3 cloud = mix(vec3(0.1, 0.085, 0.22), vec3(0.3, 0.22, 0.52), smoothstep(0.5, 0.75, neb));
	col = mix(col, cloud, cl * 0.8);
	float lit = smoothstep(0.58, 0.7, neb) - smoothstep(0.72, 0.85, neb);
	col += C_VIO_L * lit * 0.22 * smoothstep(-0.1, 0.3, pn.y);
	// banco de nubes oscuras sobre la cordillera
	float bank = fbm(vec2(pn.x * 2.5 + t * 0.015, pn.y * 5.0), 3);
	col = mix(col, vec3(0.06, 0.055, 0.14), smoothstep(0.45, 0.65, bank) * smoothstep(0.22, 0.05, pn.y) * smoothstep(-0.05, 0.05, pn.y) * 0.8);

	// ---- dragón: masa oscura de la cabeza, crestas y ojos
	vec2 pd = cam(p, 0.16, f, t);
	vec2 hc = pd - vec2(0.0, 0.41);
	// cabeza: cuña ancha entre los ojos que se estrecha hacia el hocico (detrás del logotipo)
	float wedge = abs(hc.x) - (0.5 + 0.35 * clamp(hc.y + 0.1, -0.3, 0.4));
	float head = max(length(hc * vec2(0.8, 1.6)) - 0.5, wedge);
	float dark = smoothstep(0.12, -0.12, head) * (0.6 + 0.4 * fbm(pd * 5.0 + vec2(0.0, t * 0.01), 3));
	col = mix(col, vec3(0.025, 0.02, 0.06), clamp(dark, 0.0, 0.8));
	col += C_VIO * 0.12 * smoothstep(0.03, 0.0, abs(head)) * smoothstep(-0.3, 0.2, hc.y);
	// ---- ojos del dragón (detalle alto): escamas alrededor iluminadas por el ojo, párpados con grosor, iris con
	// fibras y energía que fluye, pupila rasgada que sigue al ratón (look) con borde ardiente, brillos húmedos.
	float blink_c = fract(t / 9.3 + 0.37);                       // parpadeo cada ~9 s
	float open = smoothstep(0.0, 0.05, abs(blink_c - 0.5) * 2.0);   // 0 = cerrado (medio segundo)
	float pulse = 0.88 + 0.12 * sin(t * 0.9) + 0.05 * sin(t * 2.3 + 1.0);
	float k = eye_k * pulse;
	for (int s = -1; s <= 1; s += 2) {
		float sf = float(s);
		vec2 e = hc - vec2(sf * 0.36, 0.005);
		e = rot(sf * 0.26) * e;
		e.x *= sf;                                              // x > 0 hacia el rabillo exterior en los dos ojos
		const float W = 0.1;                                    // medio ancho
		const float H = 0.04;                                   // medio alto
		vec2 q = e / vec2(W, H);
		float px = fwidth(e.x) * 1.5 + 1e-5;
		if (length(q * vec2(1.0, 0.55)) > 3.0) { continue; } // lejos del ojo: nada que dibujar (ahorra el Voronoi)
		// párpados: el superior arqueado y más alto hacia fuera, el inferior más plano; lagrimal apuntado hacia abajo
		float xx = clamp(q.x, -1.0, 1.0);
		float top0 = H * pow(max(1.0 - xx * xx, 0.0), 0.75) * (1.0 + 0.22 * xx) - H * 0.18 * smoothstep(-0.55, -1.0, xx);
		float bot = -H * 0.8 * pow(max(1.0 - xx * xx, 0.0), 1.05) - H * 0.18 * smoothstep(-0.55, -1.0, xx);
		float top = mix(bot, top0, open);
		float inX = smoothstep(1.0, 0.985, abs(q.x));
		float dTop = top - e.y;
		float dBot = e.y - bot;
		float inside = clamp(min(dTop, dBot) / px, 0.0, 1.0) * inX;
		// ---- escamas alrededor (fuera del ojo): celdas de Voronoi alargadas que siguen el contorno
		vec2 sq = vec2(e.x * 0.85, e.y * 1.5) * 40.0;
		vec2 sc = floor(sq);
		vec2 sfr = fract(sq);
		float f1 = 8.0, f2 = 8.0;
		vec2 cid = vec2(0.0);
		for (int jy = -1; jy <= 1; jy++) for (int jx = -1; jx <= 1; jx++) {
			vec2 g = vec2(float(jx), float(jy));
			vec2 o = vec2(h21(sc + g), h21(sc + g + 19.1)) * 0.8 + 0.1;
			float d = length(g + o - sfr);
			if (d < f1) { f2 = f1; f1 = d; cid = sc + g; } else if (d < f2) { f2 = d; }
		}
		float edge = f2 - f1;                                    // 0 en la junta entre escamas
		float dome = smoothstep(0.0, 0.35, edge);
		float er = length(q * vec2(1.0, 0.55));
		float region = smoothstep(2.5, 1.15, er) * (1.0 - inside);
		float spill = exp(-max(er - 1.0, 0.0) * 1.3);            // luz del ojo sobre las escamas
		float cell_h = h21(cid);
		vec3 scale_col = vec3(0.03, 0.022, 0.06) * (0.6 + 0.8 * cell_h) * (0.4 + 0.6 * dome);
		// borde de cada escama iluminado por el ojo (canto superior hacia el ojo)
		float rim = smoothstep(0.25, 0.05, edge) * smoothstep(0.2, 0.8, dome + 0.3);
		scale_col += C_VIO * rim * spill * 0.16 * k;
		scale_col += C_VIO_L * pow(dome, 4.0) * spill * 0.09 * k * (0.5 + cell_h);
		col = mix(col, scale_col, region * 0.8);
		// cuenca: sombra que hunde el ojo y grosor de los párpados
		float lidT = smoothstep(px * 2.0, 0.0, abs(dTop - H * 0.09)) * smoothstep(-0.02, 0.0, dTop + 0.02);
		float socket = smoothstep(H * 1.9, 0.0, max(-dTop, -dBot)) * (1.0 - inside) * inX;
		col *= 1.0 - socket * 0.55;
		// ---- iris
		vec2 lk = clamp(look, vec2(-1.0), vec2(1.0)) * vec2(W * 0.28, H * 0.22);
		vec2 c = e - lk;
		float r = length(c / vec2(1.0, 1.0)) / (H * 1.75);
		float ang = atan(c.y, c.x);
		float fib = vnoise(vec2(ang * 13.0, r * 3.0)) * 0.6 + vnoise(vec2(ang * 37.0, r * 6.0 + 3.0)) * 0.4;
		float flow = fbm(vec2(ang * 3.0 + 1.0, r * 4.0 - t * 0.35), 3);        // energía que sale de la pupila
		float crypt = smoothstep(0.62, 0.78, vnoise(vec2(ang * 9.0 + 5.0, r * 9.0)));
		vec3 deep = vec3(0.09, 0.03, 0.22);
		vec3 mid = C_VIO * 1.05;
		vec3 hot = mix(C_VIO_L * 1.5, vec3(1.0, 0.88, 0.95), 0.35);
		vec3 ic = mix(hot, mid, smoothstep(0.08, 0.5, r));
		ic = mix(ic, deep, smoothstep(0.55, 1.05, r));
		ic *= 0.72 + 0.55 * fib;
		ic += C_VIO_L * smoothstep(0.55, 0.85, flow) * (1.0 - smoothstep(0.2, 0.9, r)) * 0.55;
		ic *= 1.0 - crypt * 0.35 * smoothstep(0.2, 0.6, r);
		ic = mix(ic, vec3(0.02, 0.0, 0.05), smoothstep(0.82, 1.02, r) * 0.85);           // anillo limbal oscuro
		ic += C_GOLD * smoothstep(0.32, 0.0, r) * 0.25;                               // calor dorado junto a la pupila
		// pupila rasgada (más fina cuanto más se excita el dragón)
		float pw = H * (0.16 - 0.06 * clamp(eye_k - 1.0, 0.0, 1.0)) * (1.0 + 0.12 * sin(t * 0.6));
		float ph = H * 1.45;
		float slit_w = pw * sqrt(max(1.0 - (c.y / ph) * (c.y / ph), 0.0));
		float dp = abs(c.x) - slit_w;
		float pupil = smoothstep(px, -px, dp);
		float ruff = smoothstep(H * 0.09, 0.0, abs(dp - H * 0.03)) * (1.0 - pupil);   // borde ardiente de la pupila
		ic = mix(ic, vec3(0.015, 0.0, 0.035) + C_VIO * 0.06 * smoothstep(pw, 0.0, abs(c.x)), pupil);
		ic += mix(C_VIO_L, vec3(1.0, 0.9, 0.8), 0.5) * ruff * 0.7;
		ic *= k;
		// sombra del párpado superior sobre el ojo y algo del inferior
		ic *= mix(0.35, 1.0, smoothstep(0.0, H * 0.55, dTop));
		ic *= mix(0.7, 1.0, smoothstep(0.0, H * 0.25, dBot));
		// brillos húmedos (fijos: reflejo del cielo) y línea húmeda del párpado inferior
		vec2 hp = (e - vec2(-W * 0.28, H * 0.38)) / vec2(W * 0.16, H * 0.16);
		float spec = smoothstep(1.0, 0.3, length(hp)) * 0.55;
		spec += smoothstep(H * 0.13, H * 0.04, length(e - vec2(W * 0.2, H * 0.3))) * 0.6;
		float wet = smoothstep(px * 2.5, 0.0, abs(dBot - H * 0.06)) * smoothstep(0.95, 0.3, abs(q.x)) * 0.35;
		ic += vec3(0.95, 0.92, 1.0) * (spec * open + wet) ;
		col = mix(col, ic, inside);
		// canto de los párpados: oscuro con una línea de luz arriba
		col = mix(col, vec3(0.02, 0.012, 0.04), smoothstep(px * 2.5, 0.0, abs(min(dTop, dBot))) * inX * 0.9);
		col += C_VIO_L * lidT * 0.15 * k * inX;
		// halo con la forma del ojo (sin sobresaturar)
		float dOut = max(max(-dTop, -dBot), (abs(q.x) - 1.0) * W);
		float halo = exp(-max(dOut, 0.0) * 32.0) * 0.32 + exp(-max(dOut, 0.0) * 9.0) * 0.12;
		col += C_VIO_L * halo * k * (0.3 + 0.7 * open) * (1.0 - inside);
	}

	// ---- cordilleras: la lejana se funde con el resplandor, la cercana es más oscura
	vec2 pm = cam(p, 0.25, f, t);
	float mtn = -0.09 + pow(peaks(pm.x * 2.4 + 3.0), 2.0) * 0.3;
	float inm = smoothstep(0.003, -0.003, pm.y - mtn);
	vec3 mcol = mix(vec3(0.15, 0.12, 0.3), vec3(0.08, 0.08, 0.18), clamp((mtn - pm.y) * 3.0, 0.0, 1.0));
	col = mix(col, mcol, inm);
	col += C_VIO_L * 0.18 * smoothstep(0.008, 0.0, abs(pm.y - mtn));
	vec2 pm2 = cam(p, 0.4, f, t);
	float mtn2 = -0.2 + pow(peaks(pm2.x * 3.1 + 9.0), 1.6) * 0.16;
	float inm2 = smoothstep(0.003, -0.003, pm2.y - mtn2);
	col = mix(col, mix(vec3(0.07, 0.07, 0.16), vec3(0.04, 0.045, 0.1), clamp((mtn2 - pm2.y) * 4.0, 0.0, 1.0)), inm2);
	col += C_VIO * 0.25 * smoothstep(0.006, 0.0, abs(pm2.y - mtn2));
	// bruma del valle entre las dos
	col = mix(col, vec3(0.2, 0.17, 0.38), smoothstep(0.08, 0.0, abs(pm2.y + 0.17)) * 0.35 * fbm(vec2(pm2.x * 3.0 + t * 0.03, 1.0), 2));

	// ---- castillo en el risco (derecha) y cascada
	vec2 pc = cam(p, 0.45, f, t);
	vec2 cq = (pc - vec2(aspect * 0.5 - 0.3, -0.13)) / 0.5; // bajo el panel de correo
	float cs = castle(cq);
	float rw = 0.15 + 0.1 * clamp(-cq.y, 0.0, 1.0) + 0.03 * (n1(cq.y * 14.0) - 0.5);   // el risco se ensancha hacia abajo
	float rock = max(abs(cq.x - 0.0) - rw, cq.y - 0.0 - 0.01 * n1(cq.x * 20.0));
	float solid = min(rock, cs);
	float inc = smoothstep(0.004, -0.004, solid);
	vec3 ccol = mix(vec3(0.045, 0.045, 0.11), vec3(0.08, 0.07, 0.17), smoothstep(-0.4, 0.3, cq.y));
	col = mix(col, ccol, inc);
	col += C_VIO * 0.4 * smoothstep(0.01, 0.0, abs(cs)) * step(0.0, cq.y);
	vec2 wg = cq * vec2(90.0, 55.0);
	float win = step(0.8, h21(floor(wg))) * step(abs(fract(wg.x) - 0.5), 0.18) * step(abs(fract(wg.y) - 0.5), 0.28) * step(cs, -0.004) * step(0.03, cq.y);
	col += mix(C_VIO_L, C_GOLD, 0.45) * win * (0.75 + 0.25 * sin(t * 1.3 + h21(floor(wg)) * 9.0));
	float wfx = cq.x + 0.06 + 0.006 * sin(cq.y * 18.0);
	float wf = smoothstep(0.022, 0.0, abs(wfx)) * step(cq.y, -0.01) * smoothstep(-0.9, -0.1, cq.y);
	float wfn = vnoise(vec2(cq.x * 70.0, cq.y * 7.0 + t * 1.8));
	col = mix(col, vec3(0.5, 0.65, 1.0) * (0.45 + 0.55 * wfn), wf * 0.6);
	col += vec3(0.4, 0.5, 1.0) * smoothstep(0.08, 0.0, abs(wfx)) * step(cq.y, -0.01) * 0.06;

	// ---- acantilado izquierdo con cristales elementales
	vec2 pl = cam(p, 0.6, f, t);
	float lx = -aspect * 0.5 + 0.16 + 0.07 * peaks(pl.y * 4.0 + 11.0) + 0.12 * clamp(-pl.y - 0.12, 0.0, 1.0);
	float ltop = -0.1 + 0.03 * peaks(pl.x * 9.0) - 0.25 * clamp(pl.x - (-aspect * 0.5 + 0.2), 0.0, 1.0);
	float lrock = max(pl.x - lx, pl.y - ltop);
	float inl = smoothstep(0.004, -0.004, lrock);
	col = mix(col, mix(vec3(0.03, 0.035, 0.08), vec3(0.06, 0.05, 0.13), smoothstep(-0.5, -0.1, pl.y)), inl);
	col += C_VIO * 0.3 * smoothstep(0.006, 0.0, abs(lrock)) * smoothstep(-0.4, -0.1, pl.y);
	vec2 kq = pl - vec2(-aspect * 0.5 + 0.11, ltop - 0.004);
	float cr = 1e3;
	for (int i = 0; i < 6; i++) {
		float fi = float(i);
		vec2 o = vec2((fi - 2.5) * 0.02 + 0.006 * sin(fi * 3.1), 0.0);
		vec2 q = rot((fi - 2.5) * 0.2) * (kq - o);
		float hgt = 0.04 + 0.045 * h11(fi + 3.0) + (i == 2 ? 0.06 : 0.0);
		float w = 0.011 + 0.006 * h11(fi);
		float k = clamp(q.y / hgt, 0.0, 1.0);
		cr = min(cr, max(abs(q.x) - w * (1.0 - k * k), max(-q.y, q.y - hgt)));
	}
	float kin = smoothstep(0.002, -0.002, cr);
	float kp = 0.75 + 0.25 * sin(t * 1.1);
	col = mix(col, mix(C_VIO, C_VIO_L * 1.2, smoothstep(-0.01, 0.02, sin(kq.x * 220.0 + kq.y * 90.0))) * kp, kin);
	col += C_VIO_L * exp(-max(cr, 0.0) * 28.0) * 0.4 * kp;

	// ---- niebla en dos capas
	vec2 pf = cam(p, 0.5, f, t);
	float fog1 = fbm(vec2(pf.x * 1.6 + t * 0.02, pf.y * 3.0), 3);
	col = mix(col, mix(C_NIGHT, C_VIO * 0.7, 0.35), smoothstep(0.45, 0.85, fog1) * smoothstep(0.15, -0.25, pf.y) * 0.55);
	vec2 pf2 = cam(p, 0.8, f, t);
	float fog2 = fbm(vec2(pf2.x * 2.4 - t * 0.035, pf2.y * 4.0 + 3.0), 3);
	col = mix(col, vec3(0.2, 0.18, 0.4), smoothstep(0.5, 0.9, fog2) * smoothstep(-0.15, -0.45, pf2.y) * 0.5);

	// el suelo, el altar y el círculo mágico son 3D (menu_stage.gd, encima de este fondo)

	// ---- motas mágicas que suben
	for (int l = 0; l < 3; l++) {
		float fl = float(l);
		vec2 pp = cam(p, 0.4 + fl * 0.3, f, t) * (5.0 + fl * 3.0);
		pp.y -= t * (0.08 + fl * 0.05);
		pp.x += sin(pp.y * 0.7 + fl) * 0.3;
		vec2 id = floor(pp);
		float hh = h21(id + fl * 7.0);
		vec2 o = vec2(h21(id + 3.1), h21(id + 9.7)) - 0.5;
		float m = smoothstep(0.06 + fl * 0.01, 0.0, length(fract(pp) - 0.5 - o * 0.6)) * step(0.82, hh);
		col += mix(C_VIO_L, C_GOLD, step(0.96, hh)) * m * (0.4 + 0.6 * sin(t * 2.0 + hh * 50.0)) * 0.7;
	}

	// ---- energía alrededor de la cámara (cinemática)
	if (energy > 0.001) {
		vec2 e = p - f * 0.6;
		float er = length(e);
		float ea = atan(e.y, e.x);
		float rays = h21(vec2(floor(ea * 90.0 / 6.2832), 0.0));
		float streak = smoothstep(0.75, 1.0, rays) * fract(er * 3.0 - t * 2.5 - rays * 3.0);
		col += mix(C_VIO_L, vec3(0.7, 0.9, 1.0), rays) * streak * smoothstep(0.15, 0.9, er) * energy * 1.2;
		col += C_VIO_L * energy * 0.35 * smoothstep(0.3, 1.0, er);
		col = mix(col, vec3(1.0, 0.95, 1.0), energy * energy * 0.25 * smoothstep(0.4, 0.0, er));
	}

	// ---- viñeta y gradación
	float vig = smoothstep(1.25, 0.35, length((uv - 0.5) * vec2(1.25, 1.0)));
	col *= mix(0.55, 1.0, vig);
	col = pow(max(col, 0.0), vec3(0.95));
	COLOR = vec4(col, 1.0);
}
"""


func _init() -> void:
	name = "menu_backdrop"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect = ColorRect.new()
	rect.name = "escena"
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = CODE
	mat = ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("t_off", randf() * 40.0)
	rect.material = mat
	add_child(rect)
	stage = MenuStage.new()
	add_child(stage)
	resized.connect(_fit)


var _look := Vector2.ZERO


## Las pupilas del dragón siguen al ratón con retraso (se mueven poco: es un vistazo, no un seguimiento exacto).
func _process(dt: float) -> void:
	if not is_visible_in_tree() or size.x <= 0.0:
		return
	var m := get_local_mouse_position()
	var want := Vector2((m.x / size.x - 0.5) * 2.0, -(m.y / size.y - 0.15) * 1.4).clamp(Vector2(-1, -1), Vector2(1, 1))
	_look = _look.lerp(want, 1.0 - exp(-dt * 2.5))
	mat.set_shader_parameter("look", _look)


func _fit() -> void:
	if size.y > 0.0:
		mat.set_shader_parameter("aspect", size.x / size.y)


## Parámetros de la cinemática (los tweens de menu_cinematic.gd los animan).
func set_param(k: String, v: float) -> void:
	match k:
		"circle_k":
			stage.set_param("glow", v)
		"dive":
			stage.set_param("dive", v)
	mat.set_shader_parameter(k, v)


## Igual que set_param con el valor primero (Tween.tween_method con bind de la clave).
func set_k(v: float, k: String) -> void:
	set_param(k, v)


func get_param(k: String) -> float:
	if k == "dive":
		return stage.dive
	if k == "circle_k":
		return stage.glow
	var v = mat.get_shader_parameter(k)
	return float(v) if v != null else 0.0
