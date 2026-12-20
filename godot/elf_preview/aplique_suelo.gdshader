shader_type spatial;
render_mode world_vertex_coords, cull_disabled;
uniform float character_night = 0.0;
uniform vec4 metal_tint : source_color = vec4(0.56,0.56,0.48,1);
uniform float sheer_roughness = 0.40;
uniform float metalness = 0.60;
uniform float glow = 0.0;
uniform vec3 leaf_light : source_color = vec3(.53,.87,.41);
uniform float hem_y = 0.011;
#include "res://elf_preview/contacto_piernas.gdshaderinc"
void vertex() {
	VERTEX = settle_on_bed(guard_skirt(VERTEX));
	float contact = fit_sleep ? 0. : 1.0 - smoothstep(hem_y, hem_y + 0.027, VERTEX.y);
	VERTEX.y = max(VERTEX.y, hem_y);
	NORMAL = normalize(mix(NORMAL, vec3(0.0,1.0,0.0),0.83*contact));
}
void fragment() {
	ALBEDO = metal_tint.rgb;
	METALLIC = metalness;
	ROUGHNESS = sheer_roughness;
	SPECULAR = 0.47;
	EMISSION = leaf_light*glow*mix(1.0,.12,character_night)*(.66+.34*pow(1.0-clamp(abs(dot(NORMAL,VIEW)),0.0,1.0),2.0));
}
