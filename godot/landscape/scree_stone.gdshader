shader_type spatial;

#include "res://landscape/weather_surface.gdshaderinc"
uniform sampler2D cliff_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool rock_close_detail = true;
uniform bool plunge_wet = false;
uniform float pool_y = 94.10;
varying vec3 world_p;
varying vec3 world_n;

float stone_hash(ivec2 cell) {
	uvec2 p = uvec2(cell);
	uint h = (p.x*0x8da6b343u)^(p.y*0xd8163841u)^0x61c88647u;
	h^=h>>16u; h*=0x7feb352du;
	h^=h>>15u; h*=0x846ca68bu;
	h^=h>>16u;
	return float(h>>8u)*(1./16777216.);
}
float stone_noise(vec2 p) {
	ivec2 cell=ivec2(floor(p));
	vec2 f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(stone_hash(cell),stone_hash(cell+ivec2(1,0)),f.x),
		mix(stone_hash(cell+ivec2(0,1)),stone_hash(cell+ivec2(1,1)),f.x),f.y);
}

void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 n = normalize(world_n);
	vec3 w = pow(abs(n), vec3(4.0));
	w /= max(w.x + w.y + w.z, .001);
	// Las tres proyecciones usan la misma escala en metros, también en los biseles.
	vec3 p = world_p * .69;
	vec3 rock = texture(cliff_color, p.zy).rgb * w.x +
		texture(cliff_color, p.xz).rgb * w.y + texture(cliff_color, p.xy).rgb * w.z;
	vec3 g = world_p * 1.58;
	vec3 gravel = texture(gravel_color, g.zy).rgb * w.x +
		texture(gravel_color, g.xz).rgb * w.y + texture(gravel_color, g.xy).rgb * w.z;
	float mineral = dot(rock, vec3(.2126, .7152, .0722));
	float grain = dot(gravel, vec3(.2126, .7152, .0722));
	// Orientación y tonos regionales, con capas que afloran sólo en algunos tramos.
	float region=stone_noise(world_p.xz*.017);
	float fracture=stone_noise(world_p.xz*.59+vec2(world_p.y*.26,-world_p.y*.18));
	float bedding=dot(world_p,vec3(mix(.085,.22,COLOR.b),mix(.49,.95,COLOR.b),mix(-.13,.09,region)))
		+ fracture*.62 + region*2.3;
	float breaks=smoothstep(.35,.75,fracture*.74+mineral*.26);
	float lamina=(1.-smoothstep(.05,.25,abs(fract(bedding)-.47)))*breaks;
	lamina*=(1.-smoothstep(.13,.58,fwidth(bedding)))*(1.-smoothstep(.40,.95,COLOR.a));
	float weathered = smoothstep(.11,.34,mineral*.76+grain*.24);
	vec3 tint = mix(vec3(.48,.50,.48), vec3(.76,.69,.57), .65*COLOR.b+.35*region);
	vec3 stone = tint * (.19 + .28*weathered + .16*mineral);
	stone *= (.67 + .53*COLOR.r) * (1.02-.16*lamina);
	float fines = clamp(COLOR.g * (.55 + grain*1.35), 0.0, .76);
	// El líquen se agarra en pequeños parches de caras altas, no colorea toda la roca.
	float lichen = smoothstep(.57,.72,fracture*.57+region*.19+grain*.36) *
		smoothstep(.15,.80,n.y)*(1.-fines)*.42;
	ALBEDO = mix(mix(stone,gravel*vec3(.54,.51,.44),fines),
		vec3(.23,.27,.15)*(.72+mineral*.57),lichen);
	// Mineral fino en escala real, sólido al mover la cámara. Sólo altera muestras
	// que pueden resolverlo: el atlas y las normales originales quedan al fondo.
	float dist=length(CAMERA_POSITION_WORLD-world_p);
	float detail_fade=(1.-smoothstep(8.5,26.0,dist))*(1.-smoothstep(.007,.067,length(fwidth(world_p))));
	float stone_micro=0.0;
	float pores=0.0;
	if (rock_close_detail && detail_fade>.001) {
		// El mismo material que da grano a la pedrera, a menor escala y proyectado
		// en el plano dominante, no filtrado con un enfoque sobre la pantalla.
		vec3 r=world_p*7.84;
		vec2 face_uv = n.y*n.y>=n.x*n.x && n.y*n.y>=n.z*n.z ? r.xz :
			(n.x*n.x>=n.z*n.z ? r.zy : r.xy);
		vec3 fine_tex=texture(gravel_color,face_uv+vec2(.31,.73)).rgb;
		float grain_hi=dot(fine_tex,vec3(.2126,.7152,.0722));
		float seam=smoothstep(.57,.84,abs(stone_noise(world_p.xz*4.8+vec2(world_p.y*6.4,-world_p.y*2.35))-.52)*2.);
		float face_weight=smoothstep(.55,.88,max(w.x,max(w.y,w.z)));
		stone_micro=clamp(grain_hi-.165,-.17,.23)*face_weight*detail_fade*(1.-fines*.51);
		pores=seam*detail_fade*(1.-fines*.68);
		ALBEDO*=clamp(1.0+1.47*stone_micro-.11*pores,.76,1.26);
	}
	// Gradiente de altura sobre la superficie, sin costuras de UV ni tangentes por cara.
	float relief = .040*mineral + .027*grain - .005*lamina + .018*stone_micro - .0032*pores;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 sx = cross(dy,NORMAL);
	vec3 sy = cross(NORMAL,dx);
	float area = dot(dx,sx);
	vec3 gradient = (sx*dFdx(relief)+sy*dFdy(relief)) * sign(area) / max(abs(area),.000001);
	NORMAL = normalize(NORMAL - gradient * min(1.0,.68/max(length(gradient),.001)));
	float wet = 0.0;
	if (plunge_wet) {
		float distance_to_pool = length((world_p.xz - vec2(-34.0,-324.0)) * vec2(1.0,.93));
		float rim = (1.0 - smoothstep(6.4,14.5,distance_to_pool)) *
			(1.0 - smoothstep(.14,2.2,world_p.y - pool_y));
		float run = (1.0 - smoothstep(2.45,7.8,abs(world_p.x - mix(-43.0,-34.5,
			smoothstep(-395.0,-329.0,world_p.z))))) * smoothstep(-401.0,-389.0,world_p.z) *
			(1.0 - smoothstep(-333.0,-321.0,world_p.z));
		wet = max(rim * .85, run * .71) * (.76 + .24 * weathered);
	}
	ALBEDO *= mix(vec3(1.0), vec3(.47,.56,.54), wet);
	AO = mix(1.0,.70,COLOR.g);
	AO_LIGHT_AFFECT = .24;
	ROUGHNESS = clamp(mix(.91+lichen*.06,.37,wet)+.044*pores-.045*stone_micro,.31,.98);
	SPECULAR = mix(.29,.44,wet);
	WX_COVER(.62, 1.)
}
