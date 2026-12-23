// Niebla con volumen (Forward+): bancos que se deslizan con el viento, más densos cerca del suelo y del agua.
shader_type fog;
uniform sampler3D noise3 : filter_linear, repeat_enable;
uniform float density = 0.;
uniform float base_y = 0.;
uniform float height = 14.;
uniform float clump = .7; // 0 uniforme .. 1 a bancos
uniform vec3 col = vec3(.8); // lineal
uniform vec2 drift = vec2(0.);
void fog() {
	vec3 p = WORLD_POSITION;
	float n = texture(noise3, vec3((p.xz + drift) / 95., p.y / 60.).xzy).r * .65 + texture(noise3, vec3((p.xz + drift * 1.5) / 34., p.y / 22.).xzy).r * .35;
	float k = mix(1., smoothstep(.36, .68, n) * 1.8, clump);
	DENSITY = density * k * exp(-max(p.y - base_y, 0.) / height);
	ALBEDO = col;
}
