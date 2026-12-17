shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, depth_draw_opaque;

uniform sampler2D locks : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 flash : source_color = vec4(0.0, 0.0, 0.0, 1.0);
varying vec3 strand;
uniform bool mane_refined = true;

vec3 vertex_srgb(vec3 rgb) {
	return OUTPUT_IS_SRGB ? rgb : mix(rgb/12.92,pow((rgb+0.055)/1.055,vec3(2.4)),step(vec3(.04045),rgb));
}
void vertex() {
	strand=COLOR.rgb;
	float tip=UV.y*UV.y;
	float strand_phase=COLOR.a*12.566;
	float clock=TIME;
	float pulse=.70+.30*sin(clock*.69+VERTEX.x*.95-VERTEX.z*1.25);
	float sway=clock*2.15+VERTEX.z*.77+strand_phase;
	// The root remains fixed on its skinned bone; the distal tip follows the breeze.
	VERTEX+=tip*pulse*vec3(.026*sin(sway),.010*sin(sway*.84+.7),.018*cos(sway*.68));
}
void fragment() {
	vec4 tex=texture(locks,UV);
	vec3 hue=vertex_srgb(strand);
	float tint=dot(hue,vec3(.2126,.7152,.0722));
	float warm=smoothstep(.045,.18,max(strand.r-strand.b,0.));
	// Niega las bandas gruesas del atlas; las fibras oscuras de cada mechón
	// solo se distinguen de cerca. En medio plano queda una masa sedosa mate.
	vec2 fibre=vec2(UV.x*41.0+COLOR.a*19.0,UV.y*5.7);
	float footprint=max(fwidth(fibre.x),fwidth(fibre.y));
	float detail=1.0-smoothstep(.30,.97,footprint);
	float thread=.5;
	if(!mane_refined || detail>.002){
		float id=floor(fibre.x+.19*sin(fibre.y+COLOR.a*27.));
		if(mane_refined){
			float seed=fract(id*.47833+COLOR.a*.6837);
			thread=fract(seed*(31.71+seed*19.81)+.13);
		}else{
			thread=fract(sin(id*91.73+COLOR.a*26.7)*43758.55);
		}
	}
	float strand_tone=mix(1.0,mix(.76,1.09,thread),detail);
	vec3 pigment=mix(hue,vec3(tint)*vec3(1.07,.985,.91),.19+warm*.24);
	float exposed=smoothstep(.35,.91,UV.y);
	if(mane_refined){
		float sunbleached=exposed*smoothstep(.28,.92,COLOR.a);
		// Break up the ends of adjacent locks with muted, warmer weathering.
		pigment*=mix(vec3(1.),vec3(1.095,1.032,.965),sunbleached*.68);
	}
	float roots=mix(.68,.96,smoothstep(.02,.73,UV.y));
	float lash=mix(.81,1.0,dot(tex.rgb,vec3(.2126,.7152,.0722)));
	ALBEDO=pigment*roots*lash*strand_tone*mix(1.0,.76,warm);
	if(mane_refined){
		// Separate the denser root from sunlit individual ends, without striping
		// the entire mane or replacing the natural dark coat in the shade.
		float strand_end=smoothstep(.46,1.,UV.y)*detail;
		ALBEDO*=1.+(thread-.49)*.13*strand_end;
	}
	ALPHA=tex.a;
	ALPHA_SCISSOR_THRESHOLD=.42;
	BACKLIGHT=ALBEDO*.095*smoothstep(.36,1.0,UV.y);
	ROUGHNESS=clamp(.90-.06*smoothstep(.18,.93,UV.y)+.07*(thread-.5)*detail
		-(mane_refined ? .027*exposed : 0.),.79,.94);
	SPECULAR=.145;
	EMISSION=flash.rgb;
}
