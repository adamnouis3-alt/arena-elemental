shader_type spatial;
render_mode cull_back, diffuse_burley;
uniform float natural_finish = 1.0;
varying float tip;
void vertex(){tip=UV.y;}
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
}
