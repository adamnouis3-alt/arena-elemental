// Pestañas con textura (cinta a lo largo del borde del párpado). Textura derivada de eyelashes02.png de MakeHuman (CC0).
shader_type spatial;
render_mode cull_disabled, depth_draw_never;
uniform sampler2D tex : filter_linear_mipmap, repeat_disable;
uniform vec3 col : source_color = vec3(0.07, 0.055, 0.045);
void fragment() {
	float a = texture(tex, UV).a;
	ALBEDO = col * mix(0.7, 1.0, smoothstep(0.0, 0.6, abs(UV.y - 0.5) * 2.0));
	ALPHA = clamp(a * 0.95, 0.0, 1.0);
	ROUGHNESS = 0.6;
	SPECULAR = 0.2;
}
