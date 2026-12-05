// Arctic Blood Wolf: shared fur / blood / scar maths for wolf_fur.gdshader (skin) and
// wolf_fur_shell.gdshader (fur shells). Everything is procedural in the wolf's rest-pose space
// ("wolf space", metres, +z = snout, y = 0 at the paws), which wolf_look.gd bakes into
// UV (x, y) and UV2.x (z); COLOR.a carries the material id (×8) and COLOR.rgb the GLB's original
// painted colour (used only for its lightness, so the old dark saddle becomes a grey-tipped back).

uniform vec3 fur_light : source_color = vec3(0.76, 0.74, 0.70);
uniform vec3 fur_dark : source_color = vec3(0.60, 0.59, 0.57);
uniform vec3 fur_warm : source_color = vec3(0.77, 0.71, 0.61);
uniform vec3 blood_fresh : source_color = vec3(0.34, 0.035, 0.03);
uniform vec3 blood_dry : source_color = vec3(0.19, 0.055, 0.04);
uniform vec3 eye_color : source_color = vec3(0.62, 0.74, 0.80);
uniform float eye_glow = 0.0;
// base blood coverage; wounds (0..1, = damage taken) adds fresh blood on top
uniform float blood : hint_range(0.0, 1.0) = 0.65;
uniform float wounds : hint_range(0.0, 1.0) = 0.0;
uniform float scars : hint_range(0.0, 1.0) = 1.0;
uniform float seed = 0.0;
// hit flash (animEnt: emissive = col * flash * 4)
uniform vec3 flash = vec3(0.0);

varying vec3 wp;
varying flat float vid;
varying float vlum;

