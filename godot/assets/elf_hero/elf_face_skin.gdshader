// Piel viva de la cara del elfo: el color pintado más poros, manchas y rubor calculados sobre la posición en reposo
// (CUSTOM0, la pone elf_face.gd: sin costuras de UV ni límite de textura), y una luz que atraviesa un poco la piel.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform bool use_color = false; // el borde de los párpados trae su color en los vértices

uniform float blink; // solo el borde de los párpados (UV2: cuánto baja y avanza)

uniform float frown; // ceño: surcos entre las cejas
uniform float raised; // cejas arriba: arrugas de la frente

uniform float lid_top[33]; // altura del borde del párpado de arriba, del lagrimal al rabillo
uniform vec2 lid_x = vec2(0.0);
uniform sampler2D bag_tone : filter_linear, repeat_disable;
uniform sampler2D mouth_tone : filter_linear, repeat_disable;
uniform float parted; // boca abierta: la sombra de la raja se va
uniform float lid_crease[13]; // altura del pliegue, calcada del retrato objetivo

uniform vec3 skin_tint = vec3(1.0); // tono de piel elegido (elf_traits.gd): multiplica la pintura
uniform vec3 hair_col = vec3(0.84, 0.84, 0.87); // color del pelo (elf_traits.gd): los pelitos del nacimiento
uniform float neck_cut = 0.0; // bajo esta altura, por delante, la piel va dentro de la ropa
varying vec3 rest;
varying float oil;

void vertex() {
	rest = CUSTOM0.xyz;
	VERTEX.y -= blink * UV2.x;
	VERTEX.z += blink * UV2.y;
}

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// distancia al poro más cercano (celdas)
float cells(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	float best = 1.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			for (int z = -1; z <= 1; z++) {
				vec3 g = vec3(float(x), float(y), float(z));
				vec3 o = vec3(hash(i + g), hash(i + g + 31.4), hash(i + g + 71.7));
				best = min(best, length(g + o - f));
			}
		}
	}
	return best;
}

// mancha suave alrededor de c (a los dos lados de la cara)
float spot(vec3 c, vec3 r) {
	vec3 d = (vec3(abs(rest.x), rest.y, rest.z) - c) / r;
	return exp(-dot(d, d));
}

// altura a lo ancho de la boca, cada 6 mm desde el centro
float curve(float x, float a, float b, float c, float d, float e, float f) {
	float s = clamp(x / 0.006, 0.0, 4.999);
	float k = fract(s);
	int i = int(s);
	return i == 0 ? mix(a, b, k) : i == 1 ? mix(b, c, k) : i == 2 ? mix(c, d, k) : i == 3 ? mix(d, e, k) : mix(e, f, k);
}

// nacimiento del pelo (borde del cuero cabelludo del GLB, medido): altura cada 16 mm desde el centro
float hairline(float x) {
	float s = clamp(x / 0.016, 0.0, 4.999);
	float k = fract(s);
	int i = int(s);
	return i == 0 ? mix(1.847, 1.848, k) : i == 1 ? mix(1.848, 1.846, k) : i == 2 ? mix(1.846, 1.840, k) : i == 3 ? mix(1.840, 1.822, k) : mix(1.822, 1.788, k);
}

