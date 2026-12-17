// Pestañas como pelos sueltos: cinta fina que se afila hacia la punta (UV.y: 0 raíz, 1 punta). Marrón oscuro suave, punta que se desvanece.
shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_opaque;
uniform vec3 col : source_color = vec3(0.065, 0.048, 0.040);
uniform float cierre = 0.0;   // en 0 no cambia el ojo abierto; al cerrar la raíz se lee y el flequillo se oscurece
void fragment() {
	vec3 punta = vec3(0.17, 0.125, 0.095);
	ALBEDO = mix(col, punta, smoothstep(0.35, 1.0, UV.y));
	float borde = 1.0 - pow(abs(UV.x - 0.5) * 2.0, 3.0);
	float raiz = 0.25 + 0.75 * smoothstep(0.0, 0.22, UV.y);
	raiz = mix(raiz, 0.92, smoothstep(0.45, 1.0, cierre));
	ALPHA = clamp((1.0 - smoothstep(0.62, 1.0, UV.y) * 0.85) * (0.55 + 0.45 * borde), 0.0, 1.0) * 0.97 * raiz;
	float k = smoothstep(0.35, 0.95, cierre);
	ALBEDO = mix(ALBEDO, vec3(0.045, 0.030, 0.024), k * 0.72);
	ALPHA = clamp(ALPHA * mix(1.0, 1.40, k), 0.0, 1.0);
	ROUGHNESS = 0.5; SPECULAR = 0.25;
}
