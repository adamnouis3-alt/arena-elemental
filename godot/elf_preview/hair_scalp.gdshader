// Cuero cabelludo de la elfa: capa pegada al cráneo (0,7 mm) con el color del pelo, que se desvanece en el nacimiento.
// El alfa va en el color de vértice (COLOR.a): 1 dentro, 0 en el borde del nacimiento.
shader_type spatial;
render_mode cull_back, blend_mix, depth_draw_opaque;
uniform float character_night = 0.0;

uniform vec3 tint : source_color = vec3(0.66, 0.62, 0.56);   // el mismo rubio ceniza que el pelo
uniform vec3 piel : source_color = vec3(0.84, 0.70, 0.64);   // frente, el borde se funde con la piel
uniform float roughness : hint_range(0.0, 1.0) = 0.72;
uniform mat4 skin_d = mat4(1.0);
varying vec3 mp;

void vertex() {
	mp = (inverse(skin_d) * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float va = COLOR.a;
	float fio = sin(mp.x * 1125.0 + 0.85 * sin(mp.x * 381.0 + mp.y * 140.0));
	float front = smoothstep(0.045,0.082,mp.z);
	float a = smoothstep(0.045 + 0.043 * fio * front, 0.62, va);      // el borde se funde despacio con la frente: sin parche liso
	// el color del pelo se queda en la coronilla; solo el borde del nacimiento (alfa de vértice) pasa a piel
	float borde = 1.0 - smoothstep(0.18, 0.82, va);
	vec3 col = tint * mix(1.0, 0.92, borde);      // sin color de piel plano: ese parche rosa liso era el «borde roto» de la frente
	float fibra = fract(sin(dot(mp.xz * 48.0, vec2(127.1, 311.7))) * 43758.5);
	// hebras peinadas desde la raya hacia atrás y los lados: rayas finas claras/oscuras en vez de un tono plano
	float ang = atan(mp.x, mp.z + 0.02);
	float hebra = 0.5 + 0.5 * sin(ang * 150.0 + sin(mp.y * 40.0) * 1.5) * (0.6 + 0.4 * sin(ang * 53.0 + 1.3));
	col *= mix(0.88, 1.06, hebra) * (0.97 + 0.04 * fibra);
	// raya fina en el centro, no un hueco ancho de piel
	float raya = (1.0 - smoothstep(0.0010, 0.0035, abs(mp.x))) * smoothstep(0.08, 0.115, mp.y);
	a *= 1.0 - raya * 0.82;
	float n = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453);
	float parcial = clamp(a * (1.0 - a) * 4.0, 0.0, 1.0);
	a = clamp(a + (n - 0.5) * 0.45 * parcial, 0.0, 1.0);
	float sien = smoothstep(.058,.091,abs(mp.x)) * (1.0-smoothstep(.055,.080,mp.y)) * smoothstep(.012,.061,mp.z);
	col = mix(col, piel, sien*borde*.49);
	a *= 1.0-0.31*sien*borde;
	ALBEDO = col;
	EMISSION = tint * 0.035 * a * mix(1.0,.24,character_night);
	ALPHA = a;
	ROUGHNESS = roughness;
	SPECULAR = 0.06;
}
