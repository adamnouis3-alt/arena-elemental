shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;

varying vec3 fiber_dir;
uniform vec3 silver_root : source_color = vec3(.45,.412,.376);
uniform vec3 silver_mid : source_color = vec3(.65,.622,.585);
uniform vec3 silver_tip : source_color = vec3(.755,.727,.689);
float rnd(float n) { return fract(sin(n * 97.31 + 55.17) * 41375.7); }

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float phase = u*510.0 + 1.65*sin(4.0*v+13.0*u) + 0.52*sin(17.0*v+44.0*u);
	float fine = sin(6.283185*phase)*clamp(1.0-fwidth(phase)*0.54,0.0,1.0);
	float channel = sin(6.283185*(u*46.0+.19*sin(v*8.0+u*21.0)));
	float cluster = mix(rnd(floor(phase)),rnd(floor(phase)+1.0),smoothstep(.16,.84,fract(phase)));
	float grad = smoothstep(0.018,0.36,v);
	vec3 silver = mix(silver_root,silver_mid,grad);
	silver = mix(silver,silver_tip,smoothstep(.22,.74,v)*.38);
	float exposed_part = (1.0-smoothstep(.0012,.0123, v+.0016*sin(u*203.0))) * (1.0-smoothstep(.64,.87,u));
	vec3 scalp_tone = vec3(.55,.447,.386);
	ALBEDO = mix(silver*(.97 + .038*channel + .056*fine + .036*(cluster-.50)),scalp_tone,exposed_part*.81);
	// A soft irregular perimeter, stable in screen space without alpha dither.
	float edge_sweep = .00165*sin(v*76.0)+.00092*sin(v*173.0+u*29.0);
	float front = smoothstep(-.003,.022,u+edge_sweep);
	float temple = 1.0-smoothstep(.902,.998,v+.007*sin(u*74.0));
	float nape = 1.0-smoothstep(.955,1.002,u);
	ALPHA = front * temple * nape;
	ALPHA_SCISSOR_THRESHOLD = .009;
	ROUGHNESS = .59;
	SPECULAR = .135;
	if (!FRONT_FACING) NORMAL = -NORMAL;
	fiber_dir = BINORMAL;
}
void light() {
	float nl = clamp(dot(NORMAL,LIGHT)*.80+.20,0.0,1.0);
	vec3 T = normalize(fiber_dir);
	vec3 H = normalize(LIGHT + VIEW);
	float streak = pow(max(1.0-pow(dot(T,H),2.0),0.0),32.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (nl+.08) / PI;
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * streak * .14 * nl / PI;
}
