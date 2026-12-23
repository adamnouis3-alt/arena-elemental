shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://landscape/weather_surface.gdshaderinc"

uniform float wind_clock;
uniform vec2 wind_direction = vec2(1.0, 0.0);
uniform float wind_enabled = 1.0;
uniform vec4 pressure[5];
uniform vec4 pressure_bounds;
uniform float pressure_radius = 1.35;
uniform float flexibility = 1.0;
uniform float grass_detail = 0.0;
uniform float natural_finish = 1.0;
uniform bool grass_pigment_v3 = true;
uniform bool dense_groundcover_fade = false;
varying float blade_height;
varying flat float clump_tone;
varying flat float grass_moisture;

void vertex() {
	// El origen del MultiMesh es el pie de cada mata, incluso en los bordes de un sector.
	vec3 root = MODEL_MATRIX[3].xyz;
	clump_tone = sin(dot(root.xz,vec2(.73,.41))) * .5 + .5;
	// Shared, shallow pigment transition across neighbouring clumps.
	grass_moisture=.5;
	if(grass_pigment_v3 && grass_detail>.5){
		grass_moisture=clamp(.50+.29*sin(dot(root.xz,vec2(.113,.087)))+
			.13*sin(dot(root.xz,vec2(-.37,.28)))+.10*(clump_tone-.5),0.,1.);
	}
	float pigment_height = max(VERTEX.y, 0.0);
	if(dense_groundcover_fade){
		float t=1.-smoothstep(11.9,19.1,distance(root.xz,CAMERA_POSITION_WORLD.xz));
		// Near-only blade tips merge downward into existing undergrowth.
		// Stay opaque; do not pay for a second transparent vegetation layer.
		VERTEX.y=mix(-.022,VERTEX.y,t);
	}
	float height = max(VERTEX.y, 0.0);
	blade_height = pigment_height;
	float lever = height * smoothstep(0.0, 0.28, height);
	vec2 crosswind = vec2(-wind_direction.y, wind_direction.x);
	float front = sin(dot(root.xz, vec2(0.13, 0.065)) - wind_clock * 1.65);
	float eddy = sin(dot(root.xz, vec2(-0.117, 0.19)) - wind_clock * 0.89);
	vec2 flow = wind_direction * (0.28 + 0.16 * front + 0.06 * eddy) + crosswind * (0.14 * eddy);
	vec2 push = vec2(0.0);
	float load = 0.0;
	if (all(greaterThan(root.xz, pressure_bounds.xy)) && all(lessThan(root.xz, pressure_bounds.zw))) {
		for (int i = 0; i < 5; i++) {
			vec2 away = root.xz - pressure[i].xz;
			float distance_m = length(away);
			float weight = pressure[i].w * (1.0 - smoothstep(0.22, pressure_radius, distance_m));
			weight *= 1.0 - smoothstep(0.55, 1.1, abs(root.y - pressure[i].y));
			push += away / max(distance_m, 0.22) * weight;
			load += weight;
		}
	}
	// Las huellas solapadas comparten la carga para que la hierba no se dispare a un lado.
	vec2 bend = flow * wind_enabled + push * (0.91 / max(1.0, load));
	float droop = min(0.48, dot(bend, bend) * 0.53);
	mat3 basis = mat3(MODEL_MATRIX);
	// Todas las plantas usan rotación y escala en ejes ortogonales. La traspuesta
	// más los factores de escala da la misma inversa sin un determinante por vértice.
	vec3 sq = vec3(dot(basis[0],basis[0]),dot(basis[1],basis[1]),dot(basis[2],basis[2]));
	vec3 scale = sqrt(sq.y) / max(sq,vec3(.000001));
	mat3 inverse_rotation = transpose(basis);
	vec3 offset = vec3(bend.x, -droop, bend.y) * (lever * flexibility);
	VERTEX += (inverse_rotation * offset) * scale;

	// Aproxima el giro de la hoja con la pendiente del tallo doblado.
	vec3 local_bend = (inverse_rotation * vec3(bend.x, 0.0, bend.y)) * scale;
	NORMAL = normalize(NORMAL - vec3(0.0, dot(NORMAL, local_bend) * flexibility * smoothstep(0.0, 0.24, height), 0.0));
}

void fragment() {
	vec3 rgb = COLOR.rgb;
	ALBEDO = OUTPUT_IS_SRGB ? rgb : mix(rgb / 12.92, pow((rgb + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), rgb));
	float tip = smoothstep(0.10, 0.57, blade_height);
	float dry_root=mix(.73,.89,clump_tone);
	float green_finish=mix(dry_root,1.015,tip);
	ALBEDO *= mix(mix(1.0, mix(0.68, 0.97, tip), grass_detail),
		mix(mix(.84,1.01,clump_tone),green_finish,grass_detail),natural_finish);
	float transmission = mix(mix(.27,mix(.16,.42,tip),grass_detail),
		mix(.18,mix(.10,.24,tip),grass_detail),natural_finish);
	if(grass_pigment_v3 && grass_detail>.5 && natural_finish>.5){
		float straw=smoothstep(.57,.98,clump_tone*.68+(1.-grass_moisture)*.39)
			*smoothstep(.20,.64,blade_height);
		vec3 wet_leaf=vec3(.69,.90,.72);
		vec3 dry_leaf=vec3(.99,.88,.66);
		float value=dot(ALBEDO,vec3(.2126,.7152,.0722));
		ALBEDO=mix(ALBEDO,vec3(value),.08+.07*straw)
			*mix(dry_leaf,wet_leaf,smoothstep(.10,.85,grass_moisture));
		ALBEDO=mix(ALBEDO,value*vec3(1.13,.97,.65),.23*straw);
		transmission*=mix(.79,.94,grass_moisture);
	}
	BACKLIGHT = ALBEDO * transmission;
	ROUGHNESS = mix(mix(.93,mix(.97,.79,tip),grass_detail),mix(.96,mix(.97,.88,tip),grass_detail),natural_finish);
	SPECULAR = mix(mix(.5,.27,grass_detail),mix(.30,.23,grass_detail),natural_finish);
	WX_COVER(.75, 0.)
	if (wx_snow > .01) { // la nieve se posa en la mata entera, sobre todo en las puntas
		float sn = smoothstep(.12, .62, wx_snow * (.72 + .55 * tip) - .28 * clump_tone);
		ALBEDO = mix(ALBEDO, vec3(.66, .70, .76), sn * .9);
		BACKLIGHT *= 1. - sn * .5;
	}
}
