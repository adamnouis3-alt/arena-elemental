shader_type spatial;
render_mode cull_back, depth_draw_never, shadows_disabled;
uniform sampler2D opaque_scene : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D opaque_depth : hint_depth_texture, filter_nearest, repeat_disable;
varying vec3 wp;
#include "res://landscape/water_ripples.gdshaderinc"
#include "res://landscape/water_reflection.gdshaderinc"

void vertex(){ wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
float hash(vec2 p){
	p=fract(p*vec2(.1031,.11369));
	p+=dot(p,p.yx+19.19);
	return fract(p.x*p.y);
}
float noise2(vec2 p){
	vec2 i=floor(p),f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1.,0.)),f.x),mix(hash(i+vec2(0.,1.)),hash(i+vec2(1.)),f.x),f.y);
}
vec3 world_at(vec2 uv,float depth,mat4 ip,mat4 iv){
	vec4 q=ip*vec4(uv*2.-1.,depth,1.);
	return (iv*vec4(q.xyz/max(q.w,.000001),1.)).xyz;
}
void fragment(){
	float time=water_fixed_time < 0.0 ? TIME : water_fixed_time;
	vec2 p=wp.xz;
	float dist=distance(wp,CAMERA_POSITION_WORLD);
	float close=1.-smoothstep(14.,55.,dist);
	vec2 uv=SCREEN_UV;
	float d=texture(opaque_depth,uv).r;
	vec3 floor_point=world_at(uv,d,INV_PROJECTION_MATRIX,INV_VIEW_MATRIX);
	float depth=d>.00001?clamp(wp.y-floor_point.y,0.,8.):6.;
	float bank=smoothstep(.025,.56,depth);
	vec2 wake_pos=vec2(UV.x*2.35,UV.y*.82-time*.9);
	float chops=noise2(wake_pos);
	float pulse=.50+.5*sin(UV.y*6.4+UV.x*2.8-time*5.2+chops*3.);
	vec2 ripple=vec2(sin(dot(p,vec2(2.95,1.6))-time*3.1),cos(dot(p,vec2(-1.6,3.8))+time*2.65))*.039;
	ripple+=vec2(.008,-.03)*sin(UV.y*8.3+UV.x*1.2-time*7.6)*close*chops;
	vec3 contact=water_ripple(p,depth);
	ripple=ripple*mix(.18,1.,bank)+contact.xy;
	NORMAL=normalize((VIEW_MATRIX*vec4(normalize(vec3(ripple.x,1.,ripple.y)),0.)).xyz);
	if(close>.025 && bank>.04 && d>.00001){
		vec2 candidate=clamp(uv+(VIEW_MATRIX*vec4(ripple.x,0.,ripple.y,0.)).xy*vec2(.09,-.09)*bank*close,.002,.998);
		float sample_d=texture(opaque_depth,candidate).r;
		vec3 sample_p=world_at(candidate,sample_d,INV_PROJECTION_MATRIX,INV_VIEW_MATRIX);
		float valid=sample_d>.00001?smoothstep(.012,.19,wp.y-sample_p.y):0.;
		uv=mix(uv,candidate,valid);
		floor_point=mix(floor_point,sample_p,valid);
	}
	float path=d>.00001?clamp(distance(wp,floor_point),0.,14.):14.;
	vec3 bottom=path<13.9?texture(opaque_scene,uv).rgb:vec3(0.);
	vec3 t=exp(-path*vec3(.69,.33,.31));
	vec3 scatter=vec3(.018,.054,.047);
	float angle=clamp(dot(NORMAL,VIEW),0.,1.);
	float fresnel=.0204+.9796*pow(1.-angle,5.);
	float edge=smoothstep(.010,.036,depth)*(1.-smoothstep(.065,.19,depth));
	float beads=edge*smoothstep(.69,.90,noise2(2.2*wake_pos));
	float riffles=smoothstep(.68,.9,chops)*smoothstep(.64,.96,pulse)
		*smoothstep(.08,.26,depth)*(1.-smoothstep(.32,.68,depth))*close;
	ALBEDO=vec3(.009,.016,.014);
	float surface_roughness=mix(.12,.22,chops)+edge*.063;
	vec4 mirror = water_stable_reflection(VERTEX,NORMAL,VIEW,wp.y,mix(.35,.91,bank),surface_roughness,.36,
		PROJECTION_MATRIX,INV_PROJECTION_MATRIX,INV_VIEW_MATRIX);
	float mirror_mix=water_reflection_mix(mirror.a,fresnel,vec2(.30,.55));
	vec3 water_body = (bottom*t+scatter*(1.-t)) * (1.-fresnel*.76);
	EMISSION = mix(water_body,mirror.rgb,mirror_mix) + vec3(0.);
	EMISSION+=vec3(.24,.33,.30)*(beads*.19+riffles*.09+contact.z*.9);
	ROUGHNESS=surface_roughness;
	SPECULAR=.51;
	WX_ICE(wp, depth)
}
