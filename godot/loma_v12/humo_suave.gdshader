shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;
instance uniform vec4 tinte : source_color = vec4(.58,.61,.65,.14);
instance uniform float fase = 0.0;
instance uniform float tamano = 1.0;
instance uniform float giro = 0.0;
float hash2(vec2 a) {
 return fract(sin(dot(a,vec2(12.9898,78.233)))*43758.5453);
}
float noise2(vec2 p) {
 vec2 i=floor(p); vec2 f=fract(p); f=f*f*(3.0-2.0*f);
 return mix(mix(hash2(i),hash2(i+vec2(1.,0.)),f.x),mix(hash2(i+vec2(0.,1.)),hash2(i+vec2(1.)),f.x),f.y);
}
void vertex() {
 float c=cos(giro); float s=sin(giro);
 VERTEX.xy=mat2(vec2(c,s),vec2(-s,c))*VERTEX.xy*tamano;
 MODELVIEW_MATRIX=VIEW_MATRIX*mat4(vec4(INV_VIEW_MATRIX[0].xyz,0.0),vec4(INV_VIEW_MATRIX[1].xyz,0.0),vec4(INV_VIEW_MATRIX[2].xyz,0.0),MODEL_MATRIX[3]);
}
void fragment() {
 vec2 p=UV*2.0-1.0;
 vec2 drift=vec2(fase*.583,TIME*.24+fase*.66);
 float low=noise2(p*3.1+drift);
 float detail=noise2(p*7.9+drift*1.63);
 vec2 warped=p+vec2(low-.48,detail-.51)*.22;
 float rr=length(warped);
 float a=1.0-smoothstep(.15,.98,rr);
 float vein=clamp(low*.77+detail*.29,.28,1.0);
 ALBEDO=tinte.rgb*(.85+.22*low);
 ALPHA=a*a*vein*tinte.a;
}
