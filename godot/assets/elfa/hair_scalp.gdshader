// Cuero cabelludo de la elfa: capa pegada al cráneo (0,7 mm) con el color del pelo, que se desvanece en el nacimiento.
// El alfa va en el color de vértice (COLOR.a): 1 dentro, 0 en el borde del nacimiento.
shader_type spatial;
render_mode cull_back, blend_mix, depth_draw_opaque;

uniform vec3 tint : source_color = vec3(0.44, 0.40, 0.35);   // raíz oscura: tapa los huecos entre tiras
uniform float roughness : hint_range(0.0, 1.0) = 0.65;

void fragment() {
	ALBEDO = tint;
	EMISSION = tint * 0.05;                                   // que no se vea negro bajo las tiras (sombras)
	ALPHA = COLOR.a;
	ROUGHNESS = roughness;
	SPECULAR = 0.1;
}
