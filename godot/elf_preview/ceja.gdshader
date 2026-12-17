// Pelo de ceja: cintas sueltas. El centro queda opaco para leerse de lejos; el borde se cubre con hash
// (no un corte que las deja en un trazo de lápiz, ni un blend que las funde en un bloque).
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
void fragment() {
	vec3 c = COLOR.rgb;
	float punta = smoothstep(0.40, 1.0, UV.y);
	float across = clamp(1.0 - abs(UV.x - 0.5) * 2.0, 0.0, 1.0);
	ALBEDO = mix(c * 0.70, c * vec3(1.14, 1.05, 0.96), punta);
	float a = smoothstep(0.0, 0.42, across);
	a *= mix(1.0, 0.20, punta);
	a *= clamp(COLOR.a, 0.30, 1.0);
	float ign = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (a < ign) discard;
	ALPHA = 1.0;
	ROUGHNESS = 0.62;
	SPECULAR = 0.16;
}
