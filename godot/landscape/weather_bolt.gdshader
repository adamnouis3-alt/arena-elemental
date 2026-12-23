// Rayo: tira que siempre mira a la cámara, con el canal blanco y el halo azulado alrededor.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float power = 1.;
varying float w;
varying float gain;
void vertex() {
	vec3 a = VERTEX, dir = NORMAL;
	vec3 v = normalize(CAMERA_POSITION_WORLD - a);
	w = UV.y; // grosor de esta rama
	float dist = distance(CAMERA_POSITION_WORLD, a);
	VERTEX = a + normalize(cross(dir, v) + 1e-5) * (UV.x - .5) * max(w * 7., dist * .017); // el canal nunca baja de píxel y medio: si no, sale a trozos
	gain = clamp(w * 7. / max(w * 7., dist * .017), .22, 1.);
}
void fragment() {
	float x = abs(UV.x - .5) * 2.;
	float core = smoothstep(.13, .03, x);
	float halo = exp(-x * x * 9.) * (1. - x);
	ALBEDO = vec3(1., .98, 1.) * core * 5. + vec3(.35, .48, 1.) * halo * 1.3;
	ALPHA = clamp(power, 0., 1.) * gain;
}
