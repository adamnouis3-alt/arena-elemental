shader_type spatial;
#include "res://landscape/weather_surface.gdshaderinc"
uniform sampler2D ground_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D path_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ground_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D path_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bank_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bank_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bank_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool north_sculpted = false;
uniform bool east_coast = false;
uniform bool levante_trail_enabled = false;
uniform sampler2D levante_trail_map : filter_linear_mipmap, repeat_disable;
uniform vec4 levante_trail_rect;

uniform bool grassy_valley = false;
uniform bool meadow_floor_detail = false;
uniform bool floor_grain_v2 = true;
uniform bool forage_moss_layer = false;
uniform bool bear_den_blend = false;
uniform vec2 bear_den_site;
uniform bool plunge_wet = false;
uniform bool ravine_polished = false;
uniform bool far_mountains = true; // --montes-base lo apaga
uniform vec2 ravine_route[13];
varying vec3 wp;
varying vec3 wn;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;wn=MODEL_NORMAL_MATRIX*NORMAL;}
// The same lattice corner must hash identically in all four neighboring cells.
// Keep the hash in integer space: sin(dot(...)) amplified GPU rounding into seams.
float hash_2(ivec2 cell){
 uvec2 p=uvec2(cell);
 uint h=(p.x*0x8da6b343u)^(p.y*0xd8163841u)^0xcb1ab31fu;
 h^=h>>16u; h*=0x7feb352du;
 h^=h>>15u; h*=0x846ca68bu;
 h^=h>>16u;
 return float(h>>8u)*(1./16777216.);
}
float cloud(vec2 p){
 ivec2 a=ivec2(floor(p));
 vec2 u=fract(p); u=u*u*(3.-2.*u);
 return mix(mix(hash_2(a),hash_2(a+ivec2(1,0)),u.x),
            mix(hash_2(a+ivec2(0,1)),hash_2(a+ivec2(1,1)),u.x),u.y);
}
// Relieve de las montañas de lejos: cárcavas en vertical sobre los ejes del mundo más bultos de roca.
float mtn_h(vec3 q,vec3 ax){
 float gx=cloud(vec2(q.z*.07,q.y*.013))*.65+cloud(vec2(q.z*.2,q.y*.035))*.35;
 float gz=cloud(vec2(q.x*.07,q.y*.013)+9.)*.65+cloud(vec2(q.x*.2,q.y*.035)+9.)*.35;
 return (gx*ax.x+gz*ax.z+cloud(q.xz*.05)*ax.y)/max(ax.x+ax.y+ax.z,.001);
}
vec3 rotated_normal(sampler2D map,vec2 uv,mat2 turn){
 vec3 n=texture(map,uv).rgb;
 return vec3(transpose(turn)*(n.xy-.5)+.5,n.z);
}
// Rendimiento: las lecturas que solo pesan en algunas zonas se saltan donde su peso es 0.
// Dentro de una rama no uniforme las derivadas se calculan fuera (textureGrad), sin costuras.
vec3 rotated_normal_g(sampler2D map,vec2 uv,vec2 gx,vec2 gy,mat2 turn){
 vec3 n=textureGrad(map,uv,gx,gy).rgb;
 return vec3(transpose(turn)*(n.xy-.5)+.5,n.z);
}
void fragment(){
 vec2 uv=wp.xz;
 vec3 n=normalize(wn);
 float patches=.65*cloud(uv*.017)+.35*cloud(uv*.105);
 float view_dist=distance(wp,CAMERA_POSITION_WORLD);
 float near_lod=1.-smoothstep(42.,170.,view_dist);
 mat2 leaf_turn=mat2(vec2(.88,.475),vec2(-.475,.88));
 mat2 trail_turn=mat2(vec2(.956,-.293),vec2(.293,.956));
 vec2 leaves=leaf_turn*uv*.31;
 vec2 tread=trail_turn*uv*.36;
 vec3 dpx=dFdx(wp), dpy=dFdy(wp);
 vec2 leaves_gx=leaf_turn*dpx.xz*.31, leaves_gy=leaf_turn*dpy.xz*.31;
 vec2 tread_gx=trail_turn*dpx.xz*.36, tread_gy=trail_turn*dpy.xz*.36;
 vec3 leaf=texture(ground_tex,leaves).rgb;
 vec3 earth=texture(path_tex,tread).rgb;
 vec3 ax=pow(abs(n),vec3(3.));ax/=ax.x+ax.y+ax.z+.001;
 vec3 rock=vec3(0.);
 float litter_cover=smoothstep(.29,.67,patches)*(1.-smoothstep(.10,.42,1.-n.y));
 vec3 meadow=mix(vec3(.082,.117,.052),vec3(.165,.174,.079),patches);
 vec3 litter=mix(vec3(.124,.091,.052),leaf*vec3(1.02,.86,.65),.36+.50*near_lod);
 vec3 grass=mix(meadow*(.88+.28*leaf.g),litter,litter_cover*.90);
 if(grassy_valley){
   float p0=length((uv-vec2(102.,385.))/vec2(96.,67.));
   float p1=length((uv-vec2(339.,376.))/vec2(90.,73.));
   float pasture=1.-smoothstep(.57,1.10,min(p0,p1));
   float pasture_patches=cloud(uv*.12);
   vec3 growing=mix(vec3(.073,.111,.044),vec3(.132,.160,.073),pasture_patches)*(.86+.26*leaf.g);
   grass=mix(grass,growing,(.19+.57*pasture)*smoothstep(.73,.98,n.y));
 }
 // Mantillo irregular y musgo bajo las copas. El sendero se compone después.
 float forest_weight=COLOR.a*smoothstep(.03,.38,n.y)*mix(.58,.93,patches);
 vec3 forest_floor=mix(leaf*vec3(.72,.60,.44),vec3(.060,.094,.045)*(.84+.30*leaf.g),.47+.31*patches);
 grass=mix(grass,forest_floor,forest_weight);
 float soil_detail=0.;
 if(meadow_floor_detail){
   // La misma copa que distribuye el sotobosque pesa el mantillo.
   float boundaries=cloud(uv*.38);
   float leaf_pocket=smoothstep(.22,.86,COLOR.a+(boundaries-.5)*.24);
   float local=(1.-smoothstep(27.,103.,view_dist));
   soil_detail=local*smoothstep(.72,.97,n.y)*(1.-smoothstep(.2,.72,COLOR.b));
   float patch_edge=smoothstep(.24,.76,.53*boundaries+.47*cloud(uv*1.83));
   vec3 moss=mix(vec3(.053,.081,.037),vec3(.113,.143,.066),patch_edge);
   vec3 loam=mix(earth*vec3(.82,.77,.60),leaf*vec3(.84,.71,.52),leaf_pocket);
   vec3 rooted=mix(loam,moss*(.80+.45*leaf.g),mix(.76,.27,leaf_pocket)*(.55+.45*patch_edge));
   grass=mix(grass,rooted,soil_detail*(.61+.16*leaf_pocket));
 }
 float stone=clamp(smoothstep(.15,.55,1.-n.y)*.86+COLOR.b*.24+smoothstep(.59,.90,patches)*.30*COLOR.b,0.,.94);
 // Caliza del paso norte. En otras laderas afloran roca y tierra mineral.
 float north = north_sculpted ? (1.-smoothstep(-230.,-124.,wp.z))*smoothstep(27.,62.,wp.y) : 0.;
 float strata_signal=cloud(vec2(uv.x*.034+wp.y*.009,uv.y*.041));
 float exposed=north*smoothstep(.22,.74,COLOR.b+(.5-strata_signal)*.19);
 float bandcoord=(wp.y+wp.x*.065+wp.z*.046)*.116+patches*.68+strata_signal*.92;
 float layer=(1.-smoothstep(.12,.35,abs(fract(bandcoord)-.5)))*(1.-smoothstep(.12,.48,fwidth(bandcoord)));
 float layered=1.-layer*.11*smoothstep(.24,.70,strata_signal);
 bool den_zone=bear_den_blend && abs(uv.x-bear_den_site.x)<76. && abs(uv.y-bear_den_site.y)<92.;
 if(stone>0. || exposed>0. || den_zone){
   // Triplanar solo donde aflora la roca; ejes con peso < 1 % no se leen.
   if(ax.x>.01) rock+=textureGrad(rock_tex,wp.zy*.17,dpx.zy*.17,dpy.zy*.17).rgb*ax.x;
   if(ax.y>.01) rock+=textureGrad(rock_tex,uv*.17,dpx.xz*.17,dpy.xz*.17).rgb*ax.y;
   if(ax.z>.01) rock+=textureGrad(rock_tex,wp.xy*.17,dpx.xy*.17,dpy.xy*.17).rgb*ax.z;
   rock/=max(.001,(ax.x>.01?ax.x:0.)+(ax.y>.01?ax.y:0.)+(ax.z>.01?ax.z:0.));
 }
 vec3 limestone=rock*mix(vec3(.91,.88,.78),vec3(1.37,1.31,1.14),strata_signal)*layered;
 limestone+=vec3(.056,.050,.037)*exposed;
 float upland=smoothstep(32.,98.,wp.y)*smoothstep(.29,.71,COLOR.b+patches*.26);
 vec3 mineral=earth*vec3(.84,.76,.63);
 // Prado alpino: la tierra mineral de altura es menos parda (más verde grisáceo) que antes.
 mineral=mix(mineral,mineral*vec3(.86,.98,.86)+vec3(0.,.012,0.),.55);
 grass=mix(grass,mineral,upland*.66);
 vec3 hillside=mix(grass,mix(rock*vec3(.62,.67,.59),limestone,exposed),
                   max(stone,smoothstep(.11,.76,exposed)*.88));
 if(den_zone){
   vec2 local=uv-bear_den_site;
   float block_noise=.54*cloud(uv*.31)+.46*cloud(uv*.86);
   float erosion=cloud(uv*.071);
   // Continuación de la caliza alrededor y por encima de la boca, no un aro pintado.
   float face=1.-smoothstep(.59,1.26,length((local+vec2(-3.,27.))/vec2(36.,43.))+(erosion-.5)*.37);
   float upstream=1.-smoothstep(-2.,7.,local.y+block_noise*3.);
   float lip=1.-smoothstep(.36,1.10,length((local+vec2(0.,8.))/vec2(20.,24.)));
   float outcrop=face*upstream*max(lip*.93,smoothstep(.28,.64,block_noise*.43+COLOR.b*.54+(1.-n.y)*1.23));
   float seam_wp=(wp.y+local.x*.064-local.y*.035)*.72+.36*block_noise;
   float crack=(1.-smoothstep(.012,.068,abs(fract(seam_wp)-.48)))*(1.-smoothstep(.09,.40,fwidth(seam_wp)));
   vec3 den_rock=mix(vec3(.146,.152,.126),vec3(.272,.250,.194),erosion);
   den_rock*=.77+.54*dot(rock,vec3(.26,.64,.10))+.19*block_noise;
   den_rock*=1.-crack*.22*smoothstep(.47,.72,block_noise);
   float talus=(1.-smoothstep(.48,1.3,length(local/vec2(22.,20.))))*smoothstep(.29,.64,block_noise);
   vec3 den_earth=mix(earth*vec3(.84,.72,.56),rock*vec3(.90,.85,.76),talus);
   hillside=mix(mix(hillside,den_earth,talus*.38),den_rock,outcrop*.96);
 }
 mat2 bank_turn=mat2(vec2(.73,.68),vec2(-.68,.73));
 vec2 p=bank_turn*uv*.37;
 float broken=.57*cloud(uv*1.41)+.43*cloud(uv*3.4);
 float wet=(1.-smoothstep(4.30,4.52+broken*.64,wp.y))*smoothstep(.32,.68,COLOR.g);
 float shingle=smoothstep(.31,.96,COLOR.g+(.5-broken)*.14);
 vec2 p_gx=bank_turn*dpx.xz*.37, p_gy=bank_turn*dpy.xz*.37;
 float road_mask=COLOR.r+(broken-.5)*.16;
 float road_alpha=smoothstep(.28,.81,road_mask);
 float shoulder=smoothstep(.12,.44,road_mask);
 vec3 road=mix(vec3(.23,.174,.115),earth*vec3(1.17,.99,.84),.48+.35*near_lod);
 float levante_track=0.;
 if(levante_trail_enabled && uv.x>levante_trail_rect.x && uv.y>levante_trail_rect.y
    && uv.x<levante_trail_rect.x+levante_trail_rect.z && uv.y<levante_trail_rect.y+levante_trail_rect.w) {
   vec2 track_uv=(uv-levante_trail_rect.xy)/levante_trail_rect.zw;
   float path_texel=texture(levante_trail_map,track_uv).r;
   float dry_mask=smoothstep(.15,.43,wp.y)*(1.-smoothstep(.25,.55,COLOR.g));
   levante_track=smoothstep(.37,.84,path_texel+(broken-.5)*.11)*dry_mask;
   road=mix(road,mix(vec3(.238,.181,.122),earth*vec3(1.29,1.08,.88),.51+.25*near_lod),
       levante_track*(1.-road_alpha*.86));
   shoulder=max(shoulder,smoothstep(.17,.61,path_texel)*dry_mask*.83);
   road_alpha=max(road_alpha,levante_track);
 }

 if(ravine_polished && wp.x > -158. && wp.x < -43. && wp.z > -410. && wp.z < -289.) {
   float dist=1000.;
   for(int i=1;i<13;i++){
     vec2 a=ravine_route[i-1], b=ravine_route[i];
     vec2 d=b-a;
     float t=clamp(dot(uv-a,d)/dot(d,d),0.,1.);
     dist=min(dist,length(uv-a-d*t));
   }
   // Barro pisado y grava dispersa en los bordes del hombro occidental.
   float edge=dist+(broken-.5)*.92;
   float spur=(1.-smoothstep(.66,1.47,edge))*(.69+.24*broken);
   shoulder=max(shoulder,(1.-smoothstep(1.26,2.45,edge))*.91);
   road_alpha=max(road_alpha,spur);
 }
 float wet_bank=shingle*(1.-smoothstep(.42,.88,road_alpha));
 float grit=shoulder*(.66+.30*broken)*(1.-shingle*.80);
 bool coast_zone=east_coast && wp.x>718. && wp.z>344. && wp.z<654.;
 float bank_w=max(wet_bank,grit);
 vec3 gravel=vec3(0.);
 if(bank_w>0. || coast_zone) gravel=textureGrad(bank_c,p,p_gx,p_gy).rgb;
 vec3 riverbed=gravel*mix(vec3(.87,.80,.68),vec3(.45,.60,.54),wet);
 vec3 grit_color=mix(gravel*vec3(1.02,.90,.75),earth*vec3(.90,.77,.62),.27+.31*patches);
 ALBEDO=mix(mix(mix(hillside,riverbed,wet_bank),grit_color,grit),road,road_alpha);
 float coast_blend=0.0;
 if(coast_zone){
   float sea_arc=pow(max(0.,cos((wp.z-493.)*.0127)),1.28);
   float coast_line=794.-sea_arc*34.+sin(wp.z*.052)*3.1+sin(wp.z*.086+.74)*1.8;
   float belt=smoothstep(348.,421.,wp.z)*(1.-smoothstep(579.,648.,wp.z));
   coast_blend=belt*smoothstep(coast_line-27.,coast_line-1.,wp.x)*(1.-smoothstep(2.8,5.1,wp.y));
   float sand_wet=(1.-smoothstep(-.16,.33,wp.y+(broken-.5)*.24));
   float grit_patch=smoothstep(.29,.78,broken);
   vec3 sand=mix(earth*vec3(1.06,1.00,.84),gravel*vec3(1.03,.921,.74),(.22+.46*grit_patch));
   sand*=mix(vec3(1.),vec3(.61,.70,.70),sand_wet*.68);
   ALBEDO=mix(ALBEDO,sand,coast_blend*(1.-road_alpha));
 }
 // Montañas vistas de lejos (más de ~120 m y por encima del fondo del valle): sin esto las laderas lejanas solo
 // mostraban la tierra mineral de cerca y parecían dunas. Prado alpino verde oliva abajo, roca gris en estratos en
 // lo empinado y alto, y cárcavas a favor de la pendiente. El suelo que se pisa de cerca no cambia.
 if(far_mountains){
   float mw=smoothstep(55.,230.,view_dist)*smoothstep(18.,50.,wp.y)*(1.-road_alpha)*(1.-coast_blend)*(1.-north*.75);
   if(mw>.001){
     // cárcavas: ruido estirado en vertical sobre los ejes del mundo (con la dirección de la pendiente salían remolinos)
     float gully=mtn_h(wp,ax);
     float rib=smoothstep(.25,.75,gully);
     float steep=smoothstep(.12,.50,1.-n.y);
     float high=smoothstep(55.,150.,wp.y);
     // manchas de roca por ruido: la foto de roca estirada a esta escala parecía vetas de madera
     float blot=.5*cloud(uv*.045+wp.y*.02)+.3*cloud(uv*.13-wp.y*.05)+.2*cloud(uv*.4);
     vec3 big=vec3(.3+.5*blot);
     // estratos rotos: bandas suaves que se cortan donde manda el ruido (no curvas de nivel)
     // solo en roca empinada y en tramos cortos (si no, salían vetas como curvas de nivel)
     float sband=fract(wp.y*.05+cloud(uv*.03)*1.2);
     float strata=1.-.08*smoothstep(.35,.5,sband)*(1.-smoothstep(.5,.65,sband))*smoothstep(.55,.8,cloud(uv*.035+3.))*steep;
     // valores oscuros a propósito: las laderas al sol se quemaban a beige con el tonemap fílmico
     vec3 crag=mix(vec3(.14,.15,.16),vec3(.25,.25,.25),cloud(uv*.014))*(.62+.75*dot(big,vec3(.3,.59,.11)))*strata;
     float meadow_tone=cloud(uv*.009+7.);
     vec3 alpine=mix(vec3(.040,.075,.035),vec3(.085,.120,.055),meadow_tone);
     alpine=mix(alpine,vec3(.13,.11,.075),smoothstep(.6,.9,cloud(uv*.03))*.45); // claros de tierra
     float rocky=clamp(steep*1.25+high*.55+(rib-.5)*.55-.18,0.,1.);
     vec3 mount=mix(alpine,crag,rocky);
     mount*=mix(.70,1.10,rib); // la sombra de las cárcavas rompe las laderas lisas
     mount*=vec3(.94,.97,1.03); // perspectiva aérea: algo más frío
     ALBEDO=mix(ALBEDO,mount,mw*.92);
     // forma: la luz se dobla por crestas y cárcavas (la malla de lejos es lisa y parecían conos)
     // gradiente del relieve en la superficie a partir de las derivadas de pantalla (Mikkelsen): antes eran 3 lecturas
     // más de mtn_h por píxel (~4 ms en una GPU integrada); de lejos un píxel ya mide metros y se ve igual
     vec3 r1=cross(dpy,n), r2=cross(n,dpx);
     float det=dot(dpx,r1);
     vec3 grad=(dFdx(gully)*r1+dFdy(gully)*r2)/(abs(det)>1e-6?det:1e-6);
     vec3 bent=normalize(n-grad*14.*mw*(.35+.65*steep));
     NORMAL=normalize((VIEW_MATRIX*vec4(bent,0.)).xyz);
   }
 }
 // Nieve en las cimas del relieve nuevo (no en la caliza del paso norte): por encima de ~118 m, en laderas suaves.
 {
   // Algunos macizos son nevados (línea a ~86 m) y otros solo tienen cimas blancas (~140 m).
   float massif=smoothstep(.40,.60,cloud(uv*.0042));
   float snow_line=mix(140.,86.,massif)+(patches-.5)*22.+(1.-n.y)*30.;
   float snow=smoothstep(snow_line,snow_line+22.,wp.y)*smoothstep(.40,.74,n.y)*(1.-north)*(1.-road_alpha)*(1.-coast_blend);
   ALBEDO=mix(ALBEDO,vec3(.86,.89,.93),snow*.88);
 }

 // Relieve de cerca: a más de 170 m (near_lod=0) ningún mapa de normales pesa.
 vec3 land_n=vec3(.5,.5,1.);
 vec3 dirt_n=vec3(.5,.5,1.);
 vec3 bank_nm=vec3(.5,.5,1.);
 if(near_lod>0.){
   float land_w=near_lod*(1.-stone)*(1.-upland*.72);
   if(land_w>0.) land_n=mix(land_n,rotated_normal_g(ground_n,leaves,leaves_gx,leaves_gy,leaf_turn),land_w);
   float soil_w=meadow_floor_detail?soil_detail*(1.-stone)*(1.-smoothstep(.15,.55,COLOR.a))*.34:0.;
   float dirt_w=upland*near_lod*(1.-stone)*.55;
   if(dirt_w>0. || soil_w>0. || road_alpha>0.){
     dirt_n=rotated_normal_g(path_n,tread,tread_gx,tread_gy,trail_turn);
     land_n=mix(land_n,dirt_n,dirt_w);
     land_n=mix(land_n,dirt_n,soil_w);
   }
   if(bank_w>0.) bank_nm=rotated_normal_g(bank_n,p,p_gx,p_gy,bank_turn);
 }
 NORMAL_MAP=mix(mix(land_n,bank_nm,bank_w*near_lod),dirt_n,road_alpha*near_lod*.68);
 NORMAL_MAP_DEPTH=mix(.8,.60,coast_blend);
 vec3 arm=vec3(.92,.89,0.);
 if(bank_w>0.) arm=textureGrad(bank_arm,p,p_gx,p_gy).rgb;
 AO=mix(.92,arm.r,max(wet_bank,grit)*.86);
 AO_LIGHT_AFFECT=.19;
 ROUGHNESS=mix(mix(.89,clamp(arm.g*.74+.15-wet*.37,.30,.94),wet_bank),.79+broken*.10,road_alpha);
 ROUGHNESS=mix(ROUGHNESS,.83,coast_blend*.61);
 SPECULAR=mix(.34,.50,wet);
 if(floor_grain_v2 && meadow_floor_detail){
   // A second, metre-scale reading of the source soil texture, not screen sharpen.
   // Preserve the main trail silhouette and omit the existing water, sand and rock layers.
   float unit=length(fwidth(uv));
   float near_grain=(1.-smoothstep(8.,31.,view_dist))*(1.-smoothstep(.012,.068,unit));
   float dry=(1.-smoothstep(.19,.62,wet_bank))*(1.-coast_blend);
   float ground_mask=near_grain*dry*(1.-smoothstep(.36,.86,stone))*
       smoothstep(.57,.84,n.y)*(1.-smoothstep(.25,.84,road_alpha));
   vec2 crumb_uv=leaf_turn*uv*1.04+vec2(.31,.67);
   vec2 crumb_dx=dFdx(crumb_uv);
   vec2 crumb_dy=dFdy(crumb_uv);
   if(ground_mask>.002){
     float grit_pockets=smoothstep(.40,.73,broken*.63+patches*.37);
     float tread_mix=smoothstep(.17,.79,road_alpha);
     vec3 crumb=textureGrad(ground_tex,crumb_uv,crumb_dx,crumb_dy).rgb;
     float height=dot(crumb,vec3(.2126,.7152,.0722));
     float grains=clamp(height-.118,-.09,.22);
     float creases=smoothstep(.043,.124,height);
     float pocket=ground_mask*mix(.56,1.,grit_pockets)*mix(1.,.51,tread_mix);
     vec3 parent_soil=ALBEDO;
     vec3 leaf_loam=crumb*mix(vec3(.85,.76,.62),vec3(.69,.78,.62),.44*(1.-grit_pockets));
     float blend=pocket*mix(.30,.52,grit_pockets)*mix(1.,.35,tread_mix);
     ALBEDO=mix(parent_soil,leaf_loam,blend)*clamp(1.+pocket*grains*1.45,.82,1.18);
     if(forage_moss_layer && grassy_valley){
       // Match the native grass colony field without drawing faux blades on the soil.
       // Damp soil beneath patches takes on an irregular moss/litter mix.
       float wrinkle=.12*sin(dot(uv,vec2(.27,.41)))+.09*sin(dot(uv,vec2(.44,-.17)));
       float bands=.55*sin(dot(uv,vec2(.143,.28))+wrinkle*3.)+
           .45*cos(dot(uv,vec2(.291,-.102))+wrinkle);
       float clumps=.57*sin(dot(uv,vec2(.61,.76)))+
           .43*cos(dot(uv,vec2(1.10,-.33))+wrinkle);
       float patch=smoothstep(-.40,.64,bands+.38*clumps+.23*(broken-.5));
       float clearing=smoothstep(27.,35.,distance(uv,vec2(-380.,76.)));
       float intact=dry*clearing*(1.-smoothstep(.10,.36,COLOR.b))*(1.-smoothstep(.10,.33,road_alpha));
       float spread=ground_mask*intact*patch*(.40+.20*creases)*mix(1.,.61,COLOR.a);
       vec3 moss=mix(vec3(.035,.047,.021),vec3(.113,.135,.064),smoothstep(.053,.21,height));
       ALBEDO=mix(ALBEDO, moss, spread);
     }
     vec3 crumb_n=textureGrad(ground_n,crumb_uv,crumb_dx,crumb_dy).rgb;
     vec2 micro=transpose(leaf_turn)*(crumb_n.xy-.5);
     NORMAL_MAP.xy=clamp(NORMAL_MAP.xy+micro*pocket*.63,vec2(.075),vec2(.925));
     AO*=1.-pocket*(1.-creases)*.14;
     ROUGHNESS=clamp(ROUGHNESS+pocket*(.039-.15*grains),.31,.98);
   }
 }
 if(plunge_wet) {
   float center=mix(-43.,-34.,smoothstep(-396.,-329.,wp.z));
   float fall=(1.-smoothstep(2.5,5.6,abs(wp.x-center)))*smoothstep(-399.,-389.,wp.z)*(1.-smoothstep(-332.,-324.,wp.z));
   float rim=(1.-smoothstep(7.5,12.8,length((wp.xz-vec2(-34.,-324.))*vec2(1.,.95))))*(1.-smoothstep(94.6,98.8,wp.y));
   float damp=max(fall*.86,rim*.92);
   ALBEDO*=mix(vec3(1.),vec3(.52,.63,.58),damp);
   ROUGHNESS=mix(ROUGHNESS,.35,damp);
   SPECULAR=mix(SPECULAR,.54,damp);
 }
 // Clima (weather_surface.gdshaderinc): tierra mojada, charcos que reflejan el cielo con sus ondas y nieve que cuaja.
 // el lecho del río (nivel 0) y el del lago (0,706) ya están bajo el agua
 float wx_lev=distance(wp.xz,vec2(-104.,363.))<56. ? .60 : -.08;
 float wx_out=smoothstep(wx_lev-.14,wx_lev+.06,wp.y);
 if(wx_out>.01 && (wx_wet>.01 || wx_snow>.01)){
   float soak=wx_wet*(1.-.35*stone)*wx_out;
   ALBEDO*=mix(vec3(1.),vec3(.50,.52,.55),soak);
   ROUGHNESS=mix(ROUGHNESS,mix(.42,.30,road_alpha),soak*.85);
   SPECULAR=mix(SPECULAR,.5,soak);
   // Los charcos salen en lo llano, en las hoyas del ruido, y antes en el camino pisado.
   float hollow=wx_f(wp.xz*.42)+.10*wx_n(wp.xz*3.1)+.05*road_alpha;
   float level=mix(1.,.625,smoothstep(.30,1.,wx_wet));
   float pud=smoothstep(level,level+.07,hollow)*smoothstep(.955,.992,n.y)*(1.-smoothstep(40.,95.,view_dist))*(1.-stone)*smoothstep(wx_lev+.06,wx_lev+.25,wp.y);
   if(pud>.002){
     ALBEDO=mix(ALBEDO,ALBEDO*vec3(.42,.40,.38),pud);
     ROUGHNESS=mix(ROUGHNESS,.035,pud);
     SPECULAR=mix(SPECULAR,.62,pud);
     AO=mix(AO,1.,pud);
     vec2 rs=wx_rings(wp.xz,view_dist)*.16+(vec2(wx_n(wp.xz*5.+wx_time*1.3),wx_n(wp.xz*5.-wx_time*1.1))-.5)*.05*wx_wind.z;
     NORMAL_MAP=mix(NORMAL_MAP,vec3(.5+clamp(rs.x,-.4,.4),.5-clamp(rs.y,-.4,.4),1.),pud);
   }
   float sno=wx_snow_at(wp,n.y)*wx_out;
   if(sno>.002){
     float drift=wx_f(wp.xz*.33+wx_wind.xy*.4);
     float grain=wx_n(wp.xz*38.)*(1.-smoothstep(5.,18.,view_dist));
     ALBEDO=mix(ALBEDO,vec3(.70,.745,.80)*(.80+.22*drift+.06*grain),sno);
     float sparkle=step(.985,wx_h(floor(wp.xz*70.)+floor(VIEW.xy*24.)))*(1.-smoothstep(3.,14.,view_dist));
     ROUGHNESS=mix(ROUGHNESS,mix(.80,.22,sparkle),sno);
     SPECULAR=mix(SPECULAR,mix(.35,.9,sparkle),sno);
     vec2 sl=vec2(wx_f(wp.xz*1.1+vec2(.12,0.))-wx_f(wp.xz*1.1-vec2(.12,0.)),wx_f(wp.xz*1.1+vec2(0.,.12))-wx_f(wp.xz*1.1-vec2(0.,.12)))*(1.-smoothstep(12.,45.,view_dist));
     NORMAL_MAP=mix(NORMAL_MAP,vec3(.5-sl.x*.9,.5+sl.y*.9,1.),sno*.9);
     AO=mix(AO,1.,sno*.7);
   }
 }
}
