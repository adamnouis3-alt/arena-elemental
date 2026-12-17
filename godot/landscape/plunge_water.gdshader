shader_type spatial;
render_mode cull_back, depth_draw_never, shadows_disabled;
uniform sampler2D opaque_scene : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D opaque_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec2 impact_xz = vec2(-35.8,-331.5);
varying vec3 wp;
#include "res://landscape/water_ripples.gdshaderinc"
#include "res://landscape/water_reflection.gdshaderinc"
void vertex(){ wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
float hash(vec2 p){return fract(sin(dot(p,vec2(23.62,74.29)))*31472.76);}
float n(vec2 p){
 vec2 a=floor(p),u=fract(p);u=u*u*(3.0-2.0*u);
 return mix(mix(hash(a),hash(a+vec2(1,0)),u.x),mix(hash(a+vec2(0,1)),hash(a+1.),u.x),u.y);
}
void fragment(){
 vec2 d=wp.xz-impact_xz;
 float radius=length(d);
 vec2 outward=d/max(.12,radius);
 float time=water_fixed_time < 0.0 ? TIME : water_fixed_time;
 float broken=n(wp.xz*.75+vec2(time*.03,0.));
 float wave=sin(radius*8.6-time*5.0+broken*2.35);
 float wave2=sin(radius*11.4-time*8.4+broken*.86);
 float energy=exp(-radius*.119);
 vec2 slope=.084*outward*energy*(wave+.32*wave2)+.012*vec2(cos(wp.x*.96+time),sin(wp.z*1.4-time*.72));
 vec2 sp=SCREEN_UV;
 float depth=texture(opaque_depth,sp).r;
 vec4 q=INV_PROJECTION_MATRIX*vec4(sp*2.-1.,depth,1.);
 vec3 floor_p=(INV_VIEW_MATRIX*vec4(q.xyz/max(q.w,.000001),1.)).xyz;
 float vertical=depth>.00001 ? max(0.,wp.y-floor_p.y) : 5.;
 vec3 contact=water_ripple(wp.xz,vertical);
 slope+=contact.xy;
 vec3 wnormal=normalize(vec3(-slope.x,1.,-slope.y));
 NORMAL=normalize((VIEW_MATRIX*vec4(wnormal,0.)).xyz);
 float ray=clamp(length(floor_p-wp),0.,7.);
 vec2 bend=(VIEW_MATRIX*vec4(vec3(slope.x,0.,slope.y),0.)).xy*vec2(.045,-.045);
 vec2 alt=clamp(sp+bend*smoothstep(.03,.38,vertical),vec2(.001),vec2(.999));
 float td=texture(opaque_depth,alt).r;
 vec4 r=INV_PROJECTION_MATRIX*vec4(alt*2.-1.,td,1.);
 vec3 trial=(INV_VIEW_MATRIX*vec4(r.xyz/max(r.w,.000001),1.)).xyz;
 float guard=td>.00001 ? smoothstep(.015,.26,wp.y-trial.y) : 0.;
 vec3 bottom=texture(opaque_scene,mix(sp,alt,guard)).rgb;
 vec3 attenuation=exp(-ray*vec3(.81,.43,.40));
 vec3 body=bottom*attenuation*.90+vec3(.016,.054,.045)*(1.-attenuation);
 float f=.0204+.9796*pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),5.);
 float cells=n(wp.xz*4.4+outward*(time*.31));
 float crown=energy*smoothstep(.46,.79,cells)*smoothstep(.20,.87,wave*.5+.5);
 float impact=exp(-radius*.81)*smoothstep(.14,.74,cells);
 float foam=clamp(crown*.34+impact*.60+contact.z,0.,1.);
 ALBEDO=vec3(.012,.036,.034);
 vec4 mirror = water_reflection(VERTEX,NORMAL,VIEW,wp.y,smoothstep(.03,.46,vertical)*(1.-foam)*.81,PROJECTION_MATRIX,INV_PROJECTION_MATRIX,INV_VIEW_MATRIX);
	float mirror_mix = mirror.a * (.30 + .55 * f);
	vec3 water_body = body * (1.-f*.76);
	EMISSION = mix(mix(water_body,mirror.rgb,mirror_mix),vec3(.48,.58,.54),foam*.72);
 ROUGHNESS=.14+.26*foam;
 SPECULAR=.46;
}
