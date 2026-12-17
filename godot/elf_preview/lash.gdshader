shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
uniform float wid = 0.00030;   // m: ancho de cada pestaña (las tiras del modelo miden ~0,1 mm y se veían como agujas)
void vertex() {
	vec3 right = normalize((inverse(MODEL_MATRIX) * vec4(INV_VIEW_MATRIX[0].xyz, 0.0)).xyz);
	VERTEX += right * (UV.x - 0.5) * wid * (1.0 - 0.75 * UV.y);      // se afinan hacia la punta
}
void fragment() {
	ALBEDO = mix(vec3(0.085, 0.065, 0.055), vec3(0.20, 0.16, 0.13), UV.y);
	ALPHA = clamp(1.0 - 0.8 * smoothstep(0.55, 1.0, UV.y), 0.0, 1.0);      // punta suave
	ROUGHNESS = 0.7;
}
