shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://landscape/weather_surface.gdshaderinc"
uniform float wind_strength = 0.0;
varying float blade;
varying float kind;
varying vec3 global_pos;
void vertex(){
 blade=UV.y;
 kind=UV.x;
 global_pos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
 vec3 anchor=MODEL_MATRIX[3].xyz;
 float sway=sin(TIME*1.95+anchor.x*.31+anchor.z*.28)+sin(TIME*2.7+anchor.z*.61)*.37;
 float bend=blade*blade*sway*wind_strength;
 VERTEX.x += bend;
 VERTEX.z += bend*.35;
}
void fragment(){
 float variation=.5+.5*sin(global_pos.x*1.1+sin(global_pos.z*1.36)+global_pos.y*1.63);
 vec3 leaf=mix(vec3(.032,.055,.022),vec3(.075,.105,.043),variation);
 vec3 wood=mix(vec3(.047,.031,.021),vec3(.056,.042,.026),variation);
 vec3 biomass=mix(wood,leaf,kind);
 if(wind_strength>.001){biomass=mix(vec3(.085,.102,.034),vec3(.151,.151,.060),variation);}
 ALBEDO=biomass*mix(vec3(.83,.86,.75),vec3(.96,1.0,.90),blade);
 BACKLIGHT=ALBEDO*.18;
 ROUGHNESS=.89;
	WX_COVER(.75, .6)
}
