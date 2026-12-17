// Pelo de la elfa en tiras (Godot 4.7, Compatibility). Adaptado de ref_elf_hair.gdshader:
// misma luz por las dos caras, brillo anisótropo a lo largo del mechón, brisa en las puntas y cobertura que no se pierde de lejos.
// UV  = atlas hair_atlas.png (8 columnas).  UV2.x = 0 raíz → 1 punta,  UV2.y = número al azar por mechón.
// Vale para el objeto «pelo», «trenzas» y «borla» del hair.glb (el cuero cabelludo usa hair_scalp.gdshader).
shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;   // sin alpha-to-coverage: con MSAA bajo el borde de la tira salía en escalones

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 tint : source_color = vec3(0.63, 0.605, 0.575);        // rubio ceniza
uniform vec3 root_tint : source_color = vec3(0.435, 0.397, 0.361);   // raíz algo más oscura (sombra del cuero)
uniform float root_len : hint_range(0.0, 0.5) = 0.277;             // hasta dónde llega el oscurecimiento (fracción del largo)
uniform float tone_var : hint_range(0.0, 0.4) = 0.10;             // cada mechón, un tono algo distinto
uniform float cut : hint_range(0.2, 1.0) = 1.0;                   // largo del pelo: 1 entero, menos = más corto
uniform float sheen : hint_range(0.0, 1.0) = 0.16;
uniform float sheen_sharp : hint_range(4.0, 120.0) = 40.0;
uniform float breeze : hint_range(0.0, 0.05) = 0.0;            // metros en las puntas
uniform vec3 wind = vec3(0.5, 0.0, -1.0);                         // en el espacio del modelo

varying vec3 strand;
varying vec3 v_pos;
uniform mat4 skin_d = mat4(1.0);
uniform vec3 inertia = vec3(0.0);      // desplazamiento por inercia del pelo (espacio del modelo), lo calcula cara.gd con un muelle
uniform float onda : hint_range(0.0, 0.08) = 0.0065;           // amplitud de las ondas del pelo suelto (metros)
uniform float onda_freq : hint_range(2.0, 60.0) = 22.0;     // ondas a lo largo del mechón
uniform float push_cuerpo : hint_range(0.0, 0.05) = 0.014;      // metros que se separa el pelo del cuerpo (por debajo del cuello)
uniform float borde_cara : hint_range(0.0, 1.0) = 0.85;      // 0 = sin suavizar el pelo junto a la cara }

