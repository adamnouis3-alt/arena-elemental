// Short, view-space trace only over nearby water. Off-screen rays keep the native
// radiance/probe fallback. The real opaque depth excludes the water itself.
// Nonnegative only in comparison captures, so the two frames have identical wave phase.
uniform float water_fixed_time = -1.0;
uniform float reflection_gain : hint_range(0.0, 1.0) = 1.0;
uniform bool reflection_trace_v2 = true;

float water_scene_z(vec2 uv, float depth, mat4 inv_proj) {
	vec4 p = inv_proj * vec4(uv * 2.0 - 1.0, depth, 1.0);
	return p.z / max(.000001, p.w);
}
vec2 water_reflection_uv(vec3 ray_pt, mat4 proj) {
	vec4 clip = proj * vec4(ray_pt, 1.0);
	return clip.xy / max(.000001, clip.w) * .5 + .5;
}
vec4 water_reflection(
	vec3 at, vec3 normal, vec3 view_dir, float water_y, float coverage,
	mat4 proj, mat4 inv_proj, mat4 inv_view) {
	float cam_fade = 1.0 - smoothstep(25.0, 59.0, length(at));
	float weight = reflection_gain * cam_fade * coverage * (1.0 - smoothstep(.60,.84,dot(normal,view_dir)));
	if (weight < .015 || dot(normal, view_dir) < .02) return vec4(0.0);
	vec3 dir = reflect(-view_dir, normal);
	float rise = (inv_view * vec4(dir, 0.0)).y;
	if (rise < .035) return vec4(0.0);

	vec3 start = at + normal * .098;
	float last = .12;
	float last_gap = -.25;
	for (int i = 0; i < 8; i++) {
		float k = float(i + 1);
		float reach = .27 * k * k + .10 * k;
		vec3 sample_p = start + dir * reach;
		if (sample_p.z > -.10) break;
		vec2 uv = water_reflection_uv(sample_p, proj);
		if (any(lessThan(uv,vec2(.007))) || any(greaterThan(uv,vec2(.993)))) break;
		float d = textureLod(opaque_depth,uv,0.0).r;
		float delta = d > .00001 ? water_scene_z(uv, d, inv_proj) - sample_p.z : -40.0;
		if (delta >= 0.0 && last_gap < 0.0 && d > .00001) {
			float lo = last;
			float hi = reach;
			for (int refine = 0; refine < 3; refine++) {
				float mid = (lo + hi) * .5;
				vec3 mp = start + dir * mid;
				vec2 mu = water_reflection_uv(mp,proj);
				float md = textureLod(opaque_depth,mu,0.0).r;
				if (md > .00001 && water_scene_z(mu,md,inv_proj) >= mp.z) hi = mid;
				else lo = mid;
			}
			vec3 hit = start + dir * hi;
			vec2 hu = water_reflection_uv(hit,proj);
			float hd = textureLod(opaque_depth,hu,0.0).r;
			if (hd > .00001) {
				vec4 q = inv_proj * vec4(hu * 2.0 - 1.0,hd,1.0);
				vec3 hp = q.xyz / max(.000001,q.w);
				float h = (inv_view * vec4(hp,1.0)).y - water_y;
				// Reject riverbed/foreground leaks and soften screen-edge loss.
				float thickness = (1.0 - smoothstep(.16,.53,abs(hit.z - hp.z)));
				float bank = smoothstep(.13,.41,h);
				vec2 margin = min(hu,1.0-hu);
				float border = smoothstep(.018,.11,min(margin.x,margin.y));
				float travel = 1.0 - smoothstep(12.0,19.5,hi);
				float a = weight * thickness * bank * border * travel;
				if (a > .008) return vec4(min(textureLod(opaque_scene,hu,0.0).rgb,vec3(3.0)),a);
			}
		}
		last_gap = delta;
		last = reach;
	}
	return vec4(0.0);
}

// La normal de iluminación conserva las ondas finas. La búsqueda de reflejos pesa más
// la normal de ola grande para que árboles y rocas no parpadeen con las microondas.
vec3 water_view_at(vec2 uv, float depth, mat4 inv_proj) {
	vec4 hp = inv_proj * vec4(uv * 2.0 - 1.0, depth, 1.0);
	return hp.xyz / max(.000001, hp.w);
}

