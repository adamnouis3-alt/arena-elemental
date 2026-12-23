shader_type spatial;
render_mode diffuse_burley;
#include "res://landscape/weather_surface.gdshaderinc"

uniform sampler2D slate_grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 stone_position;
varying vec3 stone_normal;

void vertex() {
	stone_position = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	stone_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 face = normalize(stone_normal);
	vec3 blend = pow(abs(face), vec3(4.));
	blend /= dot(blend, vec3(1.));
	vec3 p = stone_position * 1.12;
	float mineral = texture(slate_grain, p.zy).r * blend.x
		+ texture(slate_grain, p.xz).r * blend.y
		+ texture(slate_grain, p.xy).r * blend.z;
	float layer = dot(stone_position, vec3(.34, 4.2, -.16)) + .42 * mineral;
	float cut = abs(fract(layer) - .5);
	float lamina = (1. - smoothstep(.045, .12 + fwidth(layer), cut))
		* (1. - smoothstep(.14, .57, fwidth(layer)));
	// Second, finer bedding so tops do not read as one flat plate.
	float fine = dot(stone_position, vec3(-.21, 11.5, .27)) + .9 * mineral;
	float split = (1. - smoothstep(.06, .16 + fwidth(fine), abs(fract(fine) - .5)))
		* (1. - smoothstep(.18, .6, fwidth(fine)));
	float quartz = smoothstep(.23, .58, mineral) * smoothstep(.15, .70, face.y);
	float damp = .62 + .25 * COLOR.g - .33 * quartz;
	// Warm charcoal with buff veins instead of the previous blue-grey (.095,.116,.126).
	vec3 slate = mix(vec3(.090, .083, .074), vec3(.205, .186, .158), quartz);
	slate = mix(slate, vec3(.072, .068, .063), .55 * split);
	// Trodden/weathered tops lighter, bedded flanks darker: the inset treads stop reading as decals.
	float lift = smoothstep(.55, .95, face.y);
	ALBEDO = slate * (.52 + .74 * mineral + .18 * COLOR.r) * (1. - lamina * .36) * mix(.84, .98, lift);
	// Micro relief from the same grain, no extra textures or tangents.
	float relief = .030 * mineral - .006 * lamina - .004 * split;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 sx = cross(dy, NORMAL);
	vec3 sy = cross(NORMAL, dx);
	float area = dot(dx, sx);
	vec3 gradient = (sx * dFdx(relief) + sy * dFdy(relief)) * sign(area) / max(abs(area), .000001);
	NORMAL = normalize(NORMAL - gradient * min(1., .6 / max(length(gradient), .001)));
	// Matte stone: the old .31 roughness mirrored the blue sky across every tread.
	ROUGHNESS = mix(.90, .58, damp * .8);
	SPECULAR = mix(.26, .38, damp);
	AO = 1. - lamina * .22 - split * .10 - COLOR.g * .12;
	WX_COVER(.62, 1.)
}
