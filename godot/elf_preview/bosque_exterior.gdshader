shader_type spatial;
render_mode world_vertex_coords, cull_disabled;
uniform float character_night = 0.0;
#include "res://elf_preview/contacto_piernas.gdshaderinc"
uniform sampler2D silk : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D leaf_glow : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 forest : source_color = vec3(.103,.225,.143);
uniform vec3 high : source_color = vec3(.23,.37,.229);
uniform vec3 gold : source_color = vec3(.78,.60,.34);
uniform float tone = 1.0;
uniform float outer_lag=0.;
uniform float outer_phase=0.;
uniform float outer_amount=0.;
vec3 float_panel(vec3 p,vec2 textile,vec2 center){
 float u=textile.x;
 float t=textile.y;
 float loose=pow(smoothstep(.065,.61,t),1.32);
 vec2 r=p.xz-center;
 vec2 outward=r/max(length(r),.021);
 vec2 along=vec2(-outward.y,outward.x);
 float wave=sin(outer_phase-9.2*t+3.1*u+.25);
 float after=sin(outer_phase*.73-5.0*t+4.0*u);
 float lift=loose*(.014+outer_amount*(.012+.012*wave+.006*after));
 float turn=loose*outer_amount*(.032*outer_lag+.014*sin(outer_phase-6.7*t+u*4.0));
 p.xz+=outward*lift+along*turn;
 p.y+=loose*outer_amount*(.009*wave+.010*abs(outer_lag))*smoothstep(.10,.43,t);
 return p;
}
void vertex(){
 if (fit_sleep) {
  VERTEX = settle_on_bed(VERTEX);
 } else {
 VERTEX=float_panel(guard_skirt(VERTEX),UV2,MODEL_MATRIX[3].xz);
 VERTEX.y=max(VERTEX.y,.014);
 }
}
void fragment(){
 float k=UV2.x;
 float t=UV2.y;
 float edge=min(k,1.-k);
 float rim=1.-smoothstep(.007,.019,edge);
 float roll2=1.-smoothstep(.003,.010,abs(edge-.031));
 float hem=1.-smoothstep(.004,.012,1.-t);
 float p=fract(t*29.+.132*sin(t*16.));
 float stem=1.-smoothstep(.0020,.008,abs(edge-.058-.024*sin(p*6.283185)));
 stem*=smoothstep(.015,.20,p)*(1.-smoothstep(.79,.99,p));
 float lf1=1.-smoothstep(.73,1.,length(vec2((edge-.076-(p-.32)*.06)*73.,(p-.32)*6.5)));
 float lf2=1.-smoothstep(.72,1.,length(vec2((edge-.063+(p-.71)*.05)*82.,(p-.71)*7.3)));
 float weave=sin(k*1670.+t*22.)*sin(t*1250.);
 float goldwork=max(max(rim*.83,max(roll2*.52,hem*.67)),max(stem*.71,max(lf1,lf2)*.62));
 vec3 base=texture(silk,UV).rgb;
 float g=texture(leaf_glow,UV).r;
 float rib=.5+.5*cos(k*24.5-2.6*t+.7*sin(t*19.));
 vec3 vel=mix(forest,high,(.16+.49*rib))*tone*(.91+.13*base.g+.014*weave);
 vel=mix(vel,mix(high,gold,.34),smoothstep(.07,.55,g)*.63);
 ALBEDO=mix(vel,gold,goldwork);
 ROUGHNESS=mix(.51-.089*rib,.29,goldwork);
 METALLIC=.37*goldwork;
 SPECULAR=mix(.32,.54,goldwork);
 EMISSION=(gold*.027*goldwork+vec3(.09,.16,.036)*g)*mix(1.0,.12,character_night);
}
