shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_add;
uniform float intensidad = 0.8;
uniform float fase = 0.0;
float hash1(float x){return fract(sin(x*91.311)*43758.5453);}
float noise1(float x){float i=floor(x);float f=fract(x);f=f*f*(3.0-2.0*f);return mix(hash1(i),hash1(i+1.),f);}
void fragment(){
 vec2 uv=UV;float y=1.-uv.y;float clock=TIME;
 float alpha=0.;float core=0.;
 for (int n=0;n<6;n++){
  float i=float(n);
  float seed=i*11.37+fase;
  float life=noise1(clock*4.4+seed);
  float height=.36+.55*life;
  float q=y/max(height,.1);
  float x=.12+i*.155+.046*sin(y*13.0+clock*5.5+seed)+.035*q*sin(clock*4.0+seed);
  float wid=.069*pow(clamp(1.0-q,0.,1.0),.67)+.008;
  float v=(1.0-smoothstep(wid*.26,wid,abs(uv.x-x))) * smoothstep(0.,.09,y)*(1.0-smoothstep(.70,1.0,q));
  alpha=max(alpha,v);
  core=max(core,v*(1.0-smoothstep(.16,.62,q)));
 }
 vec3 rgb=mix(vec3(.94,.115,.008),vec3(1.,.55,.095),core)*(.79+.26*core);
 ALBEDO=rgb;
 EMISSION=rgb*.84;
 ALPHA=clamp(alpha*intensidad,0.,.95);
}
