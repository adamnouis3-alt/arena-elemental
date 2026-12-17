// Labio por dentro: sale del color del labio (la misma textura, en el borde) y pasa a la mucosa húmeda y oscura.
// UV2.x: 0 en el borde de fuera, 1 al fondo.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 wet_col : source_color = vec3(0.54, 0.24, 0.26);
uniform vec3 deep_col : source_color = vec3(0.24, 0.08, 0.09);

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	vec3 lip = texture(albedo_tex, UV).rgb * tint;
	ALBEDO = mix(mix(lip, wet_col, smoothstep(-0.35, 0.5, UV2.x)), deep_col, smoothstep(0.5, 1.0, UV2.x));
	ROUGHNESS = mix(0.6, 0.28, smoothstep(0.1, 0.5, UV2.x));
	SPECULAR = mix(0.08, 0.35, smoothstep(0.1, 0.5, UV2.x));
}