void fragment() {
	if (rest.y < neck_cut && rest.z > 0.0) {
		discard;
	}
	vec3 col = texture(albedo_tex, UV).rgb;
	col = clamp(col + (col - textureLod(albedo_tex, UV, 2.6).rgb) * 0.45, 0.0, 1.0); // la pintura tiene menos de 2 puntos por mm: se le devuelve el filo
	if (use_color) { // el párpado trae su color en los vértices; solo en la franja de la costura pasa a la pintura de la cara
		float seam = length(vec2((abs(rest.x) - 0.0370) / 0.0225, (rest.y - 1.7755) / 0.0134));
		float torn = smoothstep(0.004, 0.012, length(fwidth(UV))); // el triángulo cruza un corte de la pintura: ahí no vale
		col = mix(COLOR.rgb, col, smoothstep(0.84, 0.97, seam) * (1.0 - torn));
	}
	float px = length(fwidth(rest)); // metros por píxel: de lejos se apaga el detalle fino
	float fine = 1.0 - smoothstep(0.00045, 0.0011, px);
	// el contorno de sus labios, el del modelo: arco suave arriba, comisuras en punta
	float lip_x = abs(rest.x);
	float lip_top = curve(lip_x, 1.7016, 1.7029, 1.7019, 1.7000, 1.6980, 1.6950);
	float lip_bot = lip_x < 0.016 ? mix(1.6845, 1.6865, pow(lip_x / 0.016, 2.0)) : mix(1.6865, 1.6925, clamp((lip_x - 0.016) / 0.013, 0.0, 1.0));
	float lips = smoothstep(-0.0012, 0.0012, lip_top - rest.y) * smoothstep(-0.0014, 0.0014, rest.y - lip_bot)
		* (1.0 - smoothstep(0.022, 0.031, lip_x)) * smoothstep(0.095, 0.105, rest.z);
	col *= mix(vec3(1.0), vec3(1.025, 0.965, 0.965), lips); // su boca, con algo más de color

	// moteado: zonas más rosadas, más amarillas, más oscuras
	col *= 1.0 + (noise(rest * 160.0) - 0.5) * 0.03 + (noise(rest * 520.0) - 0.5) * 0.035; // poco moteado: piel pareja
	col *= mix(vec3(1.0), vec3(1.025, 0.975, 0.96), smoothstep(0.45, 0.85, noise(rest * 105.0 + 11.0)));
	col *= mix(vec3(1.0), vec3(1.01, 1.00, 0.95), smoothstep(0.5, 0.85, noise(rest * 85.0 + 37.0)) * 0.5);
	// sangre bajo la piel: nariz, mejillas, orejas, barbilla
	float red = spot(vec3(0.0, 1.732, 0.140), vec3(0.016, 0.011, 0.03)) * 0.85
		+ spot(vec3(0.043, 1.735, 0.095), vec3(0.024, 0.017, 0.035)) * 0.55
		+ spot(vec3(0.090, 1.755, 0.0), vec3(0.022, 0.035, 0.045)) * 0.6
		+ spot(vec3(0.0, 1.662, 0.115), vec3(0.020, 0.012, 0.03)) * 0.35;
	col *= mix(vec3(1.0), vec3(1.05, 0.94, 0.93), clamp(red, 0.0, 1.0));
	col *= mix(vec3(1.0), vec3(1.07, 1.07, 1.03), spot(vec3(0.034, 1.7615, 0.10), vec3(0.017, 0.006, 0.04)) * 0.9); // sin ojeras: se les quita el violeta pintado
	// barba afeitada: sombra fría y puntitos en mandíbula, barbilla y bigote
	float beard = clamp(spot(vec3(0.0, 1.668, 0.095), vec3(0.045, 0.020, 0.07)) + spot(vec3(0.050, 1.695, 0.060), vec3(0.028, 0.028, 0.06))
		+ spot(vec3(0.011, 1.7075, 0.125), vec3(0.017, 0.0055, 0.03)), 0.0, 1.0) * (1.0 - lips);
	col *= mix(vec3(1.0), vec3(0.90, 0.92, 0.94), beard * 0.8);
	col *= 1.0 - 0.07 * beard * fine * smoothstep(0.76, 0.90, noise(rest * 1900.0));
	// pecas apenas visibles en nariz y pómulos
	float freckle = smoothstep(0.76, 0.86, noise(rest * 620.0 + 5.0)) * clamp(spot(vec3(0.022, 1.742, 0.12), vec3(0.036, 0.016, 0.06)), 0.0, 1.0);
	col *= mix(vec3(1.0), vec3(0.86, 0.76, 0.70), freckle * 0.28);

	// relieve: poros, grano y arrugas finas de los labios
	float nose = spot(vec3(0.0, 1.736, 0.135), vec3(0.022, 0.022, 0.04));
	float pore = smoothstep(0.0, 0.42, cells(rest * 1100.0));
	float h = (pore - 1.0) * (0.000040 + 0.000055 * nose) * (1.0 - lips);
	h += (noise(rest * 2600.0) - 0.5) * 0.000018 + (noise(rest * 420.0) - 0.5) * 0.00011;
	h += lips * (noise(vec3(rest.x * 1300.0, rest.y * 450.0, rest.z * 300.0)) - 0.5) * 0.00003;
	// microarrugas cruzadas, como las de la piel de cerca
	vec3 q1 = vec3(rest.x * 0.83 + rest.y * 0.55, rest.y * 0.83 - rest.x * 0.55, rest.z);
	vec3 q2 = vec3(rest.x * 0.80 - rest.y * 0.60, rest.y * 0.80 + rest.x * 0.60, rest.z);
	float w1 = 1.0 - abs(noise(q1 * vec3(1500.0, 520.0, 800.0)) * 2.0 - 1.0);
	float w2 = 1.0 - abs(noise(q2 * vec3(1500.0, 520.0, 800.0) + 19.0) * 2.0 - 1.0);
	float wrinkle = max(smoothstep(0.80, 1.0, w1), smoothstep(0.80, 1.0, w2));
	float lid_skin = 1.0 - smoothstep(1.0, 1.6, length(vec2((abs(rest.x) - 0.0357) / 0.022, (rest.y - 1.7755) / 0.0115)));
	wrinkle *= 1.0 - 0.85 * lid_skin;
	h -= wrinkle * 0.000010 * (1.0 - lips);
	col *= 1.0 - wrinkle * 0.018 * fine * (1.0 - lips);
	h *= fine;
	// labios: pliegues finos y la línea entre ellos; sin contorno dibujado
	float ax = lip_x;
	float mid_y = curve(ax, 1.6946, 1.6950, 1.6956, 1.6952, 1.6945, 1.6940);
	float warp = (noise(rest * 700.0) - 0.5) * 0.0006;
	float crack = smoothstep(0.55, 0.92, 1.0 - abs(noise(vec3((rest.x + warp) * 1500.0, rest.y * 420.0, rest.z * 300.0)) * 2.0 - 1.0));
	col *= 1.0 - lips * (0.025 * crack - 0.011);
	h -= lips * crack * 0.000014;
	col *= 1.0 - 0.36 * (1.0 - parted) * exp(-pow((rest.y - mid_y) / 0.00045, 2.0)) * (1.0 - smoothstep(0.025, 0.031, ax)) * step(0.095, rest.z);
	float face_front = smoothstep(0.085, 0.100, rest.z);
	float lid_u = (abs(rest.x) - lid_x.x) / max(lid_x.y - lid_x.x, 0.001);
	float lf = clamp(lid_u, 0.0, 1.0) * 12.0;
	int li = int(min(floor(lf), 11.0));
	float crease_y = mix(lid_crease[li], lid_crease[li + 1], lf - float(li));
	float crease = exp(-pow((rest.y - crease_y) / 0.0015, 2.0)) * smoothstep(0.02, 0.2, lid_u) * (1.0 - smoothstep(0.85, 1.12, lid_u))
		* smoothstep(0.070, 0.085, rest.z) * step(0.001, lid_x.y);
	h -= crease * 0.00016;
	float fold_lit = exp(-pow((rest.y - crease_y + 0.0012) / 0.0008, 2.0)) * smoothstep(0.08, 0.3, lid_u) * (1.0 - smoothstep(0.75, 1.0, lid_u))
		* smoothstep(0.070, 0.085, rest.z) * step(0.001, lid_x.y);
	col *= 1.0 + 0.08 * fold_lit; // el párpado coge luz bajo el pliegue
	col *= mix(vec3(1.0), vec3(0.82, 0.74, 0.72), crease); // pliegue suave: se funde con la piel, no es una raya
	float eye_span = smoothstep(0.0, 0.2, lid_u) * (1.0 - smoothstep(0.8, 1.05, lid_u)) * smoothstep(0.070, 0.085, rest.z) * step(0.001, lid_x.y);
	float sag = sin(3.14159 * clamp(lid_u, 0.0, 1.0));
	// bajo el ojo, como en el retrato: un rodete apenas marcado y una sola sombra suave que lo recoge
	float roll = exp(-pow((rest.y - (1.7702 - 0.0006 * sag)) / 0.0011, 2.0)) * eye_span;
	col *= 1.0 + 0.04 * roll;
	col *= mix(vec3(1.0), vec3(0.84, 0.77, 0.76), exp(-pow(distance(vec2(abs(rest.x), rest.y), vec2(0.0186, 1.7708)) / 0.0012, 2.0))); // sin canto claro bajo el lagrimal
	// la ojera: tono medido en el retrato (0.5 = igual), espejado en los dos ojos y fundido en los bordes
	vec2 bag = vec2((abs(rest.x) - 0.0135) / 0.041, (1.7716 - rest.y) / 0.0176);
	float bag_w = smoothstep(0.0, 0.14, bag.x) * (1.0 - smoothstep(0.86, 1.0, bag.x)) * smoothstep(0.0, 0.07, bag.y) * (1.0 - smoothstep(0.75, 1.0, bag.y))
		* smoothstep(0.070, 0.085, rest.z) * step(0.001, lid_x.y);
	col *= mix(vec3(1.0), mix(vec3(1.0), texture(bag_tone, bag).rgb * 2.0, 0.6), bag_w);
	vec2 kiss = vec2(abs(rest.x) / 0.040, (1.712 - rest.y) / 0.036);
	float kiss_w = (1.0 - smoothstep(0.82, 1.0, kiss.x)) * smoothstep(0.0, 0.12, kiss.y) * (1.0 - smoothstep(0.88, 1.0, kiss.y)) * smoothstep(0.085, 0.100, rest.z);
	col *= mix(vec3(1.0), texture(mouth_tone, kiss).rgb * 2.0, kiss_w);
	h += roll * 0.00012;
	float u_top = clamp(lid_u, 0.0, 1.0) * 32.0;
	int ti = int(min(floor(u_top), 31.0));
	float root_y = mix(lid_top[ti], lid_top[ti + 1], u_top - float(ti));
	col *= mix(vec3(1.0), vec3(0.76, 0.68, 0.67), exp(-pow((rest.y - root_y - 0.0003) / 0.0012, 2.0)) * eye_span);
	float knit = exp(-pow((abs(rest.x) - 0.0056 - (rest.y - 1.792) * 0.14) / 0.0016, 2.0))
		* smoothstep(1.7815, 1.7870, rest.y) * (1.0 - smoothstep(1.7960, 1.8080, rest.y)) * face_front * frown;
	float brow_line = 0.0;
	for (int i = 0; i < 3; i++) {
		float y = 1.8115 + 0.0085 * float(i) + 0.0009 * sin(rest.x * 95.0 + float(i) * 2.0);
		brow_line += exp(-pow((rest.y - y) / 0.0009, 2.0));
	}
	brow_line *= (1.0 - smoothstep(0.022, 0.048, abs(rest.x))) * face_front * raised;
	h -= knit * 0.00016 + brow_line * 0.00012;
	col *= 1.0 - 0.035 * knit - 0.025 * brow_line;
	col *= 1.0 - (1.0 - pore) * 0.08 * fine * (1.0 - lips) * (0.5 + nose);

	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	vec3 r1 = cross(dpy, NORMAL);
	vec3 r2 = cross(NORMAL, dpx);
	float det = dot(dpx, r1);
	vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	if (abs(det) > 1e-14) {
		NORMAL = normalize(abs(det) * NORMAL - grad);
	}

	col *= mix(vec3(1.0), vec3(1.20, 1.17, 1.15), spot(vec3(0.0125, 1.7855, 0.08), vec3(0.0065, 0.0060, 1.0))); // fuera la mancha oscura pintada entre la ceja y la nariz
	col = mix(vec3(dot(col, vec3(0.2126, 0.7152, 0.0722))), col, 0.80) * vec3(1.02, 1.03, 1.05); // más pálida y menos rosada, como en el retrato
	// la frente se quemaba: las luces se recogen y lo pintado se iguala un poco (objetivo de codex-face/pic2)
	float lum = dot(col, vec3(0.2126, 0.7152, 0.0722));
	col *= mix(1.0, 0.93, smoothstep(0.60, 0.90, lum)) * 0.985;
	col *= skin_tint;
	// el nacimiento no es un corte: sombra del cuero y pelitos cortos que bajan unos mm, más ralos cuanto más abajo
	float below = hairline(abs(rest.x)) - rest.y;
	float front = smoothstep(0.015, 0.035, rest.z) * step(1.76, rest.y) * (1.0 - smoothstep(0.068, 0.078, abs(rest.x))); // no en la mejilla junto a la sien
	float near_h = (1.0 - smoothstep(-0.001, 0.007, below)) * front;
	float wisp = smoothstep(0.70, 0.86, noise(vec3(rest.x * 5200.0, rest.y * 260.0, rest.z * 5200.0))) * (1.0 - smoothstep(-0.001, 0.005, below)) * fine;
	col *= 1.0 - 0.16 * near_h;
	col = mix(col, hair_col * 0.75, clamp(wisp * front * 0.55 + (1.0 - smoothstep(-0.0025, 0.002, below)) * front * 0.45, 0.0, 1.0));
	ALBEDO = col;
	// brillo: frente, nariz y labios más grasos que las mejillas, a manchas
	float shine = spot(vec3(0.0, 1.815, 0.10), vec3(0.04, 0.03, 0.06)) + nose;
	ROUGHNESS = clamp(0.66 - 0.15 * shine - 0.24 * lips + (noise(rest * 300.0 + 9.0) - 0.5) * 0.18, 0.2, 0.8);
	if (use_color) { // el borde del párpado está mojado (alfa del color), sobre todo hacia el lagrimal
		float wet = 1.0 - COLOR.a;
		ROUGHNESS = mix(ROUGHNESS, mix(0.34, 0.18, 1.0 - smoothstep(0.019, 0.027, abs(rest.x))), wet);
		ALBEDO = col * mix(vec3(1.0), vec3(0.93, 0.92, 0.93), wet);
		// el brillo de la lágrima: pequeño y roto, junto al lagrimal
		float tear = wet * (1.0 - smoothstep(0.0195, 0.0245, abs(rest.x))) * smoothstep(0.45, 0.75, noise(rest * 2400.0));
		EMISSION = vec3(0.9, 0.92, 0.95) * tear * pow(max(dot(NORMAL, normalize(vec3(0.15, 0.45, 0.88))), 0.0), 8.0) * 0.5;
	}
	SPECULAR = 0.4;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = clamp((ndl + 0.26) / 1.26, 0.0, 1.0); // la luz da la vuelta a los huecos (cuenca, ala de la nariz) sin dejar un corte oscuro
	float wrap = clamp((ndl + 0.45) / 1.45, 0.0, 1.0);
	// la luz se cuela bajo la piel: el borde de la sombra se tiñe de rojo
	float att = mix(1.0, ATTENUATION, 0.62); // la piel deja pasar algo de luz: la sombra de la ceja y de la cuenca no es un corte duro
	DIFFUSE_LIGHT += (vec3(lit) * 0.85 + vec3(wrap) * vec3(0.24, 0.12, 0.09)) * att * LIGHT_COLOR / PI;
	vec3 hv = normalize(LIGHT + VIEW);
	float ndh = clamp(dot(NORMAL, hv), 0.0, 1.0);
	float power = exp2((1.0 - ROUGHNESS) * 9.0);
	float spec = pow(ndh, power) * (power + 2.0) / 8.0 * 0.035;
	float fuzz = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * 0.07; // pelusilla
	SPECULAR_LIGHT += (spec * lit + fuzz * wrap) * ATTENUATION * LIGHT_COLOR / PI;
}
