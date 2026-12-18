// Suelo pisado alrededor de La Puerta (valley_portal.gd): tierra con hojarasca que se funde con la pradera.
shader_type spatial;
render_mode depth_draw_never, shadows_disabled;
uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 center = vec2(0.);
uniform float radius = 7.0;
varying vec3 wp;

float h21(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p){
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p){ return vn(p) * .5 + vn(p * 2.03 + 7.1) * .3 + vn(p * 4.1 + 3.3) * .2; }

void vertex(){ wp = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz; }

void fragment(){
	vec2 uv = wp.xz * .32;
	vec3 c = texture(alb, uv).rgb;
	NORMAL_MAP = texture(nrm, uv).xyz;
	NORMAL_MAP_DEPTH = 1.2;
	float d = length(wp.xz - center) / radius;
	float ragged = fbm((wp.xz - center) * .7) * .35;
	float a = 1. - smoothstep(.55 - ragged * .5, 1. - ragged * .3, d);
	ALBEDO = c * vec3(.88, .86, .8);
	ROUGHNESS = .95;
	ALPHA = a * .92;
}
