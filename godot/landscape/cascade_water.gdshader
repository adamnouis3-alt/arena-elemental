shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;
varying vec3 wp;
uniform float run_speed = 2.9;
void vertex(){ wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
float hash(vec2 p){return fract(sin(dot(p, vec2(128.42, 13.95)))*4819.932);}
float n(vec2 p){
 vec2 a=floor(p), t=fract(p);t=t*t*(3.-2.*t);
 return mix(mix(hash(a),hash(a+vec2(1.,0.)),t.x),mix(hash(a+vec2(0.,1.)),hash(a+vec2(1.)),t.x),t.y);
}
void fragment(){
 float distance_down=UV.y;
 vec2 stream=vec2(UV.x*17.,distance_down*.62 - TIME*run_speed);
 float broad=n(stream*vec2(.44,.62));
 float foam=smoothstep(.57,.84,broad*.61+n(stream*vec2(1.73,2.25))*.39);
 float teeth=smoothstep(.37,.58,n(vec2(UV.x*7.1,distance_down*.3-TIME*.85)));
 float edge=smoothstep(.025,.18,UV.x)*smoothstep(.025,.18,1.-UV.x);
 float start=smoothstep(.10,4.,distance_down);
 float end=1.-smoothstep(42.,62.,distance_down);
 float shiver=.5+.5*sin(wp.z*6.4+TIME*3.0+UV.x*21.);
 vec3 water=mix(vec3(.107,.205,.211),vec3(.69,.78,.76),foam*(.59+.34*teeth));
 ALBEDO=water;
 EMISSION=water*(.08+foam*.34);
 ROUGHNESS=.22+foam*.24;
 SPECULAR=.56;
 ALPHA=edge*start*end*(.34+foam*.49+shiver*.08);
}
