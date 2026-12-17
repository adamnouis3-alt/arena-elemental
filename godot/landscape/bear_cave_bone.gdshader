shader_type spatial;
render_mode cull_disabled;
varying vec3 world_p;
varying vec3 world_n;

float hash(vec3 p) {
	return fract(sin(dot(p,vec3(127.1,311.7,74.7)))*43758.5453);
}
float noise3(vec3 p) {
	vec3 i=floor(p),f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(
		mix(mix(hash(i),hash(i+vec3(1.,0.,0.)),f.x),mix(hash(i+vec3(0.,1.,0.)),hash(i+vec3(1.,1.,0.)),f.x),f.y),
		mix(mix(hash(i+vec3(0.,0.,1.)),hash(i+vec3(1.,0.,1.)),f.x),mix(hash(i+vec3(0.,1.,1.)),hash(i+vec3(1.,1.,1.)),f.x),f.y),f.z);
}
void vertex() {
	world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment() {
	vec3 q=world_p;
	float weather=noise3(q*vec3(29.,19.,25.))*0.73+noise3(q*71.)*0.27;
	float porosity=noise3(q*293.);
	float pores=smoothstep(.71,.95,porosity);
	float lichen=smoothstep(.55,.79,noise3(q*31.+vec3(13.2)));
	float cracks=1.-smoothstep(.0,.017,abs(noise3(q*46.+noise3(q*69.)*.38)-.57));
	float contact=smoothstep(.09,.82,-world_n.y)*(.24+.44*weather);
	vec3 cortex=mix(vec3(.087,.055,.028),vec3(.290,.228,.151),smoothstep(.19,.79,weather));
	ALBEDO=mix(cortex,vec3(.053,.039,.023),clamp(contact+pores*.37+lichen*.24+cracks*.21,0.,.85));
	ROUGHNESS=mix(.90,.995,pores*.64+weather*.24);
	SPECULAR=.105;
	vec3 dx=dFdx(VERTEX),dy=dFdy(VERTEX);
	vec3 perturb=cross(dy,NORMAL)*dFdx(porosity)+cross(NORMAL,dx)*dFdy(porosity);
	NORMAL=normalize(NORMAL-perturb*.00022/max(.0000005,abs(dot(dx,cross(dy,NORMAL)))));
}
