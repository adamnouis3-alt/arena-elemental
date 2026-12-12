shader_type spatial;
uniform sampler2D ground_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D path_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ground_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D path_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bank_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bank_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bank_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool north_sculpted = false;
uniform bool plunge_wet = false;
varying vec3 wp;
varying vec3 wn;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;wn=MODEL_NORMAL_MATRIX*NORMAL;}
float hash_2(vec2 p){return fract(sin(dot(p,vec2(23.62,74.29)))*31472.76);}
float cloud(vec2 p){
 vec2 a=floor(p),u=fract(p);u=u*u*(3.-2.*u);
 return mix(mix(hash_2(a),hash_2(a+vec2(1,0)),u.x),mix(hash_2(a+vec2(0,1)),hash_2(a+1.),u.x),u.y);
}
void fragment(){
 vec2 uv=wp.xz;
 vec3 n=normalize(wn);
 float patches=.65*cloud(uv*.017)+.35*cloud(uv*.105);
 float near_lod=1.-smoothstep(42.,170.,distance(wp,CAMERA_POSITION_WORLD));
 vec3 leaf=texture(ground_tex,uv*.31).rgb;
 vec3 earth=texture(path_tex,uv*.36).rgb;
 vec3 ax=pow(abs(n),vec3(3.));ax/=ax.x+ax.y+ax.z+.001;
 vec3 rock=texture(rock_tex,wp.zy*.17).rgb*ax.x+texture(rock_tex,uv*.136).rgb*ax.y+texture(rock_tex,wp.xy*.17).rgb*ax.z;
 vec3 grass=mix(vec3(.091,.123,.053),vec3(.183,.191,.083),patches);
 grass *= .80+.61*mix(.48,leaf.g*2.7,near_lod);
 float stone=clamp(smoothstep(.15,.55,1.-n.y)*.86+COLOR.b*.24+smoothstep(.59,.90,patches)*.30*COLOR.b,0.,.94);
 // Geology is restricted to the northern pass. The river and near trail keep their materials.
 float north = north_sculpted ? (1.-smoothstep(-230.,-124.,wp.z))*smoothstep(27.,62.,wp.y) : 0.;
 float strata_signal=cloud(vec2(uv.x*.034+wp.y*.009,uv.y*.041));
 float exposed=north*smoothstep(.22,.74,COLOR.b+(.5-strata_signal)*.19);
 float bandcoord=(wp.y+wp.x*.065+wp.z*.046 + (patches-.5)*1.6)*.116;
 float layered=.91+.09*smoothstep(.17,.58,fract(bandcoord));
 vec3 limestone=rock*mix(vec3(.91,.88,.78),vec3(1.37,1.31,1.14),strata_signal)*layered;
 limestone+=vec3(.056,.050,.037)*exposed;
 grass *= 1.-north*.21*smoothstep(.40,.81, COLOR.b);
 vec3 hillside=mix(grass,mix(rock*vec3(.62,.67,.59),limestone,exposed),
                   max(stone,smoothstep(.11,.76,exposed)*.88));
 vec2 p=mat2(vec2(.73,.68),vec2(-.68,.73))*uv*.37;
 float broken=.57*cloud(uv*1.41)+.43*cloud(uv*3.4);
 float wet=(1.-smoothstep(4.30,4.52+broken*.64,wp.y))*smoothstep(.32,.68,COLOR.g);
 float shingle=smoothstep(.31,.96,COLOR.g+(.5-broken)*.14);
 vec3 riverbed=texture(bank_c,p).rgb*mix(vec3(.86,.85,.77),vec3(.46,.61,.55),wet);
 float road_alpha=smoothstep(.07,.82,COLOR.r+(.5-broken)*.19);
 vec3 road=mix(vec3(.23,.193,.130),earth*1.11,near_lod*.74);
 ALBEDO=mix(mix(hillside,riverbed,shingle),road,road_alpha);
 vec3 land_n=mix(vec3(.5,.5,1.),texture(ground_n,uv*.31).rgb,near_lod*(1.-stone));
 NORMAL_MAP=mix(mix(land_n,texture(bank_n,p).rgb,shingle*near_lod),texture(path_n,uv*.36).rgb,road_alpha*near_lod);
 NORMAL_MAP_DEPTH=.8;
 vec3 arm=texture(bank_arm,p).rgb;
 AO=mix(.92,arm.r,shingle*.86);
 AO_LIGHT_AFFECT=.19;
 ROUGHNESS=mix(.89,clamp(arm.g*.74+.15-wet*.37,.30,.94),shingle*(1.-road_alpha));
 SPECULAR=mix(.34,.50,wet);
 if(plunge_wet) {
   float center=mix(-43.,-34.,smoothstep(-396.,-329.,wp.z));
   float fall=(1.-smoothstep(2.5,5.6,abs(wp.x-center)))*smoothstep(-399.,-389.,wp.z)*(1.-smoothstep(-332.,-324.,wp.z));
   float rim=(1.-smoothstep(7.5,12.8,length((wp.xz-vec2(-34.,-324.))*vec2(1.,.95))))*(1.-smoothstep(94.6,98.8,wp.y));
   float damp=max(fall*.86,rim*.92);
   ALBEDO*=mix(vec3(1.),vec3(.52,.63,.58),damp);
   ROUGHNESS=mix(ROUGHNESS,.35,damp);
   SPECULAR=mix(SPECULAR,.54,damp);
 }
}
