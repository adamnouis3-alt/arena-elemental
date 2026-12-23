shader_type spatial;
render_mode cull_back, depth_draw_never, shadows_disabled;
uniform sampler2D opaque_scene : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D opaque_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec2 lake_middle;
uniform vec2 inlet;
varying vec3 wp;
#include "res://landscape/water_ripples.gdshaderinc"
#include "res://landscape/water_reflection.gdshaderinc"

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz; }
float hash(vec2 p) {
	p=fract(p*vec2(.1031,.11369));
	p+=dot(p,p.yx+19.19);
	return fract(p.x*p.y);
}
float noise2(vec2 p) {
	vec2 i=floor(p);
	vec2 f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1.,0.)),f.x),mix(hash(i+vec2(0.,1.)),hash(i+vec2(1.)),f.x),f.y);
}
vec3 world_at(vec2 uv,float depth,mat4 ip,mat4 iv) {
	vec4 q=ip*vec4(uv*2.-1.,depth,1.);
	return (iv*vec4(q.xyz/max(q.w,.000001),1.)).xyz;
}
// Derivada del ruido de valor. La escala longitudinal alarga los tramos de cresta.
vec2 gust_slope(vec2 p,vec2 across,vec2 scale,vec2 drift,float bend) {
	vec2 along=vec2(-across.y,across.x);
	vec2 q=vec2(dot(p,across),dot(p,along))*scale-drift+vec2(bend,0.);
	vec2 i=floor(q);
	vec2 f=fract(q);
	vec2 blend=f*f*(3.-2.*f);
	vec2 derivative=6.*f*(1.-f);
	float a=hash(i);
	float b=hash(i+vec2(1.,0.));
	float c=hash(i+vec2(0.,1.));
	float d=hash(i+vec2(1.));
	float cross_slope=mix(b-a,d-c,blend.y)*derivative.x;
	float along_slope=mix(c-a,d-b,blend.x)*derivative.y;
	return across*cross_slope+along*along_slope*(scale.y/scale.x);
}
void fragment() {
	vec2 p=wp.xz;
	vec2 uv=SCREEN_UV;
	float t=water_fixed_time<0.?TIME:water_fixed_time;
	float raw=texture(opaque_depth,uv).r;
	vec3 floor0=world_at(uv,raw,INV_PROJECTION_MATRIX,INV_VIEW_MATRIX);
	float depth=raw>.00001?clamp(wp.y-floor0.y,0.,10.):7.;
	float bank=smoothstep(.014,.54,depth);
	float far_lod=1.-smoothstep(24.,92.,length(CAMERA_POSITION_WORLD-wp));
	float field=noise2(p*vec2(.34,.18)+vec2(t*.03,t*.019));
	float inlet_weight=max(UV.x,.24*(1.-smoothstep(1.2,7.,length(p-inlet))));
	float footprint=length(fwidth(p));
	float gust=mix(.48,1.16,smoothstep(.18,.81,field));
	vec2 ripple=gust_slope(p,vec2(.57,.82),vec2(1.04,.31),t*vec2(.34,.07),field*.87);
	ripple*=.065*gust*(1.-smoothstep(.72,2.35,footprint))*mix(1.,.54,inlet_weight);
	float fine_lod=far_lod*(1.-smoothstep(.28,1.12,footprint));
	if(fine_lod>.001){
		// El grano corto corre cauce abajo y se disipa al entrar al vaso.
		vec2 flow=gust_slope(p,vec2(.86,.51),vec2(2.08,.64),t*vec2(1.62,.16),.7-field*.60);
		ripple+=flow*fine_lod*mix(.032*gust,.072,inlet_weight);
	}
	vec3 contact=water_ripple(p,depth);
	ripple=ripple*mix(.19,1.,bank)+contact.xy;
	NORMAL=normalize((VIEW_MATRIX*vec4(normalize(vec3(-ripple.x,1.,-ripple.y)),0.)).xyz);

	vec3 refracted=floor0;
	vec2 refr_uv=uv;
	float refr_weight=smoothstep(.025,.24,depth)*far_lod;
	if(raw>.00001 && refr_weight>.025){
		vec2 offset=(VIEW_MATRIX*vec4(ripple.x,0.,ripple.y,0.)).xy*vec2(.072,-.072);
		vec2 candidate=clamp(uv+clamp(offset,vec2(-.004),vec2(.004))*refr_weight,.002,.998);
		float sample_d=texture(opaque_depth,candidate).r;
		vec3 sample_p=world_at(candidate,sample_d,INV_PROJECTION_MATRIX,INV_VIEW_MATRIX);
		float sample_gap=wp.y-sample_p.y;
		float valid=sample_d>.00001?smoothstep(.018,.12,sample_gap):0.;
		valid*=1.-smoothstep(.13,.42,abs(sample_gap-depth));
		refr_uv=mix(uv,candidate,valid);
		refracted=mix(floor0,sample_p,valid);
	}
	float travel=raw>.00001?clamp(distance(wp,refracted),0.,14.):14.;
	vec3 scene=travel<13.9?texture(opaque_scene,refr_uv).rgb:vec3(0.);
	// El sustrato mojado sigue bajo la lámina y se funde con la absorción del vaso.
	float wet=1.-smoothstep(.025,.20+.15*field,depth);
	scene*=1.-wet*mix(.08,.16,field);
	vec3 trans=exp(-travel*vec3(.69,.33,.32));
	vec3 scatter=mix(vec3(.015,.056,.050),vec3(.024,.068,.056),smoothstep(.05,.81,field)*.62);
	vec3 body=scene*trans+scatter*(1.-trans);
	float fresnel=.0204+.9796*pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),5.);
	float surface_roughness=mix(.091,.161,field)+wet*.050+inlet_weight*.079;
	vec4 mirror=water_stable_reflection(VERTEX,NORMAL,VIEW,wp.y,mix(.32,.97,bank),surface_roughness,1.0,
		PROJECTION_MATRIX,INV_PROJECTION_MATRIX,INV_VIEW_MATRIX);
	vec3 reflected=mix(body*(1.-.73*fresnel),mirror.rgb,water_reflection_mix(mirror.a,fresnel,vec2(.37,.53)));
	ALBEDO=vec3(.010,.019,.016);
	EMISSION=reflected+vec3(.32,.42,.38)*contact.z*.93;
	SPECULAR=.51;
	ROUGHNESS=surface_roughness;
	WX_ICE(wp, depth)
}
