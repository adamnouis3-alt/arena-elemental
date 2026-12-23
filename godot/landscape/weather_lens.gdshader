// Lo que el clima deja en el ojo: gotas que resbalan, escarcha en los bordes y aire que tiembla con el calor.
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float drops = 0.;
uniform float frost = 0.;
uniform float heat = 0.;
uniform float clock = 0.;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3. - 2. * f); return mix(mix(h(i), h(i + vec2(1., 0.)), f.x), mix(h(i + vec2(0., 1.)), h(i + 1.), f.x), f.y); }
void fragment() {
	vec2 uv = SCREEN_UV, as = vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.);
	vec2 off = vec2(0.);
	float edge = length((uv - .5) * vec2(1.15, 1.));
	if (drops > .01) {
		for (int k = 0; k < 2; k++) {
			float s = k == 0 ? 7. : 12.;
			vec2 q = uv * as * s;
			vec2 c = floor(q);
			float r = h(c + float(k) * 19.);
			float life = fract(clock * (.09 + .12 * r) + r * 9.);
			float cyc = floor(clock * (.09 + .12 * r) + r * 9.);
			vec2 o = vec2(h(c + cyc), h(c + cyc + 4.)) * .5 + .25;
			o.y += life * life * .22 * step(.7, r); // alguna resbala
			vec2 d = fract(q) - o;
			float rad = mix(.05, .15, h(c + cyc + 8.)) * (1. - smoothstep(.6, 1., life));
			float m = smoothstep(rad, rad * .55, length(d * vec2(1., .82)));
			m *= step(h(c + cyc + 2.), drops * .55) * smoothstep(.22, .5, edge);
			off += -d / s * m * 2.2;
		}
	}
	if (heat > .01) {
		float a = heat * smoothstep(.85, .45, uv.y) * smoothstep(1.05, .55, uv.y);
		off += (vec2(n(vec2(uv.x * 38., uv.y * 60. + clock * 5.)), n(vec2(uv.x * 30. + 9., uv.y * 52. + clock * 6.))) - .5) * .0042 * a;
	}
	vec3 c = textureLod(screen, uv + off, 0.).rgb;
	if (frost > .01) {
		vec2 q = uv * as;
		float f = n(q * 9.) * .5 + n(q * 27.) * .3 + abs(n(q * 70.) - .5) * .5;
		float m = smoothstep(.0, .35, edge * 1.15 - .62 + f * .30 - (1. - frost) * .5);
		c = mix(c, textureLod(screen, uv + (f - .5) * .012, 2.).rgb * .75 + vec3(.26, .30, .34) * (.5 + f * .6), m * .72);
	}
	COLOR = vec4(c, 1.);
}
