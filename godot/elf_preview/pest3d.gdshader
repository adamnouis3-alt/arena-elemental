// Pestañas 3D: siguen al párpado. COLOR.a = 1 en las de arriba (bajan con el párpado superior), 0.4 en las de abajo (no se mueven).
shader_type spatial;
render_mode cull_disabled;
uniform float drop = 0.0;   // m que baja el párpado superior
void vertex() {
	if (COLOR.a > 0.9) {
		VERTEX.y -= drop;
		VERTEX.z -= drop * 0.25;   // al bajar el párpado se curva hacia dentro
	}
}
void fragment() {
	vec3 c = COLOR.rgb;
	ALBEDO = mix(c * 0.55, c, smoothstep(0.0, 1.0, UV.y));
	ROUGHNESS = 0.55;
	SPECULAR = 0.35;
}
