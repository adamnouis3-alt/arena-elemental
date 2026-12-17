shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;
varying vec3 wp;
uniform float run_speed = 2.9;
uniform float fade_from = 42.;
uniform float fade_at = 62.;
uniform float pool_cut_y = -1000.;
uniform float runoff_pool_y = -1000.;
uniform bool is_runoff = false;
uniform bool polished = false;
void vertex(){ wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
float hash(vec2 p){return fract(sin(dot(p, vec2(128.42, 13.95)))*4819.932);}
float n(vec2 p){
 vec2 a=floor(p), t=fract(p);t=t*t*(3.-2.*t);
 return mix(mix(hash(a),hash(a+vec2(1.,0.)),t.x),mix(hash(a+vec2(0.,1.)),hash(a+vec2(1.)),t.x),t.y);
}
void fragment(){
 if (wp.y < pool_cut_y) discard;
 float distance_down=UV.y;
 vec2 stream=vec2(UV.x*17.,distance_down*.62 - TIME*run_speed);
 float broad=n(stream*vec2(.44,.62));
 float foam=smoothstep(.57,.84,broad*.61+n(stream*vec2(1.73,2.25))*.39);
 float teeth=smoothstep(.37,.58,n(vec2(UV.x*7.1,distance_down*.3-TIME*.85)));
 float edge=smoothstep(.025,.18,UV.x)*smoothstep(.025,.18,1.-UV.x);
 float start=smoothstep(.10,4.,distance_down);
 float end=1.-smoothstep(fade_from,fade_at,distance_down);
 if (polished && !is_runoff) {
   float ribs=sin(UV.x*41.7+sin(distance_down*.121)*.8);
   float ropes=smoothstep(-.4,.62,ribs) * (.44+.56*broad);
   float ledge=smoothstep(.35,.68,n(vec2(UV.x*2.7,distance_down*.142)));
   foam=clamp(foam*.79+ropes*ledge*.43,0.,1.);
   start=max(start,.12);
 }
 if (is_runoff) {
   float bank=.12+.17*n(vec2(distance_down*.73,2.3));
   edge=smoothstep(.018,bank,UV.x)*smoothstep(.018,.41-bank*.65,1.-UV.x);
   float at_lip=smoothstep(runoff_pool_y-.06,runoff_pool_y+.15,wp.y);
   start=max(at_lip*smoothstep(.8,2.4,distance_down),smoothstep(3.65,5.4,distance_down));
   foam*=.48;
 }
 float shiver=.5+.5*sin(wp.z*6.4+TIME*3.0+UV.x*21.);
 vec3 water=mix(vec3(.107,.205,.211),vec3(.69,.78,.76),foam*(.59+.34*teeth));
 if (is_runoff) water=mix(vec3(.084,.176,.163),water,.58+.42*broad);
 ALBEDO=water;
 EMISSION=water*(.08+foam*.34);
 ROUGHNESS=.22+foam*.24;
 SPECULAR=.56;
 ALPHA=edge*start*end*(.34+foam*.49+shiver*.08);
}
