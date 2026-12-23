shader_type spatial;
render_mode diffuse_burley;
#include "res://landscape/weather_surface.gdshaderinc"
uniform sampler2D caliza : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D granalla : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
instance uniform float relief_height = 0.0;
varying float local_height;
varying vec3 wp;
varying vec3 wn;

float hash2(ivec2 cell) {
	uvec2 p=uvec2(cell);
	uint h=p.x*0x8da6b343u^p.y*0xd8163841u^0x8b61eea7u;
	h^=h>>16u; h*=0x7feb352du; h^=h>>15u;
	h*=0x846ca68bu; h^=h>>16u;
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
	local_height=VERTEX.y;
}
void fragment() {
	vec3 n=normalize(wn);
	vec3 w=pow(abs(n),vec3(3.3)); w/=max(w.x+w.y+w.z, .001);
	vec3 surface=triplanar(caliza,wp*.67,w);
	vec3 fine=triplanar(granalla,wp*2.24,w);
	float stone=dot(surface,vec3(.2126,.7152,.0722));
	float grain=dot(fine,vec3(.2126,.7152,.0722));
	// Long-wavelength slabs, mid-scale mottling and a darker, rough weather rind.
	float mid=noise2(wp.xz*.78+wp.y*vec2(.51,-.71));
	float broad=noise2(wp.xz*.153+wp.y*vec2(-.106,.215));
	float grain_deep=noise2(wp.xz*1.83+wp.y*vec2(.97,-.46));
	float field=.58*broad+.27*mid+.15*grain_deep;
	float phase=wp.x*.51+wp.z*.24+wp.y*.75+(broad-.5)*1.48;
	float offset=(mid-.5)*.51+(grain_deep-.5)*.14;
	float seam=abs(fract(phase+offset)-.505);
	float seam_width=mix(.035,.105,smoothstep(.22,.74,grain_deep*.73+stone*.40));
	float focus=1.0-smoothstep(.12,.55,fwidth(phase+offset));
	float fissure=(1.0-smoothstep(seam_width*.14,seam_width,seam))*focus;
	fissure*=smoothstep(.35,.76,.55*mid+.43*broad+.29*grain_deep);
	float clast=wp.x*.36-wp.z*.40+wp.y*.36+broad*.74+mid*.28;
	float chip=(1.0-smoothstep(.03,.125,abs(fract(clast)-.42)))*(1.0-smoothstep(.12,.54,fwidth(clast)));
	chip*=smoothstep(.53,.81,field*.55+grain_deep*.56);
	float quartz=smoothstep(.44,.67,field*.64+stone*.30+COLOR.b*.24);
	float dark_grain=smoothstep(.37,.71,mid*.44+grain_deep*.31+grain*.32);
	float base=relief_height>.10 ? (1.0-smoothstep(.03,.53,local_height/relief_height)) : .42;
	float tide=(1.0-smoothstep(.18,1.43,wp.y+mid*.33))*(.48+.38*COLOR.g);
	float salt=smoothstep(.55,.78,.42*mid+.30*broad+.26*grain)*smoothstep(.23,.89,n.y)*(1.0-base*.62);
	vec3 bed=mix(vec3(.18,.198,.193),vec3(.39,.340,.259),quartz);
	bed*=mix(.66,1.12,dark_grain)*(.74+.31*stone+.21*grain);
	bed=mix(bed,surface*vec3(.59,.61,.58),.24+.19*field);
	bed*=1.0-fissure*.37-chip*.26;
	bed=mix(bed,vec3(.49,.48,.37)*(.75+grain*.45),salt*.37);
	vec3 damp=mix(vec3(.73,.73,.60),vec3(.52,.61,.58),tide);
	float rind=clamp(base*(.28+mid*.40+grain*.22)+tide*.55,0.0,.90);
	ALBEDO=bed*mix(vec3(1.0),damp,rind);
	AO=clamp(.97-.14*base-.29*fissure-.11*chip,.65,1.0);
	AO_LIGHT_AFFECT=.21;
	ROUGHNESS=mix(.90,.55,tide*.72)+fissure*.043-(salt*.046);
	SPECULAR=mix(.25,.44,tide);
	float h=stone*.035+grain*.027+grain_deep*.023-fissure*.017-chip*.014;
	vec3 dx=dFdx(VERTEX),dy=dFdy(VERTEX);
	vec3 sx=cross(dy,NORMAL),sy=cross(NORMAL,dx);
	float area=dot(dx,sx);
	vec3 g=(sx*dFdx(h)+sy*dFdy(h))*sign(area)/max(abs(area),.000001);
	NORMAL=normalize(NORMAL-g*min(1.0,.62/max(length(g),.001)));
	WX_COVER(.62, 1.)
}
