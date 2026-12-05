// Arctic Blood Wolf fur shells. wolf_look.gd stacks the fur triangles in layers pushed out along
// smooth normals and combed back towards the tail (UV2.y = layer 0..1). Each strand is a tapered
// round hair: a random point per cell of a grid in wolf space, its radius shrinking to the tip.
// Two coats: dense short undercoat + sparser long guard hairs. Blood clumps and shortens the fur,
// the fur parts along the cuts.
shader_type spatial;
render_mode cull_back, depth_draw_opaque, diffuse_burley;

#include "res://assets/shaders/wolf_fur.gdshaderinc"

uniform float guard_density = 170.0;
uniform float under_density = 330.0;

varying float layer;

// 1 inside a hair at height h (0 root .. 1 tip); `len` = how far up this coat reaches
float hair(vec3 p, float density, float h, float len, float thick) {
	vec3 q = p * density;
	vec3 c = floor(q);
	vec3 o = vec3(h31(c), h31(c + 17.1), h31(c + 31.7)) * 0.6 + 0.2;
	float r = h31(c + 9.1);
	float top = len * (0.55 + 0.45 * r);
	float rad = thick * (1.0 - h / top) * (0.75 + 0.5 * h31(c + 5.3));
	return step(h, top) * step(length(fract(q) - o), rad);
}

void vertex() {
	wp = vec3(UV.x, UV.y, UV2.x);
	vid = COLOR.a * 8.0;
	vlum = dot(COLOR.rgb, vec3(0.3, 0.59, 0.11));
	layer = UV2.y;
}

void fragment() {
	vec2 mk = marks(wp);
	float b = blood_mask(wp, mk);
	// clotted fur is shorter and clumps together
	float clot = smoothstep(0.45, 1.0, b);
	// the fur parts only along the cut itself; strands either side overhang it
	float len = 1.0 - 0.45 * clot - 0.95 * smoothstep(0.35, 0.8, mk.x);
	float h = layer;
	float s = max(hair(wp, guard_density, h, len, 0.5 + 0.15 * clot), hair(wp + 3.7, under_density, h, len * 0.5, 0.6));
	if (s < 0.5) {
		discard;
	}
	vec3 fur = fur_col(wp, vlum);
	// guard-hair tips catch the light, roots sit in the coat's shadow
	fur *= mix(0.6, 1.0, h * h * (3.0 - 2.0 * h));
	ALBEDO = stain(fur, wp, b * mix(1.0, 0.8, h));
	ROUGHNESS = blood_rough(wp, b);
	SPECULAR = 0.2;
	BACKLIGHT = vec3(0.08) * (1.0 - clot);
	EMISSION = flash;
}
