shader_type spatial;
render_mode cull_back, depth_draw_never, shadows_disabled;
uniform sampler2D opaque_scene : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D opaque_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform float map_edge = 800.;
uniform bool coastal_optics_v2 = true;
uniform float coastal_fixed_time = -1.;
varying vec3 wp;
#include "res://landscape/water_reflection.gdshaderinc"

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz; }
float hash(vec2 p) {
	p=fract(p*vec2(.1031,.11369));
	p+=dot(p,p.yx+19.19);
	return fract(p.x*p.y);
}
float noise2(vec2 p) {
	vec2 i=floor(p);
	vec2 f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1.,0.)),f.x),mix(hash(i+vec2(0.,1.)),hash(i+vec2(1.)),f.x),f.y);
}
vec3 world_at(vec2 uv,float depth,mat4 ip,mat4 iv) {
	vec4 q=ip*vec4(uv*2.-1.,depth,1.);
	return (iv*vec4(q.xyz/max(q.w,.000001),1.)).xyz;
}
vec2 wave(vec2 p,vec2 k,float drift,float amp,float clock) {
	return k*cos(dot(p,k)+clock*drift)*amp;
}
void fragment() {
	vec2 p=wp.xz;
	float clock=coastal_fixed_time >= 0. ? coastal_fixed_time : TIME;
	float dist=distance(wp,CAMERA_POSITION_WORLD);
	float detail=1.-smoothstep(74.,230.,dist);
	float near_bank=1.-smoothstep(map_edge+33.,map_edge+127.,wp.x);
	float shore_run=0.;
	// El agua dulce se abre en una pluma, en vez de terminar en una raya en x=800.
	float fresh=(1.-smoothstep(map_edge+1.,map_edge+36.,wp.x))
		*(1.-smoothstep(17.1,28.0+max(0.,wp.x-map_edge)*.24,abs(p.y-304.2)))
		*smoothstep(map_edge-.3,map_edge,wp.x);
	float depth=7.;
	float travel=16.;
	float raw=0.;
	vec3 hit=vec3(0.);
	vec3 seabed=vec3(0.);
	vec2 uv=SCREEN_UV;
	if(near_bank>.02 && dist<330.){
		raw=texture(opaque_depth,uv).r;
		if(raw>.00001){
			hit=world_at(uv,raw,INV_PROJECTION_MATRIX,INV_VIEW_MATRIX);
			depth=clamp(wp.y-hit.y,0.,20.);
			travel=clamp(distance(hit,wp),0.,16.);
			if(travel<15.9) seabed=texture(opaque_scene,uv).rgb;
		}
	}
	float shoal=smoothstep(.018,.73,depth);
	vec2 ripple=wave(p,vec2(.73,.27),1.52,.077,clock)
		+wave(p,vec2(1.36,-.61),1.89,.038,clock)
		+wave(p,vec2(2.1,.95),2.6,.017,clock);
	float field=noise2(p*.38+vec2(clock*.12,-clock*.05));
	if(!coastal_optics_v2 || detail>0.) ripple+=detail*(wave(p,vec2(3.88,2.7),2.2,.0061,clock)+wave(p,vec2(5.15,-3.3),-2.67,.0037,clock))*(.45+.73*field);
	ripple*=mix(.24,1.,shoal);
	float near_river=1.-smoothstep(12.,74.,dist);
	float wet_river=smoothstep(.015,.78,depth);
	float riffle=0.;
	// El estuario no pesa ni una muestra fuera de la pluma de agua dulce.
	if(!coastal_optics_v2 || fresh>0.)
		riffle=mix(.21,1.,smoothstep(.23,.77,noise2(p*vec2(.17,.61)+vec2(clock*.08,0.))));
	if(fresh>.002){
		vec2 q=p+(vec2(noise2(p*.33),noise2(p*.32+vec2(18.9,1.3)))-.5)*.65;
		vec2 river_wave=wave(q,vec2(.76,3.8),1.05,.009,clock)
			+wave(q,vec2(-1.33,2.1),-.71,.010,clock)+wave(q,vec2(2.24,2.91),.81,.007,clock);
		river_wave+=riffle*near_river*(wave(p,vec2(3.1,-8.4),1.7,.0034,clock)+wave(p,vec2(.7,12.1),-2.35,.0021,clock));
		river_wave*=mix(.20,1.,wet_river);
		ripple=mix(ripple,river_wave,fresh);
	}
	NORMAL=normalize((VIEW_MATRIX*vec4(normalize(vec3(-ripple.x,1.,-ripple.y)),0.)).xyz);
	float fresnel=.0204+.9796*pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),5.);
	vec3 trans=exp(-travel*vec3(.69,.30,.23));
	vec3 scatter=mix(vec3(.017,.047,.061),vec3(.022,.072,.077),smoothstep(.16,.76,field)*.62);
	vec3 scattering=seabed*trans+scatter*(1.-trans);
	// La franja del mar abierto no gasta hash, seno y coseno para sumar cero.
	float beach_weight=detail*near_bank;
	if (!coastal_optics_v2 || (raw>.00001 && beach_weight>0. && depth>.008 && depth<.66)) {
		float foam_field=noise2(p*vec2(1.29,.83)+vec2(clock*.55,0.));
		float surge=.055+.052*(.5+.5*sin(p.y*.15-clock*1.41+4.*field));
		if (coastal_optics_v2) {
			// Una cresta fina y rota, con un velo de retorno mar adentro.
			// La continuidad viene de la profundidad real, no de una raya pintada.
			float broken=(foam_field-.48)*.061;
			float backwash=depth-surge-broken;
			float edge=1.-smoothstep(.017,.073,abs(backwash));
			float lace=smoothstep(.44,.77,foam_field*.84+field*.16);
			float fan=smoothstep(.026,.12,backwash)*(1.-smoothstep(.12,.27,backwash));
			float fingers=.5+.5*cos(p.x*1.95+p.y*.88+clock*2.7+4.*field);
			shore_run=(edge*lace*.80+fan*smoothstep(.75,.99,fingers)*lace*.31)
				*smoothstep(.008,.047,depth)*beach_weight*(1.-fresh*.74);
		} else {
			shore_run=(1.-smoothstep(.024,.135,abs(depth-surge)))*smoothstep(.41,.72,foam_field)*smoothstep(.008,.045,depth)*beach_weight;
			float tide_ribs=(.5+.5*cos(p.x*1.95+p.y*.88+clock*2.7+4.*field));
			shore_run+=smoothstep(.88,.996,tide_ribs)*smoothstep(.48,.73,foam_field)
				*smoothstep(.068,.27,depth)*(1.-smoothstep(.3,.66,depth))*.22*beach_weight;
		}
	}
	ALBEDO=mix(vec3(.007,.017,.024),vec3(.35,.47,.46),shore_run*.42);
	vec3 marine=scattering*(1.-fresnel*.76)+vec3(.33,.47,.421)*shore_run*.36;
	vec3 estuary=marine;
	if(fresh>.002){
		float freshwater_path=raw>.00001?clamp(distance(hit,wp),0.,13.):13.;
		vec3 bed=freshwater_path<12.95?seabed:vec3(0.);
		vec3 river_trans=exp(-freshwater_path*vec3(.74,.37,.31));
		vec3 river_body=(bed*river_trans+vec3(.016,.052,.044)*(1.-river_trans))*(1.-fresnel*.76);
		vec4 mirror=water_reflection(VERTEX,NORMAL,VIEW,wp.y,mix(.32,.98,wet_river),
			PROJECTION_MATRIX,INV_PROJECTION_MATRIX,INV_VIEW_MATRIX);
		estuary=mix(river_body,mirror.rgb,mirror.a*(.30+.55*fresnel));
		ALBEDO=mix(ALBEDO,vec3(.008,.015,.013),fresh);
	}
	EMISSION=mix(marine,estuary,fresh);
	SPECULAR=mix(.54,.51,fresh);
	METALLIC=.04*(1.-fresh);
	ROUGHNESS=mix(mix(.098,.225,field)+shore_run*.16,mix(.105,.205,riffle),fresh);
}
