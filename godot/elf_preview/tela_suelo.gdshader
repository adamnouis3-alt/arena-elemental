shader_type spatial;
render_mode world_vertex_coords, cull_disabled, depth_prepass_alpha;
uniform float character_night = 0.0;

uniform sampler2D silk : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D leaf_glow : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 leaf_light : source_color = vec3(.52,.86,.40);
uniform float hem_y = 0.008;
varying float floor_contact;

#include "res://elf_preview/contacto_piernas.gdshaderinc"
void vertex() {
	VERTEX = settle_on_bed(guard_skirt(VERTEX));
	floor_contact = fit_sleep ? 0. : 1.0 - smoothstep(hem_y, hem_y + 0.031, VERTEX.y);
	VERTEX.y = max(VERTEX.y, hem_y);
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), floor_contact * 0.83));
}
void fragment(){
 vec4 c=texture(silk,UV);
 vec3 m=texture(orm,UV).rgb;
 float v=UV.y;
 float side_dist=min(abs(fract(UV.x)-.25),abs(fract(UV.x)-.75));
 float open_shoulder=(1.0-smoothstep(.035,.076,v))*(1.0-smoothstep(.039,.086,side_dist));
 float leaf_mask=texture(leaf_glow, UV).r;
 ALBEDO=c.rgb;
 ALPHA=c.a*(1.0-.94*open_shoulder);
 METALLIC=m.b;
 ROUGHNESS=m.g;
 SPECULAR=mix(.24,.56,smoothstep(.04,.40,leaf_mask));
 EMISSION=leaf_light*leaf_mask*.86*mix(1.0,.14,character_night);
 NORMAL_MAP=texture(relief_map,UV).rgb;
 NORMAL_MAP_DEPTH=mix(.53,.20,floor_contact);
}
