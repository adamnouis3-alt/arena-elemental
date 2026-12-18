// El mundo que sostiene el gólem de La Puerta (valley_portal.gd): la planta de arriba en miniatura. Mares
// hondos, praderas, montes con nieve, bosquecillos de cerezo en flor, nubes que se mueven y una atmósfera
// que brilla con el color del portal. Todo procedural en el espacio del objeto (gira con la malla).
shader_type spatial;
uniform vec3 glow : source_color = vec3(0.45, 0.85, 1.0);
uniform float power = 1.0;
varying vec3 op;

float h31(vec3 p){ return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float vn(vec3 p){
	vec3 i = floor(p), f = fract(p); f = f * f * (3. - 2. * f);
	float a = mix(mix(h31(i), h31(i + vec3(1, 0, 0)), f.x), mix(h31(i + vec3(0, 1, 0)), h31(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(h31(i + vec3(0, 0, 1)), h31(i + vec3(1, 0, 1)), f.x), mix(h31(i + vec3(0, 1, 1)), h31(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}
float fbm(vec3 p){ float s = 0., a = .5; for (int i = 0; i < 5; i++){ s += vn(p) * a; p = p * 2.03 + 1.7; a *= .5; } return s; }

void vertex(){ op = normalize(VERTEX); }

void fragment(){
	vec3 p = op;
	float land = fbm(p * 2.4 + 3.1);
	float sea = smoothstep(.47, .5, land);
	float hi = smoothstep(.62, .72, land);
	float lat = abs(p.y);
	vec3 deep = vec3(.03, .10, .22), shallow = vec3(.06, .28, .40);
	vec3 water = mix(deep, shallow, smoothstep(.38, .49, land));
	vec3 meadow = mix(vec3(.20, .36, .12), vec3(.34, .44, .18), fbm(p * 9.));
	float blossom = smoothstep(.62, .7, fbm(p * 14. + 8.)) * (1. - hi);
	meadow = mix(meadow, vec3(.86, .52, .62), blossom * .8);
	vec3 rock = vec3(.42, .38, .33);
	vec3 snow = vec3(.92, .94, .97);
	vec3 ground = mix(meadow, rock, hi);
	ground = mix(ground, snow, smoothstep(.74, .8, land) + smoothstep(.78, .9, lat));
	vec3 col = mix(water, ground, sea);
	// nubes que giran más deprisa que el suelo
	float a = TIME * .05;
	vec3 q = vec3(p.x * cos(a) - p.z * sin(a), p.y, p.x * sin(a) + p.z * cos(a));
	float cloud = smoothstep(.55, .75, fbm(q * 3.2 + 11.));
	col = mix(col, vec3(.95), cloud * .75);
	// atmósfera: borde que brilla con el color del portal
	float fr = pow(1. - clamp(dot(NORMAL, VIEW), 0., 1.), 2.6);
	ALBEDO = col;
	ROUGHNESS = mix(.25, .9, sea);
	SPECULAR = mix(.7, .2, sea);
	EMISSION = col * .22 * power + glow * fr * 1.6 * power + vec3(1., .9, .6) * (1. - sea) * smoothstep(.8, .86, fbm(p * 30.)) * .6 * power;
}
