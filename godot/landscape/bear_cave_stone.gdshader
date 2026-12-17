shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D stone_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D lichen_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D stones_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D mineral_height : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D loam_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec2 site;
uniform bool loose_scree = false;
varying vec3 wp;
varying vec3 wn;

float hash2(ivec2 cell) {
	uvec2 p=uvec2(cell);
	uint h=(p.x*0x8da6b343u)^(p.y*0xd8163841u)^0xa51eead7u;
	h^=h>>16u; h*=0x7feb352du; h^=h>>15u; h*=0x846ca68bu; h^=h>>16u;
	return float(h>>8u)*(1.0/16777216.0);
}
float noise2(vec2 uv) {
	ivec2 c=ivec2(floor(uv));
	vec2 f=fract(uv); f=f*f*(3.0-2.0*f);
	return mix(mix(hash2(c),hash2(c+ivec2(1,0)),f.x),mix(hash2(c+ivec2(0,1)),hash2(c+ivec2(1,1)),f.x),f.y);
}
vec3 triplanar(sampler2D tex,vec3 p,vec3 w) {
	return texture(tex,p.zy).rgb*w.x+texture(tex,p.xz).rgb*w.y+texture(tex,p.xy).rgb*w.z;
}
void vertex() {
	wp=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	wn=MODEL_NORMAL_MATRIX*NORMAL;
}
void fragment() {
	vec3 n=normalize(wn);
	vec3 weight=pow(abs(n),vec3(3.4)); weight/=max(.001,weight.x+weight.y+weight.z);
	vec2 local=wp.xz-site;
	vec3 p=vec3(local.x,wp.y,local.y);
	vec3 broad=triplanar(stone_tex,p*.63,weight);
	vec3 mineral=triplanar(lichen_tex,p*.84,weight);
	vec3 chips=triplanar(stones_tex,p*1.83,weight);
	// Sub-centimetre calcite pores and millimetre spalls are mapped in world metres.
	// Hardware mips handle the projection; the derivative footprint also fades their bump.
	vec3 dp=p*4.9;
	float grain=texture(mineral_height,dp.zy+vec2(.18,.51)).r*weight.x+
		texture(mineral_height,dp.xz+vec2(.49,.12)).r*weight.y+
		texture(mineral_height,dp.xy+vec2(.67,.34)).r*weight.z;
	float pixel=max(length(dFdx(wp)),length(dFdy(wp)));
	float lod=(1.0-smoothstep(.009,.036,pixel))*(1.0-smoothstep(8.0,23.0,length(VERTEX)));
	float gr=dot(chips,vec3(.2126,.7152,.0722));
	float cal=dot(broad,vec3(.2126,.7152,.0722));
	float vein_noise=noise2(local*.66+wp.y*vec2(.57,-.72));
	float bedrock=noise2(local*1.17+wp.y*vec2(-.43,1.31));
	float weather=noise2(local*.247+wp.y*vec2(.321,.149));
	float chips_fine=noise2(local*3.79+wp.y*vec2(2.62,-1.69));
	float ground=loose_scree ? 0.0 : smoothstep(.6,.95,COLOR.a);
	float debris_inside=(1.0-smoothstep(2.6,4.7,abs(local.x-.95)))*smoothstep(.85,10.4,-local.y);
	float deep=loose_scree ? debris_inside : COLOR.b;
	// Real cliff texture breaks up the wall instead of contour lines tied
	// to sin/phase isolines on the curved vault.
	float coarse=noise2(local*.074+vec2(wp.y*.19,wp.y*.114));
	float crevices=1.0-smoothstep(.041,.122,cal);
	float fracture=crevices*smoothstep(.33,.72,bedrock*.42+weather*.35+coarse*.32)*(1.0-ground);
	// Non-periodic mineral blooms. Real flutes now belong to the vault mesh;
	// shading gets no pinstriped ribs or overlapping surface decals.
	float sideways=mix(local.y,local.x,smoothstep(.22,.74,abs(n.z)));
	vec2 drift=vec2(sideways*1.14+wp.y*.13,wp.y*.28+local.y*.091);
	float scale_guard=1.0-smoothstep(.24,.76,max(fwidth(drift.x),fwidth(drift.y)));
	float deposit_noise=noise2(drift)*scale_guard+.46*(1.0-scale_guard);
	float flowstone=smoothstep(.46,.79,deposit_noise*.56+weather*.27+coarse*.28)*deep*
		(1.0-ground)*smoothstep(.06,.68,1.0-max(0.0,n.y));
	float crumb=smoothstep(.23,.77,cal*.63+gr*.28+chips_fine*.24);
	float wet=smoothstep(.41,.78,COLOR.g*.38+vein_noise*.46+flowstone*.32-bedrock*.107)*deep;
	float hollows=smoothstep(.34,.67,bedrock*.38+weather*.43+coarse*.26);
	float quartz=smoothstep(.21,.76,weather*.51+COLOR.r*.27+crumb*.37);
	vec3 limestone=mix(vec3(.185,.191,.179),vec3(.437,.382,.294),quartz);
	limestone*=.71+.51*cal+.44*crumb;
	limestone=mix(limestone,mineral*vec3(1.05,.95,.77),.17+.31*bedrock);
	limestone*=.79+.24*hollows;
	limestone*=1.0-fracture*.16;
	vec3 deposit=mix(vec3(.26,.205,.152),vec3(.47,.395,.285),.36+deposit_noise*.33+cal*.23);
	limestone=mix(limestone,deposit*(.74+.45*crumb),flowstone*.54);
	float moss=smoothstep(.51,.77,vein_noise*.42+gr*.24+COLOR.g*.19+weather*.24)*smoothstep(.12,.79,n.y)*(1.0-deep);
	limestone=mix(limestone,vec3(.100,.133,.058)*(.68+cal),moss*.71);
	vec3 loam=texture(loam_tex,local*.46).rgb*vec3(.87,.75,.53);
	vec3 silt=mix(loam,chips*vec3(.69,.61,.48),.43+vein_noise*.28);
	vec3 shade=mix(vec3(1.),vec3(.36,.43,.48),deep*(.68+.21*wet));
	vec3 floor_shade=mix(vec3(1.),vec3(.46,.51,.55),deep*(.78+.17*wet));
	float grains=(grain-.53)*lod*(1.0-ground);
	// Mineral exposure and pores share height, pigment and roughness instead of image sharpening.
	limestone*=1.0+grains*.71;
	limestone=mix(limestone,limestone*vec3(1.12,1.03,.86),smoothstep(.56,.74,grain)*lod*(1.0-ground)*.52);
	ALBEDO=mix(limestone*shade,silt*floor_shade,ground);
	AO=clamp(.97-deep*.54-.08*fracture-.10*ground+.07*hollows,.26,1.);
	AO_LIGHT_AFFECT=mix(.08,.38,ground);
	ROUGHNESS=clamp(mix(.91-.03*ground,.39,wet*.85+flowstone*.13)+grains*.21,.34,.97);
	SPECULAR=mix(.32,.54,wet);
	float h=cal*.022+gr*.026+chips_fine*.008-fracture*.004+
		flowstone*(.013+.011*deposit_noise);
	vec3 dx=dFdx(VERTEX); vec3 dy=dFdy(VERTEX);
	vec3 sx=cross(dy,NORMAL); vec3 sy=cross(NORMAL,dx);
	float area=dot(dx,sx);
	vec3 grad=(sx*dFdx(h)+sy*dFdy(h))*sign(area)/max(abs(area),.000001);
		vec3 micro=(sx*dFdx(grain)+sy*dFdy(grain))*sign(area)/max(abs(area),.000001);
	micro*=.0045*lod*(1.0-ground);
	NORMAL=normalize(NORMAL-grad*min(1.0,.63/max(length(grad),.001))-micro*min(1.0,.40/max(length(micro),.001)));
}
