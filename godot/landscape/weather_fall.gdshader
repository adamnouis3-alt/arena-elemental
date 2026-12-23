// Todo lo que cae o vuela con el clima (valley_weather.gd), sin partículas: una malla de N tarjetas cuya
// posición sale de una semilla (VERTEX) y se repite en una caja alrededor de la cámara. No nace ni muere nada,
// así que al correr o girar la cámara la lluvia siempre está ahí. `drift` es el viento ya integrado.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;
uniform int kind = 0; // 0 lluvia, 1 nieve, 2 salpicadura, 3 granizo, 4 jirón (polvo o ventisca), 5 hoja, 6 grano de arena, 7 anillo
uniform vec3 box = vec3(30.);
uniform vec3 drift = vec3(0.);
uniform vec3 vel = vec3(0., -10., 0.);
uniform float amount = 1.;  // parte de las tarjetas que se ve
uniform vec2 size = vec2(.01, .5);
uniform vec4 tint = vec4(1.);
uniform float clock = 0.;
uniform sampler2D ground_h : filter_linear, repeat_enable; // altura del suelo o del agua, ventana de 48 m que se repite
uniform vec4 roof = vec4(0.); // x0 z0 x1 z1: bajo techo no cae nada
uniform float roof_y = 0.;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D puff : filter_linear_mipmap, repeat_enable;
varying float fade;
varying float seed;
varying float ph;

float h1(float n) { return fract(sin(n * 91.345) * 47453.5453); }

void vertex() {
	vec3 r = VERTEX;            // 0..1
	float r2 = h1(r.x * 7.1 + r.y * 3.3 + r.z), r3 = h1(r2 * 13.7 + r.y);
	seed = r3;
	vec3 cam = CAMERA_POSITION_WORLD;
	vec2 q = UV - .5;
	vec3 p, ax, ay;
	float al = 1.;
	ph = 0.;
	if (kind == 2 || kind == 7 || kind == 3) {
		float per = kind == 3 ? .75 : (kind == 7 ? .55 : .22);
		float n = clock / per + r2 * 17.;
		ph = fract(n);
		float cy = floor(n);
		vec2 s = vec2(h1(r.x * 3.1 + cy * .113), h1(r.z * 5.7 + cy * .197)) * box.xz;
		p.xz = mod(s - cam.xz + box.xz * .5, box.xz) - box.xz * .5 + cam.xz;
		p.y = textureLod(ground_h, p.xz / 48., 0.).r + .015;
	} else {
		p = r * box + drift * (kind == 4 ? .8 + .4 * r2 : 1.);
		if (kind == 1 || kind == 5) {
			float w = kind == 5 ? 1.7 : .32;
			p += vec3(sin(clock * (.9 + r2) + r3 * 40.), .35 * sin(clock * (1.7 + r3) + r2 * 20.), cos(clock * (.8 + r3) + r2 * 40.)) * w;
			p.y += r2 * drift.y * .0;
		}
		p = mod(p - cam + box * .5, box) - box * .5 + cam;
	}
	vec3 to = cam - p;
	float dist = length(to);
	vec3 v = to / max(dist, .001);
	vec3 right = INV_VIEW_MATRIX[0].xyz, up = INV_VIEW_MATRIX[1].xyz;
	vec2 sz = size * mix(.7, 1.3, r3);
	if (kind == 0 || kind == 6) {
		ay = normalize(vel + (vec3(r2, r3, r.x) - .5) * length(vel) * .05);
		ax = normalize(cross(ay, v) + 1e-5);
		float w = max(sz.x, dist * .0011); // nunca más fina que un píxel: si no, parpadea
		al *= clamp(sz.x / w, .25, 1.);
		sz.x = w;
	} else if (kind == 1) {
		vec3 sd = vel - v * dot(vel, v);
		float st = clamp(length(vel) * .016, 0., .5);
		ay = normalize(mix(up, normalize(sd + 1e-4), step(.03, st)));
		ax = normalize(cross(ay, v) + 1e-5);
		sz = vec2(max(sz.x, dist * .0021), 0.);
		sz.y = sz.x + st * .5;
	} else if (kind == 2) {
		ax = right; ay = vec3(0., 1., 0.);
		sz = size * (.45 + .9 * ph) * mix(.6, 1.3, r3);
		p.y += sz.y * .45;
		al *= 1. - ph * ph;
	} else if (kind == 7) {
		ax = vec3(1., 0., 0.); ay = vec3(0., 0., 1.);
		sz = size * (.15 + ph) * mix(.7, 1.3, r3);
		al *= (1. - ph) * (1. - ph);
	} else if (kind == 3) { // cae, rebota y rueda
		float f = ph;
		float y = f < .35 ? (.35 - f) * 26. : .55 * r3 * sin(min((f - .35) / .4, 1.) * PI);
		p.y += y + size.x * .5;
		p.xz += (vec2(r2, r3) - .5) * max(f - .35, 0.) * 1.6 + vel.xz * min(f - .35, 0.) * .3;
		ax = right; ay = up;
		if (f < .35) { sz.y *= 2.; ay = normalize(vec3(0., -1., 0.) + vel * .02); ax = normalize(cross(ay, v)); }
		al *= 1. - smoothstep(.85, 1., f);
	} else if (kind == 5) {
		float a = clock * (2. + 5. * r2) + r3 * 30., b = clock * (1.3 + 4. * r3) + r2 * 30.;
		ax = normalize(vec3(cos(a), sin(b) * .7, sin(a)));
		ay = normalize(cross(ax, vec3(sin(b), .4, cos(a * .7))) + 1e-4);
	} else {
		ax = right; ay = up;
		float a = r2 * 6.28 + clock * (r3 - .5) * .5;
		vec2 q0 = q;
		q = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * q0;
	}
	vec3 e = abs(p - cam) / (box * .5);
	al *= 1. - smoothstep(.75, 1., max(e.x, e.z));
	if (kind != 2 && kind != 7 && kind != 3) al *= 1. - smoothstep(.8, 1., e.y);
	float n0 = kind == 0 ? (size.y > 1. ? 6. : .7) : (kind == 3 || kind == 5 ? 1.6 : .35); // muy cerca del ojo sería un borrón
	al *= smoothstep(n0, kind == 4 ? 5. : (kind == 0 ? (size.y > 1. ? 13. : 2.6) : (kind == 3 || kind == 5 ? 4. : 1.5)), dist);
	if (r.y > amount) al = 0.;
	if (p.x > roof.x && p.x < roof.z && p.z > roof.y && p.z < roof.w && p.y < roof_y) al = 0.;
	fade = al;
	vec3 wpos = p + ax * q.x * sz.x + ay * q.y * sz.y;
	VERTEX = (VIEW_MATRIX * vec4(wpos, 1.)).xyz; // skip: MODEL_MATRIX es la identidad
	VERTEX = (inverse(MODELVIEW_MATRIX) * vec4(VERTEX, 1.)).xyz;
	if (al <= 0.) VERTEX = vec3(0., -1e5, 0.);
}

