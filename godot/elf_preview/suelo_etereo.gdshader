shader_type spatial;
render_mode unshaded, cull_disabled;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }
void fragment() {
	vec2 x = wp.xz;
	float mist = exp(-dot((x + vec2(.37,.84))*vec2(.52,.46),(x + vec2(.37,.84))*vec2(.52,.46)));
	float shadow = exp(-dot((x+vec2(.05,.42))*vec2(1.48,1.18),(x+vec2(.05,.42))*vec2(1.48,1.18)));
	vec3 haze = vec3(.024,.034,.054) + vec3(.066,.081,.090)*mist;
	ALBEDO = haze * (1.0 - 0.42*shadow);
}
