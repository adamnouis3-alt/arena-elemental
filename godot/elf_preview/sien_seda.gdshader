shader_type spatial;
render_mode cull_disabled,depth_prepass_alpha;
uniform float character_night = 0.0;
uniform vec3 root_col : source_color=vec3(.62,.605,.586);
uniform vec3 silver_col : source_color=vec3(.76,.741,.72);
void fragment(){
 float u=UV.x;
 float v=UV.y;
 float s=v-.39*u-.071*sin(u*3.14159);
 float flow=s*145.+1.30*sin(v*3.7+u*5.)+.25*sin(v*16.+u*13.);
 float narrow=sin(flow*6.28318)*clamp(1.-fwidth(flow)*.48,0.,1.);
 float bunch=(v-.35*u)*25.+.26*sin(u*5.)+.075*sin(v*31.+u*2.);
 float locks=sin(bunch*6.28318);
 float pale=.47+.31*smoothstep(.05,.81,v)+.15*locks+.078*narrow;
 float edge=.020*sin(u*77.)+.010*sin(u*207.+v*13.);
 vec3 silver=mix(root_col,silver_col,clamp(pale,0.,1.));
 ALBEDO=silver;
 // Feather the new temple edge into the existing long strands.
 float edge_a=smoothstep(.03,.20,u)*(1.-smoothstep(.73,1.,u))
      *smoothstep(.020,.24,v+edge)*(1.-smoothstep(.74,1.,v));
 ALPHA=edge_a*(.83+.17*clamp(locks+.54,0.,1.));
 ALPHA_SCISSOR_THRESHOLD=.045;
 EMISSION=silver_col*.045*mix(1.0,.18,character_night);
 ROUGHNESS=.52;
 SPECULAR=.20;
}