uniform sampler2D hair_envelope : filter_linear, repeat_disable;
uniform mat4 hair_chest = mat4(1.0);
uniform mat4 hair_hip = mat4(1.0);
uniform bool fitted_hair = false;
uniform float hair_clearance=0.;
vec3 avoid_cloth(vec3 vertex, mat4 pose, float facing) {
 vec3 rest=(inverse(pose)*vec4(vertex,1.0)).xyz;
 vec2 uv=vec2((rest.x+.282)/.564,(rest.y+1.04)/.935);
 vec3 r=textureLod(hair_envelope,clamp(uv,vec2(0.),vec2(1.)),0.0).rgb;
 float near_body=smoothstep(.56,.98,r.b);
 if (uv.x<0. || uv.x>1. || uv.y<0. || uv.y>1. || near_body<.001) return vec3(0.);
 float surface=(facing>0.0?r.r:r.g)*.70-.32;
 float depth=facing*(surface-rest.z)+.021;
 float shift=clamp(depth,0.,.118)*near_body;
 return (pose*vec4(0.,0.,shift*facing,0.)).xyz;
}
void vertex() {
	v_pos = (inverse(skin_d) * vec4(VERTEX, 1.0)).xyz;
	// ondas largas por mechón (todas las tiras de un mechón comparten UV2.y): el pelo suelto cae ondulado, no como tablas rectas. Las trenzas (columna 7 del atlas) no.
	if (UV.x < 0.86) {
		float f_on = smoothstep(0.06, 0.34, UV2.x) * onda;
		float ph_on = UV2.x * onda_freq + v_pos.x * 22.0 + UV2.y * 1.3;      // fase casi común: los mechones vecinos ondulan juntos y no se rompen entre sí
		VERTEX.x += sin(ph_on) * f_on;
		VERTEX.z += cos(ph_on * 0.83 + 1.7) * f_on * 0.55;
		VERTEX.y += sin(ph_on * 0.5) * f_on * 0.10;
	}
	// el pelo por debajo del cuello se separa del cuerpo (hacia fuera desde el eje de la cabeza) para no atravesar el vestido
	{
		float debajo = smoothstep(-0.015, -0.11, v_pos.y);
		vec2 r = v_pos.xz; float l = max(length(r), 0.03);
		vec3 empuje = vec3(r.x / l, 0.0, r.y / l) * push_cuerpo * debajo;
		VERTEX += (skin_d * vec4(empuje, 0.0)).xyz;
	}
	{
		float caida = smoothstep(0.0, 0.55, -v_pos.y);      // la inercia crece con la distancia bajo la cabeza
		float tira = UV2.x * UV2.x;
		float posterior = (1.0-smoothstep(-.066,-.035,v_pos.z))*smoothstep(.04,.24,-v_pos.y);
		float rig = ((UV.x < 0.86) ? 1.0 : 0.0) * mix(1.0,.23,posterior);      // las trenzas se mueven menos
		VERTEX += inertia * (0.37 * tira + 0.89 * caida) * rig * (0.9 + 0.2 * sin(UV2.y * 6.2831));
	}
	float flex = UV2.x * UV2.x * mix(1.0,.18,(1.0-smoothstep(-.060,-.035,v_pos.z))*smoothstep(.04,.23,-v_pos.y));          // 0 en la raíz, 1 en las puntas
	float ph = UV2.y * 6.2831;           // cada mechón a su ritmo
	float gust = 0.6 + 0.4 * sin(TIME * 0.9 + VERTEX.x * 4.0) * sin(TIME * 0.41 + 1.3);
	vec3 w = normalize(wind);
	VERTEX += w * breeze * flex * gust * (0.55 + 0.45 * sin(TIME * 2.4 + ph + VERTEX.y * 8.0));
	VERTEX += cross(w, vec3(0.0, 1.0, 0.0)) * breeze * 0.7 * flex * sin(TIME * 3.3 + ph * 1.7 + VERTEX.y * 15.0);
	if (fitted_hair && hair_clearance>.001 && UV.x < .86 && v_pos.y < -.125) {
		float side = v_pos.z > -.023 ? 1.0 : -1.0;
		float weight=smoothstep(.385,.69,-v_pos.y);
		float settle=smoothstep(.150,.285,-v_pos.y);
		vec3 upper=avoid_cloth(VERTEX,hair_chest,side);
		vec3 lower=avoid_cloth(VERTEX,hair_hip,side);
		float core=smoothstep(.38,.60,-v_pos.y)*(1.0-smoothstep(.73,.92,-v_pos.y));
		vec3 both=mix(upper,lower,weight);
		vec3 full=length(upper)>length(lower)?upper:lower;
		VERTEX+=mix(both,full,core*.74)*settle*hair_clearance;
	}

}

