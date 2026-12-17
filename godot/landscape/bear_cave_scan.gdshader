shader_type spatial;
render_mode diffuse_burley;
uniform sampler2D scan_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D scan_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D scan_rough : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D limestone_color : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D mineral_height : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 world_p;
varying vec3 world_n;

void vertex() {
	world_p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	world_n=MODEL_NORMAL_MATRIX*NORMAL;
}

void fragment() {
	vec3 original=normalize(NORMAL);
	vec2 mapped=texture(scan_normal,UV).rg*2.0-1.0;
	mapped*=.60;
	vec3 baked=normalize(original*sqrt(max(.035,1.0-dot(mapped,mapped)))+
		normalize(TANGENT)*mapped.x+normalize(BINORMAL)*mapped.y);
	vec3 w=pow(abs(normalize(world_n)),vec3(5.4));
	w/=max(.001,w.x+w.y+w.z);
	vec3 p=world_p*4.4;
	float grain=texture(mineral_height,p.zy+vec2(.17,.61)).r*w.x+
		texture(mineral_height,p.xz+vec2(.39,.21)).r*w.y+
		texture(mineral_height,p.xy+vec2(.67,.14)).r*w.z;
	// Direct phototexture in metre space; the original scan now establishes
	// broad tone, not the final surface. Mineral clusters stay visible in shade.
	vec3 q=world_p*1.72;
	vec3 cliff=texture(limestone_color,q.zy+vec2(.51,.12)).rgb*w.x+
		texture(limestone_color,q.xz+vec2(.23,.71)).rgb*w.y+
		texture(limestone_color,q.xy+vec2(.76,.38)).rgb*w.z;
	float mineral=dot(cliff,vec3(.2126,.7152,.0722));
	float erosion=smoothstep(.033,.193,mineral);
	float pixel=max(length(dFdx(world_p)),length(dFdy(world_p)));
	float lod=(1.0-smoothstep(.011,.043,pixel))*(1.0-smoothstep(8.5,23.0,length(VERTEX)));
	float strata_lod=(1.0-smoothstep(.024,.087,pixel))*(1.0-smoothstep(16.0,41.0,length(VERTEX)));
	float chips=(grain-.53)*lod;
	vec3 baked_color=texture(scan_color,UV).rgb;
	vec3 limestone=mix(vec3(.080,.085,.081),vec3(.354,.321,.274),erosion);
	limestone*=1.0+chips*.77;
	float calcite=smoothstep(.51,.76,grain+erosion*.15);
	limestone+=vec3(.043,.047,.044)*calcite*lod;
	ALBEDO=mix(baked_color*vec3(.83,.82,.78),limestone,.80*strata_lod);
	float rough=texture(scan_rough,UV).r;
	ROUGHNESS=clamp(mix(.29+rough*.57,.91-erosion*.09+chips*.15,.80*strata_lod),.68,.99);
	SPECULAR=.26;
	AO=clamp(1.0+chips*.35-(1.0-erosion)*strata_lod*.22,.67,1.0);

	float height=erosion*.017*strata_lod+grain*.0095*lod;

	vec3 dx=dFdx(VERTEX); vec3 dy=dFdy(VERTEX);
	vec3 sx=cross(dy,original); vec3 sy=cross(original,dx);
	float area=dot(dx,sx);
	vec3 gradient=(sx*dFdx(height)+sy*dFdy(height))*sign(area)/max(abs(area),.000001);
	NORMAL=normalize(baked-gradient*min(1.0,.56/max(length(gradient),.001)));
}
