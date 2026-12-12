shader_type spatial;
render_mode cull_back, diffuse_burley;
varying float tip;
void vertex(){tip=UV.y;}
void fragment(){
 ALBEDO=COLOR.rgb*.80*mix(vec3(.64,.74,.58),vec3(.87,.98,.69),tip);
 BACKLIGHT=ALBEDO*.15;
 ROUGHNESS=.89;
}
