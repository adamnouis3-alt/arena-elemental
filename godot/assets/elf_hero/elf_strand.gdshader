// Pelo del elfo hebra a hebra (elf_strands.gd): cada cinta se pone de cara a la cámara, con brillo a lo largo del pelo.
// UV: x = azar de la hebra, y = de la raíz (0) a la punta. UV2: x = medio ancho con signo.
shader_type spatial;
render_mode cull_disabled;

uniform vec3 tint = vec3(0.80, 0.80, 0.84);
uniform float cut = 1.0; // largo: 1 entero, menos = más corto
uniform float breeze = 0.004;

varying vec3 strand;
varying float tone;
varying float v_along;
varying float v_end;

void vertex() {
	float v = UV.y;
	v_end = cut * mix(0.86, 1.04, fract(UV.x * 3.7 + UV.x)); // puntas escalonadas por mechón
	v_along = v;
	tone = fract(UV.x * 7.31);
	vec3 cam = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vec3 side = normalize(cross(TANGENT, cam - VERTEX));
	float thin = (1.0 - 0.85 * smoothstep(v_end - 0.30, v_end, v)) * mix(0.55, 1.0, smoothstep(0.0, 0.05, v));
	VERTEX += side * UV2.x * thin;
	VERTEX.x += breeze * v * v * sin(TIME * 1.7 + UV.x * 6.28 + v * 5.0);
}

void fragment() {
	if (v_along > v_end) {
		discard;
	}
	// raíces y capas de dentro más hondas, puntas algo más claras, y cada hebra su tono
	float shade = mix(0.62, 1.0, smoothstep(0.0, 0.22, v_along)) * mix(1.0, 1.08, smoothstep(0.6, 1.0, v_along));
	ALBEDO = tint * shade * (0.90 + 0.18 * tone); // poca diferencia entre hebras: mechones lisos, no pelusa a rayas
	if (!FRONT_FACING) {
		NORMAL = -NORMAL; // las normales son "de la cabeza": no se giran en las cintas vistas del revés
	}
	ROUGHNESS = 0.5;
	SPECULAR = 0.1;
	strand = TANGENT;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float wrap = clamp((nl + 0.55) / 1.55, 0.0, 1.0);
	float att = LIGHT_IS_DIRECTIONAL ? mix(0.45, 1.0, ATTENUATION) : ATTENUATION;
	DIFFUSE_LIGHT += LIGHT_COLOR * att * wrap / PI * 0.85;
	vec3 h = normalize(LIGHT + VIEW);
	// dos bandas de brillo corridas a lo largo del pelo: una blanca y otra del color del pelo
	vec3 t1 = normalize(strand + NORMAL * (0.10 + 0.14 * (tone - 0.5)));
	vec3 t2 = normalize(strand - NORMAL * (0.16 + 0.20 * (tone - 0.5)));
	float a = pow(max(1.0 - pow(dot(t1, h), 2.0), 0.0), 40.0); // banda ancha y apagada
	float b = pow(max(1.0 - pow(dot(t2, h), 2.0), 0.0), 18.0);
	SPECULAR_LIGHT += LIGHT_COLOR * att * clamp(nl + 0.35, 0.0, 1.0) / PI * (vec3(a * 0.26) + ALBEDO * b * 0.30);
}
