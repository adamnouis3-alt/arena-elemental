shader_type spatial;
// Superficie vista desde abajo: techo de agua ondulado con la «ventana de Snell» (arriba, claro y
// con el cielo apagado; hacia el horizonte, espejo oscuro del fondo). Solo se dibuja con la cámara sumergida.
render_mode unshaded, cull_disabled, depth_draw_always, shadows_disabled, fog_disabled;
uniform vec3 deep_col : source_color = vec3(.03, .20, .24);
uniform vec3 window_col : source_color = vec3(.42, .78, .82);
uniform float t = 0.;

float h21(vec2 p){ vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float vnoise(vec2 p){
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3. - 2. * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
void fragment(){
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.)).xyz;
	vec3 dir = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.)).xyz); // de la cámara a la superficie (hacia arriba)
	vec2 p = wp.xz;
	// ondas: dos capas que se cruzan; su pendiente desvía el rayo y mueve la ventana
	float a = vnoise(p * .55 + vec2(t * .35, t * .2)) + .5 * vnoise(p * 1.4 - vec2(t * .5, -t * .3));
	float b = vnoise(p * .55 + vec2(t * .35 + .3, t * .2)) + .5 * vnoise(p * 1.4 - vec2(t * .5 - .3, -t * .3));
	float rip = (a - b) * .9;
	float up = clamp(dir.y, 0., 1.); // 1 = mirando recto hacia arriba
	float win = smoothstep(.62 + rip * .05, .80 + rip * .05, up); // ventana de Snell (~48° del cenit)
	// cáusticas de la luz: crestas brillantes que se mueven
	float c1 = abs(vnoise(p * 1.1 + vec2(t * .4, -t * .25)) - vnoise(p * 1.1 + vec2(-t * .3, t * .35) + 7.));
	float caus = pow(1. - clamp(c1 * 2.4, 0., 1.), 5.);
	vec3 col = mix(deep_col, window_col, win);
	col += vec3(.55, .9, .85) * caus * (.25 + .75 * win);
	// el borde de la ventana brilla (refracción) y fuera de ella solo refleja el fondo: oscuro y plano
	col += vec3(.2, .45, .45) * smoothstep(.0, .12, win) * (1. - smoothstep(.12, .5, win));
	// lejos, el techo se funde con la niebla del agua
	float far_k = smoothstep(14., 70., length(VERTEX));
	col = mix(col, deep_col * .55, far_k);
	ALBEDO = col;
}
