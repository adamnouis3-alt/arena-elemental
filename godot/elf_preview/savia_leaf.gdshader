shader_type spatial;
render_mode unshaded,blend_add,cull_disabled,depth_draw_never,shadows_disabled;
uniform float power=0.;
uniform float surge=0.;
uniform float age=0.;
varying float seed;
void vertex(){
 seed=UV2.x;
 float u=UV2.x; float v=UV2.y;
 float t=fract(age*(.24+.17*v)+u);
 float th=6.28318*u+age*(.57+.32*v)+t*.9;
 float rad=(.38+.48*v)*(1.+surge*.67)*(.68+.32*t);
 vec3 center=vec3(cos(th)*rad,.07+t*(1.15+v*.78+surge*.66),sin(th)*rad);
 vec2 p=(UV-.5)*vec2(.027+.057*v,.044+.070*v)*(1.+surge*.53);
 float tw=th*1.91+t*7.7;
 p=mat2(vec2(cos(tw),sin(tw)),vec2(-sin(tw),cos(tw)))*p;
 VERTEX=center+mat3(INV_VIEW_MATRIX)*vec3(p,0.);
}
void fragment(){
 float t=UV.y;
 float u=abs(UV.x-.50);
 float width=pow(max(0.,sin(t*3.14159)),.86)*.23;
 float core=1.-smoothstep(width-.028,width+.027,u);
 float vein=exp(-pow(u/.023,2.))*sin(clamp(t,0.,1.)*3.14159);
 float halo=exp(-dot((UV-.50)*vec2(4.0,2.5),(UV-.50)*vec2(4.0,2.5)));
 float cadence=.57+.43*pow(sin(seed*33.+age*1.9),2.);
 ALBEDO=mix(vec3(.25,.91,.39),vec3(1.,.86,.42),step(.74,seed)*.72);
 ALPHA=power*cadence*(.16*halo+.60*core+.28*vein);
}
