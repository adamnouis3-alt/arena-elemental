// Arctic Blood Wolf skin: the dense undercoat under the fur shells, plus eyes, teeth, nose and
// tongue (see wolf_fur.gdshaderinc). Up close it is darker, like the roots between the strands;
// past the shells' range it brightens to stand in for the whole coat.
shader_type spatial;
render_mode cull_back, depth_draw_opaque, diffuse_burley;

#include "res://assets/shaders/wolf_fur.gdshaderinc"

uniform float shell_range = 34.0;

void vertex() {
	wp = vec3(UV.x, UV.y, UV2.x);
	vid = COLOR.a * 8.0;
	vlum = dot(COLOR.rgb, vec3(0.3, 0.59, 0.11));
}

void fragment() {
	int id = int(vid + 0.5);
	vec2 mk = marks(wp);
	float b = blood_mask(wp, mk);
	vec3 alb;
	float rough = 0.92;
	float spec = 0.25;
	vec3 em = flash;
	if (id == 0) { // fur
		float far = smoothstep(shell_range - 12.0, shell_range, length(VERTEX));
		alb = stain(fur_col(wp, vlum), wp, max(b, mk.x * 0.9)) * mix(0.62, 0.95, far);
		// raw cut: dark crust with a faint fleshy edge
		float crust = vnoise(wp * 90.0 + seed);
		vec3 cut = mix(vec3(0.26, 0.07, 0.06), vec3(0.08, 0.018, 0.014), smoothstep(0.45, 1.0, mk.x) * (0.6 + 0.4 * crust));
		alb = mix(alb, cut, smoothstep(0.05, 0.55, mk.x));
		rough = mix(blood_rough(wp, b), 0.55, mk.x);
	} else if (id == 1) { // teeth, claws
		alb = mix(vec3(0.74, 0.68, 0.56), blood_col(wp), b * 0.5);
		rough = 0.45;
	} else if (id == 2) { // nose leather, lips, gums
		alb = vec3(0.055, 0.045, 0.045);
		rough = 0.55;
		spec = 0.35;
	} else if (id == 3) { // eyes
		alb = eye_color;
		rough = 0.05;
		spec = 0.7;
		em += eye_color * eye_glow;
	} else { // tongue, inner ears
		alb = vec3(0.40, 0.11, 0.11);
		rough = 0.4;
	}
	ALBEDO = alb;
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = em;
}
