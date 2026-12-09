// Jirones del jinete: tiras deshilachadas, casi negras, más oscuras en las puntas.
shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;
uniform sampler2D strips : source_color, filter_linear_mipmap_anisotropic;
uniform float sway = 0.030;
uniform float dissolve = 0.0;
uniform float lift = 1.0;
uniform vec3 tint = vec3(1.0);
uniform vec4 flash : source_color = vec4(0.0, 0.0, 0.0, 1.0); // destello al recibir un golpe
#include "rider_common.gdshaderinc"
void fragment() {
	if (gone(mp, dissolve)) discard;
	EMISSION = flash.rgb;
	vec4 s = texture(strips, UV);
	float tip = smoothstep(0.35, 1.0, UV.y);
	ALBEDO = lift * tint * s.r * mix(vec3(0.085, 0.082, 0.080), vec3(0.020, 0.020, 0.022), tip);
	ALPHA = s.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ROUGHNESS = 0.95;
	SPECULAR = 0.05;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