void fragment() {
	vec2 q = UV * 2. - 1.;
	vec3 c = tint.rgb;
	float a = 0.;
	if (kind == 0 || kind == 6) {
		a = (1. - q.x * q.x) * smoothstep(-1., -.2, q.y) * smoothstep(1., .1, q.y);
	} else if (kind == 1) {
		a = smoothstep(1., .25, length(q));
	} else if (kind == 2) { // corona de gotitas que saltan en arco
		float x = q.x, y = (1. - UV.y);
		for (int i = 0; i < 5; i++) {
			float s = (float(i) - 2.) / 2.4 + (fract(seed * 17. + float(i) * .37) - .5) * .25;
			float t = ph;
			vec2 g = vec2(s * (.25 + t * .85), (t * 2.4 - t * t * 2.3) * (.55 + .45 * fract(seed * 7. + float(i) * .61)) );
			a = max(a, smoothstep(.13, .03, length((vec2(x, y) - g) * vec2(1., .8))));
		}
		a = max(a, .5 * smoothstep(.10, .0, abs(y - .05)) * smoothstep(.55, .2, abs(x)) * (1. - ph));
	} else if (kind == 7) {
		float l = length(q);
		a = smoothstep(.72, .86, l) * smoothstep(1., .9, l);
	} else if (kind == 3) {
		float l = length(q);
		a = smoothstep(1., .82, l);
		c *= .62 + .38 * clamp(1. - q.y * .6 - q.x * .3, 0., 1.3);
	} else if (kind == 5) {
		float w = (1. - q.y * q.y) * .62;
		a = step(abs(q.x), w);
		c = mix(vec3(.105, .080, .030), vec3(.060, .075, .026), seed) * tint.rgb * 2.2 * (FRONT_FACING ? 1. : .7);
	} else {
		float n = texture(puff, UV * .45 + seed * 7. + vec2(clock * .02, 0.)).r;
		a = smoothstep(1., .1, length(q)) * smoothstep(.30, .85, n);
		float z = texture(depth_tex, SCREEN_UV).r;
		vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2. - 1., z, 1.);
		a *= smoothstep(0., 2.2, VERTEX.z - vp.z / vp.w); // sin corte contra el suelo
	}
	ALBEDO = c;
	ALPHA = clamp(a * fade * tint.a, 0., 1.);
}
