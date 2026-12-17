shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D coats : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 flash : source_color = vec4(0.0, 0.0, 0.0, 1.0);
varying vec3 rest_pos;
varying float mane_mask;
uniform bool hide_refined = true;

float hash2(ivec2 cell) {
	uvec2 p=uvec2(cell);
	uint h=p.x*0x8da6b343u^p.y*0xd8163841u^0x9be41245u;
	h^=h>>16u; h*=0x7feb352du; h^=h>>15u;
	h*=0x846ca68bu; h^=h>>16u;
	return float(h>>8u)*(1.0/16777216.0);
}
float grain(vec2 uv) {
	ivec2 cell=ivec2(floor(uv));
	vec2 f=fract(uv);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash2(cell),hash2(cell+ivec2(1,0)),f.x),
	           mix(hash2(cell+ivec2(0,1)),hash2(cell+ivec2(1,1)),f.x),f.y);
}
void vertex() {
	// Stable rest-space coordinates: the pelage does not swim when the bones move.
	rest_pos = vec3((COLOR.r - 0.5) * 1.5, UV2.x, UV2.y);
	mane_mask = COLOR.g;
}
void fragment() {
	vec3 painted=texture(coats,UV).rgb;
	vec3 p=rest_pos;
	// Ollares y comisura pintados sobre el propio cuero: no hay calcomanía
	// que se separe de la cara ni borde circular que atraviese la piel.
	float cheek=smoothstep(.017,.041,abs(p.x));
	float nose_zone=smoothstep(1.425,1.565,-p.z)*(1.0-smoothstep(1.311,1.407,p.y));
	vec2 snout=p.yz-vec2(1.320,-1.552);
	vec2 crease=vec2(dot(snout,vec2(.80,-.60)),dot(snout,vec2(-.60,-.80)));
	float nr=length(vec2(crease.x/.037,(crease.y-.005*sin(crease.x*83.))/.016));
	float pit=(1.0-smoothstep(.48,1.03,nr))*cheek;
	float pit_core=(1.0-smoothstep(.14,.81,nr))*cheek;
	float hood=smoothstep(.61,.91,nr)*(1.0-smoothstep(.95,1.35,nr))*smoothstep(-.02,.010,crease.x)*cheek;
	float along=clamp((p.z+1.589)/.139,0.,1.);
	float lips_line=1.250+.034*along-.007*sin(along*3.1416);
	float lips=(1.0-smoothstep(.0012,.0048,abs(p.y-lips_line)))*
		(smoothstep(-1.605,-1.58,p.z)*(1.0-smoothstep(-1.48,-1.45,p.z)))*mix(.53,1.0,cheek);
	vec2 ear_uv=vec2((abs(p.x)-(.059-.19*(p.y-1.762)))/.025,(p.y-1.771)/.047);
	float ear=(1.0-smoothstep(.49,1.07,length(ear_uv)))*
		smoothstep(1.335,1.366,-p.z)*smoothstep(1.726,1.76,p.y);
	float eyelid=exp(-dot(vec2((p.z+1.374)/.062,(p.y-1.599+(p.z+1.374)*.31)/.036),
		vec2((p.z+1.374)/.062,(p.y-1.599+(p.z+1.374)*.31)/.036)))*smoothstep(.049,.084,abs(p.x));
	float hoof=1.0-smoothstep(.04,.135,p.y);
	float hard=max(nose_zone,hoof);
	// La segunda celda del atlas 3×2 es el alazán. Conserva lucero y calcetín blancos.
	ivec2 coat_cell=ivec2(floor(clamp(UV,vec2(.0001),vec2(.9999))*vec2(3.,2.)));
	float chestnut=float(coat_cell.x==1 && coat_cell.y==0);
	float white_coat=float(coat_cell.x==1 && coat_cell.y==1);
	float black_coat=float(coat_cell.x==0 && coat_cell.y==1);
	float lightness=dot(painted,vec3(.2126,.7152,.0722));
	float chroma=max(painted.r-max(painted.g,painted.b),0.);
	float chestnut_tone=chestnut*smoothstep(.02,.12,chroma)*(1.0-smoothstep(.48,.78,lightness));
	vec2 surface=vec2(p.z + abs(p.x)*.42, p.y + p.x*.31);
	float mot=grain(surface*vec2(10.,15.))*.61+grain(surface*vec2(25.,31.))*.39;
	// Fibras finas y estables: siguen el flanco, giran hacia abajo en hombro y anca.
	vec2 flow=vec2(surface.x + p.y*.19,surface.y + .078*sin(p.z*4.8));
	if(hide_refined){
		float leg=1.-smoothstep(.38,1.30,p.y);
		float shoulder=smoothstep(.57,1.10,abs(p.z))*smoothstep(.89,1.42,p.y);
		flow.y+=flow.x*(.096*leg-.064*shoulder);
		flow.x+=abs(p.x)*.49*shoulder;
	}
	vec2 hair_uv=flow*vec2(98.,274.);
	float footprint=max(fwidth(hair_uv.x),fwidth(hair_uv.y));
	float visible=1.0-smoothstep(.32,1.18,footprint);
	float hair=0.;
	// The hair grain has no visible contribution once smaller than a pixel.
	if(!hide_refined || visible>.002){
		hair=(grain(hair_uv)-.5)*visible*(1.0-hard*.72);
	}
	float coat_wet=.29+chestnut*.13+black_coat*.10-white_coat*.11;
	float sweat=(grain(surface*vec2(3.1,4.7))*.65+grain(surface*vec2(8.7,9.3))*.35);
	float damp=coat_wet*smoothstep(.32,.68,sweat)*(.65+.35*smoothstep(1.05,1.66,p.y))*(1.0-hard);
	vec3 tinted=mix(painted,vec3(lightness)*vec3(1.12,.97,.85),.10+chestnut_tone*.55);
	tinted*=1.0-chestnut_tone*.19-damp*.08;
	float pores_vis=1.0-smoothstep(.25,1.02,max(fwidth(p.z)*432.,fwidth(p.y)*517.));
	float follicles=0.;
	if(!hide_refined || nose_zone*pores_vis>.002){
		follicles=smoothstep(.77,1.0,grain(vec2(p.z*432.,p.y*517.)))*nose_zone*pores_vis;
	}
	// Moteado suave de cuero en el morro; piel interna de oreja cálida, sin resplandor.
	tinted=mix(tinted,tinted*vec3(.69,.69,.74)*mix(.83,1.06,mot),nose_zone*.76);
	tinted=mix(tinted,tinted*vec3(.64,.53,.49),ear*.84);
	tinted*=1.0-eyelid*.21-follicles*.21;
	tinted=mix(tinted,tinted*vec3(.22,.19,.19),max(pit*.95,lips*.68));
	tinted*=1.0-pit_core*.66+hood*.12;
	float flank=smoothstep(.86,1.24,p.y)*(1.-smoothstep(1.48,1.61,p.y))*
		smoothstep(.10,.19,abs(p.x))*(1.-nose_zone);
	float nap=0.;
	if(hide_refined){
		// Broad groups of short hairs carry the direction of the coat at medium distance.
		vec2 nap_uv=flow*vec2(21.,78.);
		float nap_size=max(fwidth(nap_uv.x),fwidth(nap_uv.y));
		float nap_vis=1.-smoothstep(.38,1.18,nap_size);
		if(nap_vis>.002){
			nap=(grain(nap_uv)-.5)*nap_vis*(1.-hard);
		}
	}
	ALBEDO=tinted*(.946+.103*mot+hair*.17);
	if(hide_refined){
		// Subtle warm undercoat through the fine top coat, not another painted stripe.
		ALBEDO*=mix(vec3(1.),vec3(1.034,.992,.953),flank*(.30+.54*mot));
		float glossy_coat=(1.-hard)*(1.-white_coat*.62);
		float grain_strength=(.10+.18*flank)*glossy_coat;
		ALBEDO*=1.+grain_strength*hair+(.08+.06*flank)*nap;
		// Dark guard hairs over the shorter undercoat. Markings stay in the atlas.
		float pigment=smoothstep(.30,.70,mot)*glossy_coat*flank;
		ALBEDO=mix(ALBEDO,ALBEDO*vec3(.945,.930,.912),pigment*.65);
	}
	METALLIC=0.0;
	ROUGHNESS=clamp(.83+(mot-.5)*.11+hair*.07-nap*.05 - damp*.24 - hoof*.19+ .05*mane_mask
		- nose_zone*.085 - pit*.21 + ear*.045,.48,.94);
	SPECULAR=.16+damp*.12+hoof*.07+pit*.06;
	AO=clamp(.93+mot*.095-.095*mane_mask-pit_core*.14-ear*.045,.72,1.0);
	AO_LIGHT_AFFECT=.16;
	// Relieve al acercarse; se amortigua antes de que aparezca muaré.
	float bump=hair*(hide_refined ? mix(.0055,.0085,flank*(1.-hard)) : .0055) + hood*.0016 - pit*.0028 - follicles*.0008;
	vec3 dx=dFdx(VERTEX), dy=dFdy(VERTEX);
	vec3 sx=cross(dy,NORMAL), sy=cross(NORMAL,dx);
	float area=dot(dx,sx);
	vec3 grad=(sx*dFdx(bump)+sy*dFdy(bump))*sign(area)/max(abs(area),.000001);
	NORMAL=normalize(NORMAL-grad*min(1.0,.16/max(length(grad),.001)));
	EMISSION=flash.rgb;
}
