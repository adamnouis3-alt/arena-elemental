shader_type spatial;
render_mode cull_disabled;
void fragment() {
	ALBEDO = mix(vec3(0.07, 0.055, 0.045), vec3(0.30, 0.26, 0.22), UV.y);
	ROUGHNESS = 0.7;
}
