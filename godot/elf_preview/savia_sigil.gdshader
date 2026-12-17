shader_type spatial;
render_mode unshaded,blend_add,cull_disabled,depth_draw_never,shadows_disabled;
uniform float charge=0.;
uniform float surge=0.;
uniform float age=0.;
float band(float x,float at,float w){return 1.-smoothstep(w*.17,w,abs(x-at));}
void fragment(){
 vec2 p=(UV-.5)*2.;
 float r=length(p);
 float a=atan(p.y,p.x);
 float seed=float(int(floor((a+3.141593)*2.3873)));
 float y=fract(sin(seed*127.1+2.)*43758.5453);
 float root=a+(r-.22)*(.16+.48*sin(seed*2.7))+.13*sin(r*7.+seed*1.4);
 float rootmain=pow(max(0.,cos(root*15.)),120.)*(1.-smoothstep(.85+surge*.08,.985,r))*smoothstep(.18,.29,r);
 float twigs=pow(max(0.,cos((root-.025-.075*sin(r*12.+seed)) * 30.)),100.)*smoothstep(.34,.55,r)*(1.-smoothstep(.73,.92,r));
 float ring=band(r,.59,.010)*(.72+.28*sin(a*7.+age*1.2))+band(r,.69,.006)*smoothstep(.31,.77,sin(a*27.));
 float bloom=band(r,mix(.32,.89,clamp(age/1.1,0.,1.)),.10)*surge*.52;
 float dust=band(r,.74,.018)*smoothstep(.89,.99,sin(a*52.+y));
 float veins=(rootmain*.63+twigs*.35)*(.44+.56*surge);
 float g=exp(-pow((r-.61)/.098,2.))*.19+exp(-pow(r/.39,2.))*.22;
 ALBEDO=mix(vec3(.08,.55,.25),vec3(.75,1.,.51),clamp(ring*.64+veins*.42+dust,0.,1.));
 ALPHA=charge*clamp(g+ring*.70+veins+bloom+dust*.56,0.,1.)*(1.-smoothstep(.92,1.,r));
}
