// Piel de la elfa en el visor: pintura × color de los vértices (dentro de los labios), normal map y arrugas que no mueven malla
// (como elf_face_skin.gdshader del elfo): R = surcos del entrecejo (ceño), G = líneas de la frente (cejas arriba), en assets/arrugas_2048.png.
shader_type spatial;
render_mode cull_disabled;   // por dentro de la cabeza se ve la piel, no el fondo (huecos junto al ojo)
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D wrinkle_tex : filter_linear_mipmap;
uniform bool use_vc = true;
uniform bool use_normal = true;
uniform bool clay = false;
uniform float frown = 0.0;
uniform float raised = 0.0;
uniform int dbg = 0;
uniform float lipbase = 0.9; // en reposo también: la cara de abajo de los labios (normal hacia abajo) se giraba a negro-violeta; se gira hacia la cámara
uniform float lipfix = 0.0; // 0 en reposo (labios aprobados intactos); sube con beso/boca abierta
uniform mat4 skin_d = mat4(1.0); // pose del hueso Head · inversa del reposo (cara.gd). VERTEX ya viene esqueletizado.
uniform float lid_rim = 0.0; // 1 solo en el material de las tiras de párpado (cara.gd): COLOR.a marca el reborde
uniform mat4 neck_d = mat4(1.0); // el anillo del cuello pesa a Neck, no a Head
varying vec3 mp_skin;
varying float en_cuello;
float _costura_de(vec3 p) {
	float banda = smoothstep(-0.130, -0.108, p.y) * (1.0 - smoothstep(-0.100, -0.074, p.y));
	float rad = length(p.xz);
	float tubo = smoothstep(0.010, 0.020, rad) * (1.0 - smoothstep(0.058, 0.082, rad));
	return banda * tubo * smoothstep(-0.018, 0.016, p.z);
}
void vertex() {
	// El escalón es geometría: no se mueven vértices. El reposo de Neck solo entra si cae en la costura; el resto sigue en Head.
	vec3 ph = (inverse(skin_d) * vec4(VERTEX, 1.0)).xyz;
	vec3 pn = (inverse(neck_d) * vec4(VERTEX, 1.0)).xyz;
	if (_costura_de(pn) > _costura_de(ph) && _costura_de(pn) > 0.15) { mp_skin = pn; en_cuello = 1.0; }
	else { mp_skin = ph; en_cuello = 0.0; }
}
void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	vec3 vc = COLOR.rgb;
	vc = mix(vc, max(vc, vec3(0.62, 0.36, 0.35)), lipfix); // al fruncir o abrir, el borde de dentro del labio asoma: rosa, no casi negro
	if (use_vc) c *= vc;
	// zona de los labios en la textura (u .26-.42, v .71-.78): los rincones oscuros de la pintura se amontonan en manchas al fruncir/abrir; solo con lipfix > 0
	float zone = smoothstep(0.24, 0.29, UV.x) * smoothstep(0.44, 0.39, UV.x) * smoothstep(0.69, 0.73, UV.y) * smoothstep(0.80, 0.76, UV.y);
	float lum = dot(c, vec3(0.30, 0.59, 0.11));
	c = mix(c, vec3(0.66, 0.44, 0.41), lipfix * zone * smoothstep(0.52, 0.22, lum) * 0.8);
	if (clay) c = vec3(0.72, 0.70, 0.68);
	vec2 wr = texture(wrinkle_tex, UV).rg;
	float h = -(wr.r * frown * 0.00018 + wr.g * raised * 0.00013); // metros
	vec3 dpx = dFdx(VERTEX); vec3 dpy = dFdy(VERTEX);
	vec3 r1 = cross(dpy, NORMAL); vec3 r2 = cross(NORMAL, dpx); float det = dot(dpx, r1);
	vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	NORMAL = normalize(abs(det) * NORMAL - grad);
	NORMAL = normalize(mix(NORMAL, normalize(VIEW), 0.55 * lipfix * zone)); // las normales de los labios fruncidos/abiertos caen hacia atrás y dejan sombras negras: se giran hacia la cámara
	{ // en reposo: la cara de abajo de los labios (normal hacia abajo, en el mundo) quedaba negro-violeta y parecía un bulto; se sube sin tocar lo demás
		vec3 nw = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
		float down = smoothstep(0.0, -0.6, nw.y);
		nw.y = mix(nw.y, 0.35, lipbase * zone * down);
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(nw), 0.0)).xyz);
	}
	// variación de color suave: mejillas y nariz más cálidas, alrededor de los ojos algo más frío
	{
		float mej = max(exp(-(pow((UV.x - 0.17) / 0.07, 2.0) + pow((UV.y - 0.66) / 0.06, 2.0))), exp(-(pow((UV.x - 0.49) / 0.07, 2.0) + pow((UV.y - 0.66) / 0.06, 2.0))));
		float nar = exp(-(pow((UV.x - 0.332) / 0.035, 2.0) + pow((UV.y - 0.655) / 0.035, 2.0)));
		float ojo = max(exp(-(pow((UV.x - 0.215) / 0.085, 2.0) + pow((UV.y - 0.545) / 0.05, 2.0))), exp(-(pow((UV.x - 0.449) / 0.085, 2.0) + pow((UV.y - 0.545) / 0.05, 2.0))));
		c *= mix(vec3(1.0), vec3(1.035, 0.975, 0.965), clamp(mej * 0.8 + nar * 0.6, 0.0, 1.0));
		c *= mix(vec3(1.0), vec3(0.975, 0.99, 1.02), ojo * 0.7);
	}
	// cuenca del ojo: pliegue del párpado y sombra suave arriba, borde del ojo menos rosa; fosas de la nariz más cálidas y mates
	float orb = 0.0; float pli = 0.0; float bor = 0.0;
	for (int e = 0; e < 2; e++) {
		float uc = e == 0 ? 0.215 : 0.449; float du = (UV.x - uc) / 0.09;
		pli = max(pli, exp(-(du * du + pow((UV.y - 0.510) / 0.010, 2.0))));
		orb = max(orb, exp(-(du * du + pow((UV.y - 0.497) / 0.030, 2.0))));
		bor = max(bor, exp(-(pow((UV.x - uc) / 0.085, 2.0) + pow((UV.y - 0.545) / 0.028, 2.0))));
	}
	c *= 1.0 - 0.13 * pli - 0.12 * orb;
	{	// cuenca: el ojo se hunde bajo el hueso de la ceja (sombra suave, algo fria, justo encima del pliegue)
		float soc = 0.0;
		for (int es = 0; es < 2; es++) {
			float ucs = es == 0 ? 0.215 : 0.449; float dus = (UV.x - ucs) / 0.095;
			soc = max(soc, exp(-(dus * dus + pow((UV.y - 0.503) / 0.014, 2.0))));
		}
		c *= mix(vec3(1.0), vec3(0.90, 0.88, 0.89), soc * 0.60);
	}
	// párpado de arriba: la pintura es rosa. Se lleva al tono de la frente y queda solo un resto de calor.
	float tapa_sup = 0.0;
	for (int e3 = 0; e3 < 2; e3++) {
		float uc3 = e3 == 0 ? 0.215 : 0.449;
		float du3 = (UV.x - uc3) / 0.058;
		float dv3 = (UV.y - 0.526) / 0.018;
		tapa_sup = max(tapa_sup, exp(-(du3 * du3 + dv3 * dv3)));
	}
	float lm_lid = dot(c, vec3(0.30, 0.59, 0.11));
	c = mix(c, vec3(lm_lid) * vec3(1.09, 0.975, 0.925), clamp(tapa_sup, 0.0, 1.0) * 0.84);
	// la ceja pintada es una banda recta debajo del pelo. Se aclara hacia la frente para que manden los trazos.
	float ceja_tex = 0.0;
	for (int e4 = 0; e4 < 2; e4++) {
		float uc4 = e4 == 0 ? 0.226 : 0.438;
		float du4 = (UV.x - uc4) / 0.092;
		float dv4 = (UV.y - 0.509) / 0.022;
		ceja_tex = max(ceja_tex, exp(-pow(du4 * du4 + dv4 * dv4, 1.4)));      // banda ancha y plana: cubre toda la ceja vieja pintada
	}
	vec3 piel_frente = texture(albedo_tex, vec2(UV.x, UV.y - 0.062)).rgb;
	float lf = dot(piel_frente, vec3(0.30, 0.59, 0.11));
	float lcj = dot(c, vec3(0.30, 0.59, 0.11));
	float oscura = smoothstep(0.0, 0.07, lf - lcj);
	c = mix(c, piel_frente * (lcj / max(lf, 0.02)), ceja_tex * oscura * 0.97);
	{	// la piel entre los pelos: lo que queda se lleva al tono de la frente (sin mancha gris/marron pintada)
		float lc2 = dot(c, vec3(0.30, 0.59, 0.11));
		c = mix(c, piel_frente, ceja_tex * smoothstep(0.0, 0.05, lf - lc2) * 0.85);
	}
	// ojeras: máscara suave bajo el párpado. Arriba no llega al pliegue (v~0.51). Hacia la nariz se apaga para dejar esa sombra.
	float oj = 0.0;
	for (int e2 = 0; e2 < 2; e2++) {
		float uc2 = e2 == 0 ? 0.215 : 0.449;
		float dx2 = (UV.x - uc2) / 0.140;
		float hacia_nariz = e2 == 0 ? (UV.x - uc2) : (uc2 - UV.x);
		float fuera = 1.0 - smoothstep(0.022, 0.058, hacia_nariz);
		float yb = smoothstep(0.534, 0.550, UV.y) * (1.0 - smoothstep(0.578, 0.622, UV.y));
		oj = max(oj, exp(-dx2 * dx2) * yb * fuera);
	}
	float lm = dot(c, vec3(0.30, 0.59, 0.11));
	c = mix(c, vec3(lm * 1.02, lm * 0.93, lm * 0.88), 0.30 * bor * smoothstep(0.538, 0.558, UV.y) * (1.0 - oj));      // el rosa se queda en el borde de abajo; el párpado de arriba va en el tono de la piel
	float fos = max(exp(-(pow((UV.x - 0.310) / 0.024, 2.0) + pow((UV.y - 0.650) / 0.013, 2.0))), exp(-(pow((UV.x - 0.354) / 0.024, 2.0) + pow((UV.y - 0.650) / 0.013, 2.0))));
	c = mix(c, vec3(0.78, 0.58, 0.53) * (0.55 + lm * 0.6), 0.30 * fos);
	vec3 loc_alb = texture(albedo_tex, UV).rgb;
	vec3 mej_alb = texture(albedo_tex, vec2(UV.x, clamp(UV.y + 0.055, 0.0, 0.70))).rgb;
	vec3 raz = clamp(mej_alb / max(loc_alb, vec3(0.05)), vec3(0.70), vec3(1.40));
	c *= mix(vec3(1.0), raz, oj);
	// La esquina exterior mira de lado y queda más oscura que la mejilla. Se gira solo esa normal hacia la cámara; el centro, que ya mira de frente, no cambia. El normal map pisa esta normal, así que ahí no se usa.
	float frente = clamp(dot(normalize(NORMAL), vec3(0.0, 0.0, 1.0)), 0.0, 1.0);
	float de_lado = 1.0 - frente;
	float k = oj * smoothstep(0.05, 0.40, de_lado);
	if (oj > 0.04) NORMAL = normalize(mix(NORMAL, vec3(0.0, 0.0, 1.0), clamp(k * 0.55, 0.0, 0.42)));
	c *= mix(1.0, 1.065, oj);
	// un poco más de rojo en la punta de la nariz, las mejillas y la oreja
	float oreja = smoothstep(0.062, 0.092, abs(mp_skin.x)) * smoothstep(-0.01, 0.05, mp_skin.y) * (1.0 - smoothstep(0.145, 0.185, mp_skin.y));
	float mej2 = max(exp(-(pow((UV.x - 0.17) / 0.07, 2.0) + pow((UV.y - 0.66) / 0.06, 2.0))), exp(-(pow((UV.x - 0.49) / 0.07, 2.0) + pow((UV.y - 0.66) / 0.06, 2.0))));
	float nar2 = exp(-(pow((UV.x - 0.332) / 0.035, 2.0) + pow((UV.y - 0.655) / 0.035, 2.0)));
	float rubor = clamp(mej2 * 0.85 + nar2 * 1.15, 0.0, 1.0);
	c = mix(c, c * vec3(1.09, 0.90, 0.86), rubor * 0.28);
	c = mix(c, c * vec3(1.16, 0.84, 0.78), oreja * 0.50);
	// poro muy fino: solo en el color, y se apaga cuando el texel es más grande que el poro
	float poro = sin(UV.x * 920.0 + sin(UV.y * 710.0) * 2.0) * sin(UV.y * 840.0 + UV.x * 130.0);
	poro *= 1.0 - smoothstep(0.0015, 0.006, length(fwidth(UV)));
	c *= 1.0 + poro * 0.016;
	// línea entre los labios: más clara, más cálida y sin el surco duro del normal map
	float labio_linea = exp(-pow((UV.y - 0.716) / 0.0085, 2.0)) * smoothstep(0.27, 0.31, UV.x) * smoothstep(0.40, 0.36, UV.x);
	float llum = dot(c, vec3(0.30, 0.59, 0.11));
	c = mix(c, vec3(0.74, 0.52, 0.48), labio_linea * smoothstep(0.62, 0.26, llum) * 0.80);      // la raya entre los labios: sombra suave, no linea oscura
	NORMAL = normalize(mix(NORMAL, normalize(vec3(NORMAL.x * 0.4, 0.12, 0.92)), labio_linea * 0.7));
	// costura bajo el mentón: el anillo trae normales hacia abajo y el arreglo anterior las ponía de cara a la cámara
	// (raya clara) sin apagar el surco. Aquí el color es el del cuello, y la normal es la del tubo, hacia fuera.
	float costura_c = _costura_de(mp_skin) * (1.0 - smoothstep(0.050, 0.088, abs(mp_skin.x)));
	vec3 piel_cuello = vec3(0.815, 0.670, 0.600);
	c = mix(c, piel_cuello, clamp(costura_c, 0.0, 1.0) * 0.72);
	vec3 radial = vec3(mp_skin.x, 0.0, mp_skin.z);
	vec3 n_rest = length(radial) > 0.004 ? normalize(radial + vec3(0.0, 0.22, 0.0)) : vec3(0.0, 0.2, 1.0);
	vec3 n_model = ((en_cuello > 0.5 ? neck_d : skin_d) * vec4(n_rest, 0.0)).xyz;
	vec3 n_view = normalize((VIEW_MATRIX * vec4(normalize(n_model), 0.0)).xyz);
	NORMAL = normalize(mix(NORMAL, n_view, smoothstep(0.08, 0.62, costura_c)));
	float rimw = lid_rim * COLOR.a;
	c = mix(c, vec3(0.92, 0.76, 0.72), 0.32 * rimw);      // reborde del parpado: grosor rosado-claro que recoge luz
	float face_front = smoothstep(0.043,0.077,mp_skin.z);
	float cheek_hollow = exp(-pow((abs(mp_skin.x)-0.055)/0.016,2.0)-pow((mp_skin.y+0.035)/0.021,2.0)) * face_front;
	float high_cheek = exp(-pow((abs(mp_skin.x)-0.058)/0.018,2.0)-pow((mp_skin.y+0.003)/0.018,2.0)) * face_front;
	c *= mix(vec3(1.0), vec3(0.923,0.886,0.886), cheek_hollow*0.68);
	c = mix(c, c*vec3(1.031,0.982,0.970),high_cheek*0.61);
	c = mix(c, c*vec3(0.96,0.89,0.92),zone*0.43);
	ALBEDO = c * (1.0 - 0.05 * wr.r * frown - 0.03 * wr.g * raised);
	if (use_normal && oj < 0.04 && labio_linea < 0.25 && costura_c < 0.08) NORMAL_MAP = texture(normal_tex, UV).rgb;
	// transmisión solo en oreja y punta de la nariz: sin suelo en todo el fresnel (eso encendía el puente de la nariz)
	float rim_s = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.4);
	float punta_sss = exp(-(pow((UV.x - 0.332) / 0.018, 2.0) + pow((UV.y - 0.640) / 0.016, 2.0)));
	float sss = rim_s * clamp(oreja * 1.15 + nar2 * 0.45 + punta_sss * 0.7, 0.0, 1.0);
	EMISSION = vec3(0.55, 0.22, 0.15) * sss * 0.09 + vec3(0.025, 0.012, 0.010) * rimw;
	if (dbg == 1) { EMISSION = c; ALBEDO = vec3(0.0); }
	if (dbg == 2) { EMISSION = COLOR.rgb; ALBEDO = vec3(0.0); }
	// menos brillo húmedo en la frente, la punta de la nariz y el labio de arriba; queda un reflejo suave
	float fren = exp(-(pow((UV.x - 0.332) / 0.10, 2.0) + pow((UV.y - 0.36) / 0.06, 2.0)));
	float punta = exp(-(pow((UV.x - 0.332) / 0.022, 2.0) + pow((UV.y - 0.625) / 0.020, 2.0)));
	float labio_sup = exp(-(pow((UV.x - 0.332) / 0.055, 2.0) + pow((UV.y - 0.708) / 0.012, 2.0)));
	ROUGHNESS = clamp(0.86 - 0.08 * fren - 0.05 * punta + 0.06 * fos + 0.06 * labio_sup + 0.05 * costura_c, 0.66, 0.94);
	SPECULAR = mix(0.22 - 0.10 * fos, 0.36, rimw);
	ROUGHNESS = mix(ROUGHNESS, 0.38, rimw);
	RIM = mix(0.065, 0.0, costura_c);
	RIM_TINT = 0.7;
}
