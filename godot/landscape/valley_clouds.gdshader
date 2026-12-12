shader_type sky;

uniform sampler2D hdr : source_color, filter_linear_mipmap, repeat_enable;
uniform float rotation_u = 0.0;
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);
uniform float cloud_threshold = 0.54;
uniform float overcast = 0.0;

float hash_cell(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise_value(vec2 p) {
	vec2 cell = floor(p);
	vec2 t = fract(p);
	t = t * t * (3.0 - 2.0 * t);
	return mix(
		mix(hash_cell(cell), hash_cell(cell + vec2(1.0, 0.0)), t.x),
		mix(hash_cell(cell + vec2(0.0, 1.0)), hash_cell(cell + 1.0), t.x),
		t.y
	);
}

float cloud_field(vec2 p, float broad_shape) {
	mat2 turn = mat2(vec2(1.62, 1.17), vec2(-1.17, 1.62));
	return 0.55 * broad_shape
		+ 0.27 * noise_value(turn * p)
		+ 0.12 * noise_value(turn * (turn * p))
		+ 0.06 * noise_value(p * 8.1);
}

void sky() {
	vec3 ray = normalize(EYEDIR);
	vec2 uv = vec2(
		0.5 + atan(ray.x, ray.z) * 0.159154943 + rotation_u,
		clamp(acos(clamp(ray.y, -1.0, 1.0)) * 0.318309886, 0.0005, 0.9995)
	);
	vec3 background = textureLod(hdr, uv, 0.0).rgb * 0.77;
	float peak = max(background.r, max(background.g, background.b));
	background /= 1.0 + max(0.0, peak - 1.10) * 0.36;

	// A continuous directional projection keeps the cloud field free of longitude seams.
	float elevation = max(ray.y, 0.0);
	vec3 grey_sky = mix(vec3(0.59, 0.65, 0.70), vec3(0.33, 0.40, 0.48), sqrt(elevation));
	background = mix(background, grey_sky + min(background, vec3(1.0)) * 0.12, overcast);

	if (ray.y > 0.0) {
		vec2 p = ray.xz * vec2(2.6, 3.6) / (0.33 + ray.y) + vec2(8.2, -4.1);
		float broad_shape = noise_value(p);
		float field = cloud_field(p, broad_shape);
		float thickness = max(field - cloud_threshold + 0.025, 0.0);
		float opacity = 1.0 - exp(-thickness * mix(13.0, 20.0, overcast));

		// Estimate sunward shading by sampling the broad shape toward the sun.
		float sunward = noise_value(p + sun_direction.xz * 0.32) - broad_shape;
		float diffuse = clamp(0.54 - thickness * 1.8 - sunward * 0.75, 0.0, 1.0);
		float forward = pow(max(dot(ray, sun_direction), 0.0), 9.0);
		float warm = 1.0 - smoothstep(0.29, 0.66, sun_direction.y);
		vec3 silver = mix(vec3(1.29, 1.36, 1.41), vec3(1.53, 1.03, 0.70), warm);
		vec3 shade = mix(vec3(0.55, 0.65, 0.76), vec3(0.36, 0.38, 0.49), warm);
		vec3 cloud = mix(shade, silver, diffuse);
		cloud += silver * forward * exp(-thickness * 7.0) * 0.64;
		cloud = mix(cloud, mix(vec3(0.39, 0.45, 0.51), vec3(0.74, 0.79, 0.83), diffuse), overcast);
		float horizon_fade = smoothstep(0.0, 0.20, elevation);
		background = mix(background, cloud, opacity * horizon_fade);
	}

	// Keep the direct light in the scene, with a bounded contribution to sky radiance.
	COLOR = min(background, vec3(AT_CUBEMAP_PASS ? 3.5 : 18.0));
}
