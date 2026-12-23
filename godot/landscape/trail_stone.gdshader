shader_type spatial;
#include "res://landscape/weather_surface.gdshaderinc"
uniform sampler2D stone_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool plunge_wet = false;
uniform bool ravine_stone = false;
uniform float pool_height = 94.10;
uniform vec2 splash_center = vec2(-35.8,-331.5);
varying vec3 world_p;
varying vec3 world_n;
void vertex(){
 world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 world_n=MODEL_NORMAL_MATRIX*NORMAL;
}
void fragment(){
 vec3 n=normalize(world_n);
 vec3 a=pow(abs(n),vec3(3.0));
 a/=a.x+a.y+a.z+.001;
 vec3 c=texture(stone_tex,world_p.zy*.71).rgb*a.x+
        texture(stone_tex,world_p.xz*.74).rgb*a.y+
        texture(stone_tex,world_p.xy*.73).rgb*a.z;
 float layer=sin((world_p.y+world_p.x*.16)*10.);
 vec3 tint=mix(vec3(.50,.45,.36),vec3(.73,.73,.67),smoothstep(-.4,.78,n.y+.16*layer));
 float mineral=dot(c,vec3(.2126,.7152,.0722));
 vec3 limestone=mix(vec3(mineral)*vec3(1.09,1.08,1.02),c,.32);
 ALBEDO=(limestone*tint+vec3(.027,.027,.023))*(.87+.19*COLOR.rgb);
 float x_axis=mix(-43.,-34.,smoothstep(-396.,-329.,world_p.z));
 float fall=plunge_wet ? (1.-smoothstep(2.6,6.3,abs(world_p.x-x_axis)))*smoothstep(-400.,-390.,world_p.z)*(1.-smoothstep(-333.,-320.,world_p.z)) : 0.;
 float pool=plunge_wet ? (1.-smoothstep(6.6,12.2,length((world_p.xz-vec2(-34.,-324.))*vec2(1.,.94)))) : 0.;
 float wet=max(fall*.91,pool*.83);
 if(ravine_stone){
   // La humedad sube desde el agua y queda en las grietas que reciben salpicaduras.
   float pockets=clamp((.48-mineral)*1.1+.18*layer,-.25,.35);
   float reach=length(world_p.xz-splash_center);
   float capillary=(1.-smoothstep(.0,.83+pockets,world_p.y-pool_height))*
       (1.-smoothstep(8.5,16.,length(world_p.xz-vec2(-34.,-324.))));
   float splash=(1.-smoothstep(2.2,7.5,reach))*
       (1.-smoothstep(.35,2.5+pockets,world_p.y-pool_height));
   wet=max(capillary*.73,splash*(.76+pockets*.26));
 }
 ALBEDO*=mix(vec3(1.),vec3(.47,.56,.52),wet);
 ROUGHNESS=mix(.91,.34,wet);
 SPECULAR=mix(.32,.54,wet);
	WX_COVER(.62, 1.)
}