void fragment() {
	vec4 c = texture(albedo_tex, UV);
	vec2 px = UV * vec2(textureSize(albedo_tex, 0));
	float mip = 0.5 * log2(max(max(dot(dFdx(px), dFdx(px)), dot(dFdy(px), dFdy(px))), 1.0));
	vec3 col = mix(root_tint, tint, smoothstep(0.0, root_len, UV2.x));
	float libre = smoothstep(0.05, 0.40, UV2.x);      // en la raíz todos los mechones comparten tono: si no, al solaparse sobre el cráneo forman un mosaico de bloques
	col *= 1.0 + (fract(UV2.y * 7.31) - 0.5) * 2.0 * tone_var * libre;
	// solo la coronilla: la raíz oscura se leía como un casquete gris. El resto del pelo no cambia.
	float coronilla = smoothstep(0.05, 0.095, v_pos.y) * (1.0 - smoothstep(0.07, 0.16, abs(v_pos.x)));      // toda la coronilla y la nuca alta, no solo la raya
	col = mix(col, tint, coronilla * (1.0 - smoothstep(0.0, root_len * 2.2, UV2.x)) * 0.30);
	float lum = dot(c.rgb, vec3(0.333));
	vec3 crgb = c.rgb;      // la textura de hebras se conserva también en la coronilla
	ALBEDO = crgb * col * mix(1.0, COLOR.r, libre);      // COLOR.r = sombra por capa (pelo_nuevo.gd): las capas de dentro más oscuras separan los mechones
	// el interior de la tira sigue opaco; el filo toma un mip ancho y un dither, para no cortar en rectángulo
	float a_soft = texture(albedo_tex, UV, 1.25).a;
	float edge = mix(c.a, a_soft, 0.62) * (1.0 + mip * 0.06);
	ALPHA = smoothstep(0.022, 0.94, edge);
	if (UV.x < 0.86) { ALPHA *= mix(smoothstep(0.0, 0.23, UV2.x), 1.0, COLOR.a); }      // COLOR.a = 0: raíz transparente, nacimiento suave (pelo_nuevo.gd)
	if (UV.x < 0.86) { float fx = fract(UV.x * 8.0); ALPHA *= smoothstep(0.02, 0.22, fx) * smoothstep(0.985, 0.78, fx); }      // los lados de la cinta se funden: sin bordes rectos duros entre mechones
	float n = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453);
	float parcial = clamp(ALPHA * (1.0 - ALPHA) * 4.0, 0.0, 1.0);
	ALPHA = clamp(ALPHA + (n - 0.5) * .046 * parcial, 0.0, 1.0);
	// Preserve the card's continuous geometry, with a soft cut only inside
	// the facial window. The upper forehead, temples and individual wisps remain.
	float face_win = smoothstep(.038,.054,v_pos.z)
		* (1.0-smoothstep(.057,.075,abs(v_pos.x)))
		* smoothstep(-.139,-.103,v_pos.y)
		* (1.0-smoothstep(.053,.070,v_pos.y));
	if (UV.x < .86) { ALPHA *= 1.0-face_win; }
	ALPHA_SCISSOR_THRESHOLD = 0.032;
	// solo el flequillo delantero (z alto), no la coronilla: algunos mechones de raíz se quedan cortos
	float fa = smoothstep(0.048, 0.072, v_pos.z) * smoothstep(0.035, 0.07, v_pos.y) * (1.0 - smoothstep(0.035, 0.09, abs(v_pos.x)));
	float raiz = 1.0 - smoothstep(0.02, 0.20, UV2.x);
	float queda = smoothstep(0.25, 0.72, fract(sin(UV2.y * 91.7) * 43758.5));
	ALPHA *= 1.0 - borde_cara * fa * raiz * queda * 0.8;
	if (cut < 1.0) {
		ALPHA *= 1.0 - smoothstep(cut - 0.08, cut, UV2.x);
		if (UV2.x > cut) { discard; }
	}
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;                // las normales son «de la cabeza»: no se giran por detrás
	}
	ROUGHNESS = 0.55;
	SPECULAR = 0.1;
	strand = BINORMAL;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float wrap = clamp((nl + 0.6) / 1.6, 0.0, 1.0);      // la luz se cuela entre los pelos
	// sombras del sol suavizadas: entre tiras salen rayas duras
	float att = LIGHT_IS_DIRECTIONAL ? mix(0.55, 1.0, ATTENUATION) : ATTENUATION;
	DIFFUSE_LIGHT += LIGHT_COLOR * att * wrap / PI;
	// brillo anisótropo: banda ancha y tenue, perpendicular al mechón (la tangente es el BINORMAL de la cinta)
	vec3 t = normalize(strand + NORMAL * 0.12);
	float th = dot(t, normalize(LIGHT + VIEW));
	float band = pow(max(1.0 - th * th, 0.0), sheen_sharp);
	SPECULAR_LIGHT += LIGHT_COLOR * att * band * sheen * clamp(nl + 0.35, 0.0, 1.0) / PI;
}
