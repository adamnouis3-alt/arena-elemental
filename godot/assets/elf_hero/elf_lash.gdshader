// Pelos y cantos de la cara: pestañas, cejas y el borde húmedo del párpado.
// UV2 = cuánto baja y avanza cada punto al cerrar el ojo. UV.x = en las pestañas, altura sobre su raíz (al cerrar se
// doblan hacia abajo). UV.y va de la raíz (0) a la punta (1).
shader_type spatial;
render_mode cull_disabled;

uniform float blink;
uniform bool vertex_tone = false;
uniform vec3 root_col : source_color = vec3(0.10, 0.06, 0.05);
uniform vec3 tip_col : source_color = vec3(0.24, 0.15, 0.11);

void vertex() {
	// las cejas se mueven con sus propias formas (elf_face.gd _brow_move): UV2 = 0 y UV.x no les afecta aquí
	VERTEX.y -= blink * (UV2.x + max(UV.x, 0.0) * 1.7) * step(0.0001, UV2.x + abs(UV2.y));
	VERTEX.z += blink * UV2.y;
}

void fragment() {
	ALBEDO = vertex_tone ? pow(COLOR.rgb, vec3(2.2)) : mix(root_col, tip_col, UV.y);
	ROUGHNESS = 0.7;
	SPECULAR = 0.15;
}
