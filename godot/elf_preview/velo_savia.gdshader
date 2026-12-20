shader_type spatial;
render_mode world_vertex_coords, cull_disabled, depth_prepass_alpha;
uniform float character_night = 0.0;

uniform vec3 sage : source_color = vec3(.42,.55,.42);
uniform vec3 inner_sage : source_color = vec3(.57,.68,.53);
uniform vec3 gold : source_color = vec3(.78,.59,.30);
uniform float depth_tint = 1.0;
uniform float hem_y = .020;
#include "res://elf_preview/contacto_piernas.gdshaderinc"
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
 float wave=sin(outer_phase-9.2*t+3.1*u+1.85);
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
 VERTEX=float_panel(guard_skirt(VERTEX),UV,MODEL_MATRIX[3].xz);
 VERTEX.y = max(VERTEX.y,hem_y);
 }
}
void fragment(){
 float u=UV.x;
 float v=UV.y;
 float soft=sin(u*3.141593);
 float fold=.5+.5*cos(u*21.0 + 1.63*sin(v*6.9)+.20*sin(v*20.));
 float weave=sin(u*1650.+v*29.)*sin(v*980.);
 float edge=min(u,1.0-u);
 float border=1.0-smoothstep(.008,.018,edge);
 float second=1.0-smoothstep(.003,.010,abs(edge-.038));
 float phase=fract(v*23.0+.12*sin(v*15.0));
 float curl=(.052+.036*sin(phase*6.28318))*(.62+.38*sin(v*34.0)*sin(v*34.0));
 float filigree=(1.0-smoothstep(.004,.012,abs(edge-curl)))*smoothstep(.035,.22,phase)*(1.0-smoothstep(.77,1.0,phase));
 float loom=fract(v*155.0+.10*sin(v*40.));
 float stitches=(1.0-smoothstep(.002,.006,abs(edge-.027-.002*sin(v*32.0))))*smoothstep(.10,.30,loom)*(1.0-smoothstep(.67,.94,loom));
 float cell=fract(v*24.0+.18*sin(v*17.0));
 float lf1=1.0-smoothstep(.72,1.0,length(vec2((edge-.060-(cell-.26)*.073)*87.,(cell-.29)*5.7)));
 float lf2=1.0-smoothstep(.76,1.0,length(vec2((edge-.074+(cell-.70)*.064)*91.,(cell-.69)*6.8)));
 float leaf_detail=max(lf1,lf2)*(.54+.32*sin(v*15.)*sin(v*15.));
 float goldwork=max(max(border,second*.65),max(filigree*.59,max(stitches*.82,leaf_detail*.71)));
 float loss_at_end=smoothstep(.991,1.0,v);
 vec3 organza=mix(sage,inner_sage,.33+.58*fold)*depth_tint;
 ALBEDO=mix(organza*(.95+.028*weave),gold,goldwork);
 ROUGHNESS=mix(.47+.17*soft,.31,goldwork);
 METALLIC=.28*goldwork;
 SPECULAR=mix(.23,.48,goldwork);
 ALPHA=clamp(mix(.33+.17*pow(1.0-fold,1.5)+.043*soft,.86,goldwork)*mix(1.0,.91,loss_at_end),0.0,1.0);
 EMISSION=gold*.039*goldwork*mix(1.0,.20,character_night);
}