float h31(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.11, 0.23, 0.37));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(h31(i), h31(i + vec3(1.0, 0.0, 0.0)), f.x),
			mix(h31(i + vec3(0.0, 1.0, 0.0)), h31(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(h31(i + vec3(0.0, 0.0, 1.0)), h31(i + vec3(1.0, 0.0, 1.0)), f.x),
			mix(h31(i + vec3(0.0, 1.0, 1.0)), h31(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

float fbm3(vec3 p) {
	return 0.5 * vnoise(p) + 0.3 * vnoise(p * 2.03 + 7.1) + 0.2 * vnoise(p * 4.11 + 3.3);
}

float blob(vec3 p, vec3 c, float r) {
	return 1.0 - smoothstep(0.0, r, length(p - c));
}

// A torn line on a plane: q = point on the plane relative to the wound centre.
// x = the cut itself (thin, ragged, tapering at both ends), y = a soft seep around it.
vec2 slash2(vec2 q, vec2 dir, float half_len, float w, float jag) {
	float along = dot(q, dir);
	float d = abs(q.x * dir.y - q.y * dir.x);
	d += (vnoise(vec3(along * 55.0, jag, 1.7)) - 0.5) * w * 1.2;
	float taper = 1.0 - smoothstep(0.0, half_len, abs(along));
	float cut = 1.0 - smoothstep(w * 0.2, w * (0.35 + 0.65 * taper), d);
	cut *= smoothstep(0.0, 0.25, taper);
	float seep = (1.0 - smoothstep(0.0, w * 5.0, d)) * smoothstep(0.0, 0.5, taper);
	return vec2(cut, seep);
}

// x = scar core (raw), y = seep where blood soaked the fur around it
vec2 marks(vec3 p) {
	float side = smoothstep(0.09, 0.2, abs(p.x));
	vec2 fl = vec2(p.z, p.y);
	vec2 sh = fl - vec2(0.30, 0.93);
	// the X on each shoulder ("wound / scar detail")
	vec2 m = max(slash2(sh, normalize(vec2(1.0, 0.8)), 0.15, 0.022, p.x * 9.0),
		slash2(sh + vec2(0.01, -0.012), normalize(vec2(1.0, -0.9)), 0.14, 0.02, p.x * 7.0));
	// three claw rakes on each haunch, uneven like a real swipe
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		vec2 R = normalize(vec2(0.3 + fi * 0.06, 1.0));
		m = max(m, slash2(fl - vec2(-0.40 + fi * 0.05, 0.90 - fi * 0.015), R, 0.10 - fi * 0.012, 0.014, fi * 3.1) * (1.0 - fi * 0.15));
	}
	m *= side;
	// a healed gash across the brow
	float face = smoothstep(0.84, 0.92, p.z);
	m = max(m, face * slash2(vec2(p.x - 0.03, p.y - 1.13), normalize(vec2(1.0, -0.55)), 0.07, 0.011, 5.0) * vec2(1.0, 0.6));
	return m * scars;
}

// 0..1 how soaked the fur is: chest, throat and muzzle (from feeding), paws (from walking in it),
// flanks around the wounds; broken into clumps and drips, with soft soaked-in edges.
float blood_mask(vec3 p, vec2 mk) {
	vec3 ap = vec3(abs(p.x), p.y, p.z);
	float reg = blob(p, vec3(0.0, 0.80, 0.64), 0.36);
	reg = max(reg, blob(p, vec3(0.0, 0.97, 0.84), 0.26));
	reg = max(reg, 0.9 * blob(p, vec3(0.0, 0.96, 1.10), 0.17));
	reg = max(reg, 0.75 * (1.0 - smoothstep(0.0, 0.16, p.y)));
	reg = max(reg, 0.55 * blob(ap, vec3(0.28, 0.86, 0.25), 0.3));
	reg = max(reg, 0.45 * blob(ap, vec3(0.26, 0.86, -0.45), 0.28));
	reg = max(reg, 0.5 * blob(ap, vec3(0.20, 0.45, 0.42), 0.3)); // forelegs, splashed from the chest
	reg = max(reg, 0.45 * blob(ap, vec3(0.14, 1.12, 0.92), 0.16)); // cheeks / face smears
	reg = max(reg, 0.35 * (1.0 - smoothstep(0.2, 0.55, p.y)));
	float amt = clamp(blood + wounds * 0.7, 0.0, 1.6);
	float n = fbm3(p * vec3(8.0, 6.0, 8.0) + seed);
	float drip = fbm3(vec3(p.x * 22.0, p.y * 3.0, p.z * 22.0) + seed * 1.3);
	float v = reg * amt * 1.5 + (n - 0.5) * 0.9 + (drip - 0.5) * 0.7 * reg - 0.4;
	v += smoothstep(0.6, 0.85, drip) * amt * 0.45 * (0.3 + reg);
	// blood clots unevenly in the fur around the cuts
	float clump = fbm3(p * 30.0 + seed * 0.9);
	v += mk.y * (0.3 + 0.5 * amt) * smoothstep(0.3, 0.65, clump);
	return smoothstep(-0.05, 0.3, v);
}

vec3 blood_col(vec3 p) {
	float wet = vnoise(p * 11.0 + seed * 2.0);
	return mix(blood_dry, blood_fresh, smoothstep(0.35, 0.8, wet) * (0.4 + 0.6 * wounds));
}

// fur stained by blood: thin stain = rusty pink, soaked = dark clotted red-brown
vec3 stain(vec3 fur, vec3 p, float b) {
	vec3 rust = mix(fur, vec3(0.46, 0.25, 0.20), 0.7);
	vec3 c = mix(fur, rust, smoothstep(0.0, 0.4, b));
	return mix(c, blood_col(p), smoothstep(0.3, 0.9, b));
}

float blood_rough(vec3 p, float b) {
	float wet = smoothstep(0.35, 0.8, vnoise(p * 11.0 + seed * 2.0)) * (0.3 + 0.7 * wounds);
	return mix(0.92, mix(0.8, 0.35, wet), smoothstep(0.4, 1.0, b));
}

// natural arctic coat: grey-tipped back, cream belly and legs, slow tonal variation
vec3 fur_col(vec3 p, float lum) {
	vec3 c = mix(fur_dark, fur_light, smoothstep(0.03, 0.32, lum));
	c = mix(c, fur_warm, 0.45 * (1.0 - smoothstep(0.35, 0.75, p.y)));
	c *= 0.9 + 0.13 * fbm3(p * 4.0 + seed * 0.3);
	return c;
}
