shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_add;
uniform float cantidad : hint_range(0.,0.6)=.32;
varying vec2 plano;
void vertex(){plano=VERTEX.xz;}
void fragment(){
 // Follow the sun ray backwards from the floor into the actual back-wall opening.
 float t=plano.y+3.65;
 vec2 hueco=vec2(plano.x+.257*t,.312+.583*t)-vec2(.975,1.826);
 vec2 bound=vec2(.426,.431);
 float edge=(1.-smoothstep(.321,bound.x,abs(hueco.x)))*(1.-smoothstep(.313,bound.y,abs(hueco.y)));
 float a=abs(fract((hueco.x+hueco.y)*5.42+.5)-.5);
 float b=abs(fract((hueco.x-hueco.y)*5.42+.5)-.5);
 float grid=smoothstep(.031,.095,a)*smoothstep(.031,.095,b);
 float joins=smoothstep(.009,.025,abs(hueco.x))*smoothstep(.010,.026,abs(hueco.y+.06));
 ALBEDO=vec3(1.,.61,.26);
 ALPHA=edge*grid*joins*cantidad*(.87+.13*sin(plano.x*8.6+plano.y*6.3));
}
