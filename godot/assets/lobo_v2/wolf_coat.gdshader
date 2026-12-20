shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D fur_response : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D fur_structure : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float finish_revision = 1.0;
uniform vec4 coat_tint = vec4(1.0);
uniform float detail_amount = 1.0;
varying vec3 local_p;
varying vec3 local_n;
varying vec3 shading_p;
varying float coat_bind;

void vertex() {
	coat_bind = 1.0-step(.03,abs(UV2.y-.61803));
	local_p = mix(VERTEX,(vec3(UV,UV2.x)-vec3(.5))/.38,coat_bind);
	local_n = NORMAL;
	shading_p = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 p = local_p;
	vec3 rest_cross = cross(dFdx(p),dFdy(p));
	vec3 orient = mix(normalize(local_n),normalize(rest_cross + vec3(1e-10)),coat_bind);
	vec3 ax = pow(abs(orient), vec3(5.0));
	ax /= max(dot(ax, vec3(1.0)), 0.001);
	vec2 side = vec2(p.y - .56 * p.z, p.z + .50 * p.y);
	vec2 top = vec2(p.x + .052*sin(p.z*15.0), p.z);
	vec2 front = vec2(p.x - sign(p.x)*.22*p.y, p.y);
	vec3 grain = texture(fur_response, side*2.7).rgb * ax.x
		+ texture(fur_response, top*2.7 + vec2(.37,.16)).rgb * ax.y
		+ texture(fur_response, front*2.7 + vec2(.18,.73)).rgb * ax.z;
	// Anatomical masks separate the matte face, short socks, and long guard coat.
	float muzzle = smoothstep(.728,.820,p.z) * (1.-smoothstep(.085,.136,abs(p.x)));
	float distance_fade = 1.0-smoothstep(4.0, 15.0, length(shading_p));
	float amount = (1.0-muzzle) * distance_fade * detail_amount;
	float short_hair = 1.0-smoothstep(.22,.55,p.y);
	float mask_r = smoothstep(.42,.64,p.z);
	float brow = smoothstep(.66,.74,p.z)*smoothstep(.855,.92,p.y);
	float safe_fur = 1.0-max(muzzle,brow*.71);
	vec3 structure = vec3(.5);
	if (distance_fade > .001 && finish_revision > .01) {
		structure = texture(fur_structure, side*1.91 + vec2(.11,.29)).rgb * ax.x
			+ texture(fur_structure, top*1.91 + vec2(.72,.49)).rgb * ax.y
			+ texture(fur_structure, front*1.91 + vec2(.29,.83)).rgb * ax.z;
	}
	float f=finish_revision;
	float dorsal = smoothstep(.565,.88,p.y)*(1.-smoothstep(.08,.185,abs(p.x)))*(1.-mask_r);
	float flank = smoothstep(.47,.65,p.y)*(1.-smoothstep(.73,.88,p.y))*(1.-mask_r);
	float saddle = smoothstep(.62,.85,p.y)*(1.-mask_r)*smoothstep(-.73,-.51,p.z);
	float silver = smoothstep(.415,.56,p.y)*(1.0-smoothstep(.70,.837,p.y))*smoothstep(.15,.43,p.z)*(1.0-muzzle);
	vec3 base = COLOR.rgb;
	float lum = dot(base,vec3(.2126,.7152,.0722));
	vec3 depth = mix(vec3(lum),base,1.08);
	depth *= 1.0-f*safe_fur*(.09*dorsal+.15*saddle+.035*flank);
	depth = mix(depth,depth*vec3(.96,1.00,1.05),f*saddle*.76);
	depth = mix(depth,depth*vec3(1.025,1.01,.985),f*silver*.55);
	vec3 pigment=mix(base,depth,f);
	float flake=(structure.g-.5)*mix(.38,.16,short_hair);
	float fine=(grain.g-.5)*mix(.27,.40,short_hair);
	ALBEDO = max(vec3(0.0),pigment) * coat_tint.rgb * (1.0 + mix((grain.g-.5)*.24,fine+flake*safe_fur,f)*amount);
	ROUGHNESS = clamp(.88 + (grain.b-.5)*.15*amount - muzzle*.14 + f*(structure.b-.5)*.15*safe_fur*amount, .63, .98);
	SPECULAR = mix(.29,.34,muzzle) + f*safe_fur*(structure.g-.5)*.055*amount;
	AO = 1.0-f*amount*safe_fur*max(.5-structure.g,0.0)*.26;
	AO_LIGHT_AFFECT = 0.14;
	METALLIC = 0.0;
	// Tiny height field in view space, not displacement of the silhouette.
	vec3 vx=dFdx(shading_p), vy=dFdy(shading_p);
	vec3 n=normalize(NORMAL);
	vec3 r1=cross(vy,n), r2=cross(n,vx);
	float det=dot(vx,r1);
	float bump=(grain.r*mix(.00020,.00024,f)+structure.r*.00023*f*safe_fur*(1.0-short_hair*.60))*amount;
	vec3 surfgrad=(dFdx(bump)*r1+dFdy(bump)*r2)*sign(det)/max(abs(det),.00000001);
	float mag=length(surfgrad);
	NORMAL=normalize(n - surfgrad*(min(mag,.26)/max(mag,.00001)));
}
