shader_type spatial;
render_mode cull_disabled, diffuse_burley, depth_draw_opaque;

uniform sampler2D hide_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D coat_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 coat_tint : source_color = vec4(1.0);
uniform vec4 flash : source_color = vec4(0.,0.,0.,1.);
uniform float stream=0.;
uniform float swing=.81;
uniform bool ursid=false;
uniform bool wolf_soft_groom=false;
uniform bool primordial=false;
uniform bool groom_refined = true;
varying vec3 groom_normal;
varying flat float groom_id;
varying vec2 lock_uv;

void vertex() {
	// Cada fila del atlas aporta el eje raíz-punta de una mecha; los bigotes no ondean.
	float cell=(1.-UV.y)*2048./48.;
	float along=clamp((fract(cell)*48.-.7)/46.6,0.,1.);
	float id=floor(UV.x*2048./24.)+floor(cell)*7.31;
	float flex=along*along*step(cell,40.);
	lock_uv=vec2(fract(UV.x*(ursid?16.:2048./24.)),ursid?fract(UV.y*4.):1.-along);
	groom_id=id;
	float gust=.65+.35*sin(TIME*.7-VERTEX.z*1.6+VERTEX.x);
	float a=TIME*2.4-VERTEX.z*3.2+VERTEX.y*1.7+fract(id*.618)*2.2;
	if (!ursid) {
		VERTEX+=swing*flex*gust*vec3(.030*sin(a),.020*sin(a*1.37+1.),.026*cos(a*.83));
		VERTEX+=swing*flex*stream*vec3(0.,.025+.030*sin(TIME*13.+id),-.100)*(wolf_soft_groom?.55:1.);
	}
	groom_normal=normalize(MODELVIEW_NORMAL_MATRIX*NORMAL);
}

void fragment() {
	vec4 strand=texture(coat_tex,UV);
	float fibre_id=lock_uv.x*(ursid?27.:13.);
	float bend=.31*sin(lock_uv.y*5.7+groom_id*.73)+.14*sin(lock_uv.y*13.);
	float taper_phase=(fibre_id+bend)*6.2831853;
	float minification=clamp(fwidth(fibre_id)*.77,0.,1.);
	float fine=sin(taper_phase)*(1.-minification);
	float low=dot(strand.rgb,vec3(.2126,.7152,.0722));
	bool muted_coat=groom_refined&&!primordial;
	float desaturation=ursid?(muted_coat?.62:.43):(muted_coat?.29:.19);
	vec3 pigment=mix(strand.rgb,vec3(low),desaturation);
	if (ursid) {
		// Compress hot highlights without crushing the dark guards on the legs.
		float pale=smoothstep(.13,.53,low);
		vec3 highlight=muted_coat?vec3(.045,.041,.036):vec3(.045,.037,.029);
		pigment=mix(pigment,pigment*(muted_coat?.65:.74)+highlight,pale*.74);
	}
	float strand_edge=smoothstep(.36,.88,strand.a);
	float side=abs(lock_uv.x-.5)*2.;
	float cut=(ursid?.63:.42)+(.11+.12*side)*smoothstep(.55,.94,side)-fine*.12*(1.-strand_edge);
	float card_tone=sin(groom_id*.381);
	if (wolf_soft_groom && (1.-UV.y)*2048./48.<40.) {
		// Irregular bunches merge into the roots and separate towards the tips.
		// Fade the narrow gaps before they can alias at a distant camera.
		float x=lock_uv.x;
		float t=lock_uv.y;
		float seed=fract(groom_id*.618034);
		float comb=x*7.0+.29*sin(t*4.8+seed*6.28)+.18*t*t*sin(seed*24.);
		float rib=1.-abs(2.*fract(comb)-1.);
		float tuft=fract(floor(comb)*.371+seed*.823);
		float tip=1.-smoothstep(.59+.34*tuft,.83+.17*tuft,t);
		float split=smoothstep(.15,.80,t)*(1.-smoothstep(.26,.65,fwidth(comb)));
		float fine_split=(.30-smoothstep(.07,.53,rib)*.47)*split;
		cut+=fine_split+.19*(1.-tip)*split;
	}
	float coat_tone=.96+(groom_refined?.021:.037)*fine+(muted_coat?.009:.023)*card_tone;
	vec3 n=normalize(groom_normal);
	vec3 u=TANGENT-n*dot(n,TANGENT);
	vec3 coat_normal=n+u*(fine*(groom_refined?.034:.095));
	ROUGHNESS=(groom_refined?.96:.93)-fine*(groom_refined?.014:.026);
	SPECULAR=groom_refined?.065:.13;
	if (groom_refined) {
		// La huella en ambos ejes filtra la cutícula antes de que pueda parpadear.
		float cuticle_rate=ursid?9.:12.;
		float footprint=max(minification,fwidth(lock_uv.y)*cuticle_rate);
		if (footprint<.46 && strand.a>=cut) {
			float detail=(1.-smoothstep(.18,.46,footprint))*mix(.48,1.,strand_edge);
			float fibre=fibre_id+bend;
			float fibre_seed=fract(floor(fibre)*.618034+groom_id*.381966);
			float fibre_core=1.-abs(fract(fibre)*2.-1.);
			float ridge=sin(taper_phase*2.)*(1.-smoothstep(.10,.19,minification));
			float cuticle=sin((lock_uv.y*cuticle_rate+fibre_seed+ridge*.14)*6.2831853)*fibre_core;
			float guard_tone=(fibre_seed-.5)*(ursid?.23:.29)*fibre_core;
			coat_tone+=detail*(primordial?.72:1.)*(guard_tone+.044*ridge+.019*cuticle);
			coat_normal+=detail*(u*(ridge*.038)+BINORMAL*(cuticle*.030));
		}
	}
	if (wolf_soft_groom && (1.-UV.y)*2048./48.<40.) {
		vec3 coat=textureLod(hide_tex,UV2,2.1).rgb;
		float source_grain=(low-.18)*.28;
		vec3 matched=coat*(.92+source_grain+.050*fine+.018*card_tone);
		pigment=mix(pigment,matched,mix(.68,.84,lock_uv.y));
	}
	ALBEDO=pigment*coat_tint.rgb*coat_tone;
	if (primordial) {
		float frost=.075*smoothstep(.33,.76,low)*smoothstep(.64,.99,side);
		ALBEDO=mix(ALBEDO,vec3(.154,.143,.120),frost);
	}
	ALPHA=strand.a;
	ALPHA_SCISSOR_THRESHOLD=cut;
	NORMAL=normalize(coat_normal);
	METALLIC=0.;
	BACKLIGHT=ALBEDO*.08;
	EMISSION=flash.rgb*.44;
}
