shader_type spatial;
#include "res://landscape/weather_surface.gdshaderinc"
uniform sampler2D scan_color : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D sculpt_normal : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D scan_detail_normal : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D scan_rough : filter_linear_mipmap_anisotropic;
uniform sampler2D mineral_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mineral_height : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wp;
varying vec3 local_p;
varying vec3 wn;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;local_p=VERTEX;wn=MODEL_NORMAL_MATRIX*NORMAL;}
void fragment(){
 vec3 weights=pow(abs(normalize(wn)),vec3(3.0));
 weights/=max(dot(weights,vec3(1.0)),.001);
 vec3 p=wp*1.52;
 float mh=dot(vec3(texture(mineral_height,p.zy).r,texture(mineral_height,p.xz).r,texture(mineral_height,p.xy).r),weights);
 vec3 mineral=texture(mineral_color,p.zy).rgb*weights.x+texture(mineral_color,p.xz).rgb*weights.y+texture(mineral_color,p.xy).rgb*weights.z;
 vec2 dedicated_uv=clamp((UV*8192.-vec2(5455.,2748.))/vec2(2737.,2720.),.002,.998);
 vec3 scan=texture(scan_color,dedicated_uv).rgb;
 float damping=(1.-smoothstep(.06,.32,local_p.y))*(.36+.36*mh);
 float dist_fade=1.-smoothstep(7.,23.,distance(wp,CAMERA_POSITION_WORLD));
 vec3 grains=mix(vec3(.82,.83,.80),vec3(1.17,1.13,1.04),smoothstep(.16,.67,dot(mineral,vec3(.31,.56,.13))*2.45));
 ALBEDO=scan*mix(vec3(1.),grains,dist_fade*.73)*mix(vec3(1.),vec3(.69,.73,.68),damping);
 vec3 macro=texture(sculpt_normal,dedicated_uv).xyz*2.-1.;
 vec3 grain=texture(scan_detail_normal,dedicated_uv).xyz*2.-1.;
 vec3 map=normalize(vec3(macro.xy+grain.xy*.58,max(.18,macro.z)*max(.24,grain.z)));
 vec3 geo=normalize(NORMAL);
 vec3 baked=normalize(geo*map.z+TANGENT*map.x+BINORMAL*map.y);
 vec3 edge_x=dFdx(VERTEX);
 vec3 edge_y=dFdy(VERTEX);
 vec3 r1=cross(edge_y,geo);
 vec3 r2=cross(geo,edge_x);
 float det=dot(edge_x,r1);
 float displacement=mh*.021;
 vec3 grad=(dFdx(displacement)*r1+dFdy(displacement)*r2)*sign(det)/max(abs(det),.0000001);
 NORMAL=normalize(baked-grad*dist_fade);
 ROUGHNESS=clamp(.65+texture(scan_rough,dedicated_uv).r*.20 + (mh-.45)*.13-damping*.24,.43,.95);
 SPECULAR=.34;
	WX_COVER(.62, 1.)
}
