shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, unshaded;
// pliegue del párpado superior: línea suave y cálida con sombra difusa debajo (entre el pliegue y las pestañas)
// costura=1: la misma línea, pero es el encuentro de los párpados al cerrar (piel un poco más oscura, invisible con el ojo abierto)
uniform float cierre = 0.0;
uniform float costura = 0.0;
void fragment() {
	float across = UV.y;      // 0 = arriba (hacia la ceja), 1 = abajo (hacia el párpado)
	float along = UV.x;       // 0 = lagrimal, 1 = exterior
	if (costura > 0.5) {
		float banda = exp(-pow((across - 0.46) / 0.32, 2.0));
		float fin_c = smoothstep(0.0, 0.14, along) * (1.0 - smoothstep(0.86, 1.0, along));
		ALBEDO = vec3(0.50, 0.36, 0.32);
		ALPHA = clamp(banda * fin_c * smoothstep(0.42, 0.88, cierre) * 0.50, 0.0, 1.0);
	} else {
		float linea = exp(-pow((across - 0.30) / 0.20, 2.0));      // más ancha y difusa
		float sombra = smoothstep(0.30, 0.60, across) * (1.0 - smoothstep(0.80, 1.0, across));
		float fin = smoothstep(0.0, 0.18, along) * (1.0 - smoothstep(0.80, 1.0, along));
		ALBEDO = vec3(0.72, 0.62, 0.59);      // pliegue: un poco mas oscuro y calido que la piel
		ALPHA = clamp((linea * 0.50 + sombra * 0.16) * fin, 0.0, 1.0);
	}
}
