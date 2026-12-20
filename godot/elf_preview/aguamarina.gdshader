shader_type spatial;
render_mode cull_disabled;
uniform float character_night = 0.0;
uniform vec3 crystal : source_color = vec3(.085,.51,.245);
uniform vec3 brilliant : source_color = vec3(.70,1.0,.76);
void fragment(){
 vec3 n=normalize(NORMAL);
 vec3 v=normalize(VIEW);
 if (!FRONT_FACING) n=-n;
 float f=pow(1.0-clamp(abs(dot(n,v)),0.0,1.0),2.75);
 vec3 rr=reflect(-v,n);
 float upper=clamp(dot(rr,normalize(vec3(-.44,.65,.76)))*.5+.5,0.0,1.0);
 float streak=pow(max(0.0,dot(rr,normalize(vec3(-.45,.49,.79)))),37.0);
 float streak2=pow(max(0.0,dot(rr,normalize(vec3(.53,.19,.81)))),80.0);
 float angle=atan(n.y,n.x);
 float terr=step(.24,fract(angle*1.83+.18));
 float body=.27+.70*pow(upper,2.1)*(.72+.28*terr);
 ALBEDO=mix(crystal*body,brilliant,f*.25);
 EMISSION=(crystal*(.031+.105*f+.12*pow(upper,3.0))+brilliant*(streak*.56+streak2*.40))*mix(1.0,.16,character_night);
 SPECULAR=.83;
 ROUGHNESS=.087;
 METALLIC=.075;
}
