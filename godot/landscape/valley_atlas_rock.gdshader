// Panza de roca del Valle (valley_atlas.gd): la cara de abajo de la tierra que sostiene el gólem titán.
// Caliza en estratos que se oscurece hacia abajo, raíces y musgo colgando bajo el borde, y vetas que brillan
// débilmente con el color del portal donde aprietan los puños.
shader_type spatial;
// Sin luz del juego: el sol no llega por debajo (y con la malla boca abajo daba manchas sueltas); luz propia del cielo de abajo.
render_mode unshaded, cull_disabled;
uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable; // cliff.jpg
uniform vec3 glow : source_color = vec3(0.45, 0.85, 1.0);
uniform vec3 fist_l = vec3(-660., 0., 0.);
uniform vec3 fist_r = vec3(660., 0., 0.);
uniform float power = 1.0;
varying vec3 wp;
varying float below; // metros bajo el borde (lo pone la malla en UV.x)
varying vec3 wn;
uniform float light = 1.0; // día 1, noche más oscuro

float h21(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p){
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p){ return vn(p) * .5 + vn(p * 2.03 + 7.1) * .3 + vn(p * 4.1 + 3.3) * .2; }

void vertex(){
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	below = UV.x;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.)).xyz);
}

void fragment(){
	vec3 n = normalize(wn);
	if (n.y > 0.) n = -n; // es la cara de abajo
	vec3 bw = pow(abs(n), vec3(4.)); bw /= bw.x + bw.y + bw.z + 1e-4;
	float s1 = .018, s2 = .07;
	vec3 c = (texture(alb, wp.zy * s1).rgb * bw.x + texture(alb, wp.xz * s1).rgb * bw.y + texture(alb, wp.xy * s1).rgb * bw.z) * .55
	       + (texture(alb, wp.zy * s2).rgb * bw.x + texture(alb, wp.xz * s2).rgb * bw.y + texture(alb, wp.xy * s2).rgb * bw.z) * .45;
	float mineral = dot(c, vec3(.2126, .7152, .0722));
	float m01 = clamp(mineral * 2.6, 0., 1.5);
	// estratos: bandas por altura que ondulan
	float band = fbm(vec2(wp.y * .09 + fbm(wp.xz * .004) * 3., wp.x * .002));
	vec3 rock = mix(vec3(.50, .47, .42), vec3(.66, .62, .55), band) * mix(.55, 1.1, m01);
	rock = mix(rock, rock * vec3(.62, .56, .5), smoothstep(.55, .75, fbm(wp.xz * .01 + wp.y * .02)));
	// tierra, raíces y musgo bajo el borde; más abajo, piedra fría y oscura
	float rim = 1. - smoothstep(0., 28. + fbm(wp.xz * .03) * 30., below);
	vec3 soil = mix(vec3(.20, .15, .10), vec3(.22, .27, .12), smoothstep(.4, .7, fbm(wp.xz * .08)));
	vec3 col = mix(rock, soil, rim * .85);
	col *= mix(1., .55, smoothstep(40., 260., below));
	// vetas que brillan alrededor de los puños del gólem
	float dl = min(length(wp - fist_l), length(wp - fist_r));
	float vein = smoothstep(.62, .66, fbm(wp.xz * .05 + wp.y * .03)) * (1. - smoothstep(60., 190., dl));
	// cielo de abajo (azul) y un rebote cálido de lado; las caras que miran abajo quedan en penumbra
	float sky = clamp(-n.y, 0., 1.);
	float side = clamp(dot(n, normalize(vec3(.5, -.25, .35))), 0., 1.);
	vec3 lit = vec3(.34, .40, .52) * (.55 + .45 * sky) + vec3(.55, .45, .34) * side * .6;
	ALBEDO = col * lit * 1.35 * light + glow * vein * 1.8 * power;
}
