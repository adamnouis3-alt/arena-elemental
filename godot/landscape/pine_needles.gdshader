shader_type spatial;
render_mode cull_back, diffuse_burley;
#include "res://landscape/weather_surface.gdshaderinc"
uniform float natural_finish = 1.0;
varying float tip;
void vertex(){
 tip=UV.y;
 if(wx_wind.z>.05){ // el temporal mueve el árbol entero (corteza y copa a la vez) y sacude las ramas
  vec3 rt=MODEL_MATRIX[3].xyz;
  vec3 sw=wx_sway(rt,VERTEX.y);
  sw+=vec3(.6,.35,.6)*sin(wx_wind.w*5.3+dot(VERTEX,vec3(1.7,.9,2.1)))*.045*wx_wind.z*wx_wind.z*tip;
  VERTEX+=inverse(mat3(MODEL_MATRIX))*sw;
 }
}
void fragment(){
 vec3 legacy=COLOR.rgb*.80*mix(vec3(.64,.74,.58),vec3(.87,.98,.69),tip);
 // La base del fascículo queda en sombra. Menos verde lima que la copa antigua.
 vec3 rgb=COLOR.rgb;
 vec3 linear_rgb=OUTPUT_IS_SRGB ? rgb : mix(rgb/12.92,pow((rgb+.055)/1.055,vec3(2.4)),step(vec3(.04045),rgb));
 vec3 aged=mix(linear_rgb,rgb,.68)*mix(vec3(.58,.65,.56),vec3(.82,.89,.76),tip)*.91;
 ALBEDO=mix(legacy,aged,natural_finish);
 BACKLIGHT=ALBEDO*mix(.15,.115,natural_finish);
 ROUGHNESS=mix(.89,.94,natural_finish);
 SPECULAR=mix(.5,.23,natural_finish);
	WX_LEAF(.72, .78)
}
