shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, unshaded;
// línea de agua: banda húmeda, poco saturada, que se funde con la piel. Al cerrar (cierre 0.5→0.7) se apaga: si no, queda una costura rosa.
uniform float cierre = 0.0;
void fragment() {
	float across = UV.y;      // 0 = lado de la piel, 1 = lado del globo
	float along = UV.x;       // 0 = lagrimal, 1 = esquina exterior
	vec3 piel = vec3(0.80, 0.68, 0.64);
	vec3 humedo = vec3(0.72, 0.58, 0.55);
	ALBEDO = mix(piel, humedo, smoothstep(0.25, 0.8, across));
	float a = smoothstep(0.0, 0.55, across) * (1.0 - smoothstep(0.50, 1.0, across));
	a *= smoothstep(0.0, 0.25, along) * (1.0 - smoothstep(0.75, 1.0, along));
	float fade = 1.0 - smoothstep(0.32, 0.58, cierre);   // en reposo igual; a media apertura ya no queda la costura rosa
	if (fade < 0.02) discard;
	ALPHA = clamp(a * 0.52 * fade, 0.0, 1.0);
	ALBEDO += vec3(1.0, 0.96, 0.93) * smoothstep(0.30, 0.0, abs(across - 0.55)) * 0.05;
}
