// Pelitos de bebé del nacimiento: cinta fina. El centro se queda opaco y la punta se apaga con hash,
// para que no dependan de un blend que el pelo de encima se come.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
void fragment() {
	float borde = pow(clamp(1.0 - abs(UV.x - 0.5) * 2.0, 0.0, 1.0), 1.15);
	float raiz = smoothstep(0.0, 0.06, UV.y);
	float punta = 1.0 - smoothstep(0.28, 1.0, UV.y);
	float a = borde * raiz * punta * clamp(COLOR.a, 0.0, 1.0);
	ALBEDO = COLOR.rgb;
	float ign = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (a < ign) discard;
	ALPHA = 1.0;
	ROUGHNESS = 0.64;
	SPECULAR = 0.08;
}