vec4 water_stable_reflection(
	vec3 at, vec3 normal, vec3 view_dir, float water_y, float coverage, float roughness, float reach_scale,
	mat4 proj, mat4 inv_proj, mat4 inv_view) {
	if (!reflection_trace_v2) {
		return water_reflection(at,normal,view_dir,water_y,coverage,proj,inv_proj,inv_view);
	}
	float dist = length(at);
	float camera_fade = 1.0 - smoothstep(25.0, 70.0, dist);
	float normal_angle = clamp(dot(normal,view_dir),0.0,1.0);
	float optical_fade = (1.0 - smoothstep(.59,.87,normal_angle));
	float polish = 1.0 - smoothstep(.12,.34,roughness);
	float strength = reflection_gain * coverage * camera_fade * optical_fade * mix(.67,1.0,polish);
	if (strength < .018 || normal_angle < .015) return vec4(0.0);

	vec3 view_up = vec3(inv_view[0].y,inv_view[1].y,inv_view[2].y);
	vec3 large_normal = normalize(mix(normal, view_up, .22 + .26 * (1.0-polish)));
	vec3 dir = reflect(-view_dir, large_normal);
	float rise = dot(dir,view_up);
	if (rise < .011) return vec4(0.0);
	strength *= smoothstep(.012,.065,rise);
	if (strength < .015) return vec4(0.0);

	float reach_limit = mix(19.0,44.0,clamp(reach_scale,0.0,1.0))
		* mix(.72,1.0,polish) * mix(.84,1.0,1.0-smoothstep(35.0,65.0,dist));
	vec3 start = at + large_normal * .098;
	float prior = .08;
	float prior_delta = -.25;
	int refined_crossings = 0;
	for (int i = 0; i < 8; i++) {
		float k = float(i + 1) / 8.0;
		float reach = .11 + reach_limit * (.09 * k + .91 * k * k);
		vec3 sample_p = start + dir * reach;
		if (sample_p.z > -.10) break;
		vec2 uv = water_reflection_uv(sample_p,proj);
		if (any(lessThan(uv,vec2(.007))) || any(greaterThan(uv,vec2(.993)))) break;
		float raw = textureLod(opaque_depth,uv,0.0).r;
		float delta = raw > .00001 ? water_scene_z(uv,raw,inv_proj) - sample_p.z : -40.0;
		if (delta >= 0.0 && prior_delta < 0.0 && raw > .00001) {
			vec3 opaque_p = water_view_at(uv,raw,inv_proj);
			float candidate_height = dot(opaque_p,view_up) + inv_view[3].y - water_y;
			// A raster depth crossing underneath the surface is never a mirror hit.
			if (candidate_height > .045) {
				float lo = prior;
				float hi = reach;
				for (int refine = 0; refine < 3; refine++) {
					float mid = (lo + hi) * .5;
					vec3 mp = start + dir * mid;
					vec2 mu = water_reflection_uv(mp,proj);
					float md = textureLod(opaque_depth,mu,0.0).r;
					if (md > .00001 && water_scene_z(mu,md,inv_proj) >= mp.z) hi = mid;
					else lo = mid;
				}
				vec3 hit = start + dir * hi;
				vec2 hu = water_reflection_uv(hit,proj);
				float hd = textureLod(opaque_depth,hu,0.0).r;
				if (hd > .00001) {
					vec3 hp = water_view_at(hu,hd,inv_proj);
					float above_surface = dot(hp,view_up) + inv_view[3].y - water_y;
					float err = abs(hit.z-hp.z);
					float soft_limit = mix(.62,.85,smoothstep(7.0,24.0,hi));
					float confidence = 1.0 - smoothstep(.16,soft_limit,err);
					float bank = smoothstep(.070,.37,above_surface);
					vec2 margin = min(hu,1.0-hu);
					float border = smoothstep(.014,.092,min(margin.x,margin.y));
					float travel = 1.0 - smoothstep(.73,1.035,hi / reach_limit);
					float alpha = clamp(strength * confidence * bank * border * travel,0.0,1.0);
					if (alpha > .012) return vec4(min(textureLod(opaque_scene,hu,0.0).rgb,vec3(3.0)),alpha);
				}
				refined_crossings += 1;
				if (refined_crossings >= 2) break;
			}
		}
		prior_delta = delta;
		prior = reach;
	}
	return vec4(0.0);
}

float water_reflection_mix(float alpha, float fresnel, vec2 classic) {
	if (!reflection_trace_v2) return alpha * (classic.x + classic.y * fresnel);
	// Confidence fades onto the original environment/probe/specular lighting.
	return alpha * (.415 + .535 * sqrt(max(fresnel,0.0)));
}
