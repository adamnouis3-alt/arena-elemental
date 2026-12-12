shader_type spatial;
render_mode cull_back, depth_draw_never, shadows_disabled;
uniform sampler2D opaque_scene : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D opaque_depth : hint_depth_texture, filter_nearest, repeat_disable;
varying vec3 wp;

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }

float hash21(vec2 p) {
	p = fract(p * vec2(.1031,.11369));
	p += dot(p,p.yx+19.19);
	return fract(p.x*p.y);
}
float noise2(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash21(i),hash21(i+vec2(1,0)),f.x),
	           mix(hash21(i+vec2(0,1)),hash21(i+1.0),f.x),f.y);
}
vec3 world_at(vec2 uv, float raw_depth, mat4 inv_proj, mat4 inv_view) {
	vec4 q = inv_proj * vec4(uv*2.0-1.0,raw_depth,1.0);
	return (inv_view*vec4(q.xyz/max(q.w,.000001),1.0)).xyz;
}
vec2 slope(vec2 p, float t, vec2 k, float speed, float strength) {
	return k * strength * cos(dot(p,k)+speed*t);
}
void fragment() {
	vec2 p = wp.xz;
	float t = TIME;
	vec2 uv = SCREEN_UV;
	float raw = texture(opaque_depth,uv).r;
	vec3 floor0 = world_at(uv,raw,INV_PROJECTION_MATRIX,INV_VIEW_MATRIX);
	float vertical_depth = (raw > .00001) ? clamp(wp.y-floor0.y,0.0,8.0) : 6.0;
	float bank = smoothstep(.015,.78,vertical_depth);
	float far_fade = 1.0-smoothstep(12.0,74.0,length(CAMERA_POSITION_WORLD-wp));
	float riffle = mix(.21,1.0,smoothstep(.23,.77,noise2(p*vec2(.17,.61)+vec2(t*.08,0))));
	vec2 weave = vec2(noise2(p*.33),noise2(p*.32+vec2(18.9,1.3)))-.5;
	vec2 q = p+weave*.65;
	vec2 swell = slope(q,t,vec2(.76,3.8),1.05,.009)
	          + slope(q,t,vec2(-1.33,2.1),-.71,.010)
	          + slope(q,t,vec2(2.24,2.91),.81,.007);
	vec2 wave = swell + riffle * far_fade *
		(slope(p,t,vec2(3.1,-8.4),1.7,.0034)+slope(p,t,vec2(.7,12.1),-2.35,.0021));
	wave *= mix(.20,1.0,bank);
	vec3 normal_world = normalize(vec3(-wave.x,1.0,-wave.y));
	NORMAL = normalize((VIEW_MATRIX*vec4(normal_world,0.0)).xyz);

	// Sample real opaque riverbed and rocks; reject rays pulled onto foreground banks.
	vec2 perturb = (VIEW_MATRIX*vec4(vec3(wave.x,0.0,wave.y),0.0)).xy;
	vec2 bend = perturb * vec2(.113,-.113) * bank * mix(.36,1.0,far_fade);
	// The close shoreline keeps displaced refraction. Distant pixels reuse
	// the original depth and transition to water tint as the floor disappears.
	float dist_to_camera = length(CAMERA_POSITION_WORLD-wp);
	float refract_weight = (1.0-smoothstep(18.0,39.0,dist_to_camera)) * bank;
	vec2 scene_uv = uv;
	vec3 ray_floor = floor0;
	if (refract_weight > .006 && raw > .00001) {
		vec2 trial_uv = clamp(uv+bend*(refract_weight/max(bank,.001)),vec2(.002),vec2(.998));
		float trial_raw = texture(opaque_depth,trial_uv).r;
		vec3 floor1 = world_at(trial_uv,trial_raw,INV_PROJECTION_MATRIX,INV_VIEW_MATRIX);
		float safe_ray = trial_raw > .00001 ? smoothstep(.008,.20,wp.y-floor1.y) : 0.0;
		ray_floor = mix(floor0,floor1,safe_ray);
		scene_uv = mix(uv,trial_uv,safe_ray);
	}
	float path = raw > .00001 ? clamp(length(ray_floor-wp),0.0,13.0) : 13.0;
	vec3 scene = vec3(0.0);
	if (path < 12.95) scene = texture(opaque_scene,scene_uv).rgb;
	float angle = clamp(dot(NORMAL,VIEW),0.0,1.0);
	float fresnel = .0204+.9796*pow(1.0-angle,5.0);
	vec3 transmittance = exp(-path*vec3(.74,.37,.31));
	vec3 scatter = vec3(.016,.052,.044);
	vec3 pool = scene*transmittance+scatter*(vec3(1.0)-transmittance);
	// A broken meniscus, not a continuous white stripe along the river.
	float edge = smoothstep(.005,.04,vertical_depth)*(1.0-smoothstep(.045,.15,vertical_depth));
	float vein = smoothstep(.64,.89,noise2(p*vec2(3.8,7.2)+vec2(t*.48,-t*.04)));
	float stream_glint = edge*vein*.038;
	ALBEDO = vec3(.008,.015,.013);
	EMISSION = pool*(1.0-fresnel*.76)+stream_glint*vec3(.76,.86,.79);
	METALLIC = 0.0;
	SPECULAR = .51;
	ROUGHNESS = mix(.105,.205,riffle)+edge*.085;
}
