shader_type spatial;
render_mode cull_back, depth_draw_never, shadows_disabled;
uniform sampler2D opaque_scene : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D opaque_depth : hint_depth_texture, filter_nearest, repeat_disable;
varying vec3 wp;
#include "res://landscape/water_ripples.gdshaderinc"
#include "res://landscape/water_reflection.gdshaderinc"

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }

float hash21(vec2 p) {
	p = fract(p * vec2(.1031,.11369));
	p += dot(p,p.yx+19.19);
	return fract(p.x*p.y);
}
// Value noise and its analytic slope in cell coordinates.
vec3 ripple_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	vec2 blend = f*f*(3.0-2.0*f);
	vec2 deriv = 6.0*f*(1.0-f);
	float a = hash21(cell);
	float b = hash21(cell+vec2(1.0,0.0));
	float c = hash21(cell+vec2(0.0,1.0));
	float d = hash21(cell+vec2(1.0,1.0));
	float low = mix(a,b,blend.x);
	float high = mix(c,d,blend.x);
	return vec3(mix(low,high,blend.y),
		deriv.x*mix(b-a,d-c,blend.y),deriv.y*(high-low));
}
vec3 world_at(vec2 uv, float raw_depth, mat4 inv_proj, mat4 inv_view) {
	vec4 q = inv_proj * vec4(uv*2.0-1.0,raw_depth,1.0);
	return (inv_view*vec4(q.xyz/max(q.w,.000001),1.0)).xyz;
}
vec2 river_centerline(vec4 phase) {
	// Pinewater's center and tangent match the eastward current in water_motion.gd.
	float center_z = 275.0+dot(vec4(21.0,12.0,2.5,1.4),
		vec4(sin(phase.x),cos(phase.y),sin(phase.z),sin(phase.w)));
	float dz_dx = dot(vec4(.189,-.192,.145,.1722),
		vec4(cos(phase.x),sin(phase.y),cos(phase.z),cos(phase.w)));
	return vec2(center_z,dz_dx);
}
float ripple_visibility(vec2 footprint, vec2 frequency) {
	vec2 cell_footprint = footprint*frequency;
	return 1.0-smoothstep(.27,.85,max(cell_footprint.x,cell_footprint.y));
}
void fragment() {
	vec2 p = wp.xz;
	float t = water_fixed_time < 0.0 ? TIME : water_fixed_time;
	vec2 uv = SCREEN_UV;
	float raw = texture(opaque_depth,uv).r;
	vec3 floor0 = world_at(uv,raw,INV_PROJECTION_MATRIX,INV_VIEW_MATRIX);
	float vertical_depth = (raw > .00001) ? clamp(wp.y-floor0.y,0.0,8.0) : 6.0;
	float bank = smoothstep(.015,.78,vertical_depth);
	float dist_to_camera = length(CAMERA_POSITION_WORLD-wp);
	float far_fade = 1.0-smoothstep(12.0,74.0,dist_to_camera);
	vec2 centerline = river_centerline(p.x*vec4(.009,.016,.058,.123));
	vec2 channel = vec2(p.x,p.y-centerline.x);
	vec2 footprint = fwidth(channel);
	// Elongated ripples move downstream. The shallow layer drifts more slowly.
	vec2 main_frequency = vec2(.58,2.6);
	vec2 fine_frequency = vec2(1.51,6.9);
	vec2 edge_frequency = vec2(2.4,11.0);
	float main_visibility = ripple_visibility(footprint,main_frequency);
	float fine_visibility = far_fade*ripple_visibility(footprint,fine_frequency);
	vec2 channel_slope = vec2(0.0);
	if (main_visibility * bank > .008) {
		vec3 main_ripple = ripple_noise((channel-vec2(t*.66,0.0))*main_frequency);
		channel_slope = main_ripple.yz*main_frequency*(.016*main_visibility);
	}
	if (fine_visibility * bank > .012) {
		vec3 fine_ripple = ripple_noise((channel-vec2(t*.52,0.0))*fine_frequency+vec2(17.3,8.2));
		channel_slope += fine_ripple.yz*fine_frequency*(.0038*fine_visibility);
	}
	channel_slope *= bank;

	float edge = smoothstep(.009,.04,vertical_depth)*(1.0-smoothstep(.065,.20,vertical_depth));
	float edge_detail = edge*far_fade*ripple_visibility(footprint,edge_frequency);
	float edge_glint = 0.0;
	if (edge_detail>.008) {
		vec3 edge_ripple = ripple_noise((channel-vec2(t*.19,0.0))*edge_frequency+vec2(3.7,21.6));
		channel_slope += edge_ripple.yz*edge_frequency*(.0016*edge_detail);
		edge_glint = smoothstep(.62,.88,edge_ripple.x);
	}
	vec2 wave = vec2(channel_slope.x-centerline.y*channel_slope.y,channel_slope.y);
	vec3 contact = water_ripple(p,vertical_depth);
	wave += contact.xy;
	vec3 normal_world = normalize(vec3(-wave.x,1.0,-wave.y));
	NORMAL = normalize((VIEW_MATRIX*vec4(normal_world,0.0)).xyz);

	// Sample real opaque riverbed and rocks; reject rays pulled onto foreground banks.
	vec2 perturb = (VIEW_MATRIX*vec4(vec3(wave.x,0.0,wave.y),0.0)).xy;
	vec2 bend = perturb * vec2(.113,-.113) * bank * mix(.36,1.0,far_fade);
	// The close shoreline keeps displaced refraction. Distant pixels reuse
	// the original depth and transition to water tint as the floor disappears.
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
	// Shallow sediment favors muted green-brown tones along longer paths.
	float shallows = 1.0-bank;
	vec3 absorption = mix(vec3(.66,.38,.34),vec3(.92,.64,.76),shallows);
	vec3 transmittance = exp(-path*absorption);
	vec3 scatter = mix(vec3(.018,.037,.032),vec3(.034,.036,.026),shallows);
	vec3 pool = scene*transmittance+scatter*(vec3(1.0)-transmittance);
	float stream_glint = .012*edge_detail*edge_glint*(1.0-angle);
	ALBEDO = vec3(.008,.015,.013);
	float surface_roughness = mix(.125,.255,shallows)+.035*(1.0-fine_visibility);
	vec4 mirror = water_stable_reflection(VERTEX,NORMAL,VIEW,wp.y,mix(.20,.92,bank),surface_roughness,.64,
		PROJECTION_MATRIX,INV_PROJECTION_MATRIX,INV_VIEW_MATRIX);
	float mirror_mix = water_reflection_mix(mirror.a,fresnel,vec2(.30,.55));
	vec3 water_body = pool * (1.-fresnel*.76);
	EMISSION = mix(water_body,mirror.rgb,mirror_mix) + stream_glint*vec3(.76,.86,.79)+contact.z*vec3(.48,.60,.55);
	METALLIC = 0.0;
	SPECULAR = .51;
	ROUGHNESS = surface_roughness;
	WX_ICE(wp, vertical_depth)
}
