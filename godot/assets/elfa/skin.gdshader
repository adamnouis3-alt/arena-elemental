// Piel de la elfa en el visor: pintura × color de los vértices (dentro de los labios), normal map y arrugas que no mueven malla
// (como elf_face_skin.gdshader del elfo): R = surcos del entrecejo (ceño), G = líneas de la frente (cejas arriba), en assets/arrugas_2048.png.
shader_type spatial;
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
	ALBEDO = c * (1.0 - 0.05 * wr.r * frown - 0.03 * wr.g * raised);
	if (use_normal) NORMAL_MAP = texture(normal_tex, UV).rgb;
	if (dbg == 1) { EMISSION = c; ALBEDO = vec3(0.0); }
	if (dbg == 2) { EMISSION = COLOR.rgb; ALBEDO = vec3(0.0); }
	ROUGHNESS = 0.55; RIM = 0.08; RIM_TINT = 0.7;
}
