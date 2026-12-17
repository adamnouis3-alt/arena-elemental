shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque;
// carúncula: bultito rosa. Al cerrar (cierre 0.5→0.7) se apaga para que no asome rosa en la costura.
uniform float cierre = 0.0;
void fragment() {
	float fade = 1.0 - smoothstep(0.22, 0.48, cierre);   // a media apertura ya no asoma el punto rosa; el ojo cerrado no cambia
	if (fade < 0.02) discard;
	float f = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 1.5);
	vec3 centro = vec3(0.78, 0.58, 0.54);
	vec3 borde = vec3(0.70, 0.54, 0.50);
	ALBEDO = mix(centro, borde, clamp(f * 1.1, 0.0, 1.0));
	ALPHA = fade * 0.45;
	ROUGHNESS = 0.62; SPECULAR = 0.2;
}
