shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D cliff_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grit_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D soil_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D soil_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grit_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform mat4 floor_to_cave;
uniform bool gravel = false;
varying vec3 cave_pos;
varying flat vec3 cave_z_view;
varying flat vec3 cave_y_view;

float cell_hash(ivec2 cell) {
	uvec2 p = uvec2(cell);
	uint h = (p.x * 0x8da6b343u) ^ (p.y * 0xd8163841u);
	h ^= h >> 16u;
	h *= 0x7feb352du;
	h ^= h >> 15u;
	h *= 0x846ca68bu;
	return float(h >> 8u) * (1.0 / 16777216.0);
}

float noise2(vec2 p) {
	ivec2 cell = ivec2(floor(p));
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(cell_hash(cell), cell_hash(cell + ivec2(1, 0)), f.x),
		mix(cell_hash(cell + ivec2(0, 1)), cell_hash(cell + ivec2(1, 1)), f.x), f.y);
}

vec3 triplanar(sampler2D tex, vec3 p, vec3 weights) {
	return texture(tex, p.zy).rgb * weights.x +
		texture(tex, p.xz).rgb * weights.y +
		texture(tex, p.xy).rgb * weights.z;
}

float split_line(float phase, float width) {
	float pixel = fwidth(phase);
	return (1.0 - smoothstep(width, width + max(pixel, .018), abs(fract(phase) - .5))) *
		(1.0 - smoothstep(.12, .52, pixel));
}

void vertex() {
	cave_pos = (floor_to_cave * vec4(VERTEX, 1.0)).xyz;
	mat3 cave_to_view = mat3(VIEW_MATRIX * MODEL_MATRIX) * inverse(mat3(floor_to_cave));
	cave_z_view = normalize(cave_to_view[2]);
	cave_y_view = normalize(cave_to_view[1]);
}

void fragment() {
	vec2 p = cave_pos.xz;
	float broad = noise2(p * .39 + vec2(12.7, 4.5));
	float broken = noise2(p * 1.46 - vec2(6.4, 2.1));
	float patch = broad * .60 + broken * .40;
	float interior = smoothstep(-.9, 4.0, -p.y);
	float damp = smoothstep(.37, .73, patch) * interior;
	// Cold limestone takes over from the dusty approach, not the entire map.
	float chamber = smoothstep(13.0, 28.0, -p.y);
	if (gravel) {
		vec3 n = normalize(NORMAL);
		vec3 cave_x_view = normalize(cross(cave_y_view, cave_z_view));
		vec3 cave_normal = vec3(dot(n, cave_x_view), dot(n, cave_y_view), dot(n, cave_z_view));
		vec3 weights = pow(abs(cave_normal), vec3(3.0));
		weights /= weights.x + weights.y + weights.z;
		vec3 stone_tex = triplanar(cliff_tex, cave_pos * 3.7, weights);
		vec3 grain_tex = triplanar(grit_tex, cave_pos * 8.9, weights);
		float stone = dot(stone_tex, vec3(.299, .587, .114));
		float grain = dot(grain_tex, vec3(.299, .587, .114));
		vec2 rock_uv = p + cave_pos.y * vec2(.63, -.47);
		float weather = noise2(rock_uv * 8.4);
		float chips = noise2(rock_uv * 31.0);
		// UV.x lleva la cota del estrato inclinado. Las vetas cortas siguen
		// la laja y los cortes oblicuos interrumpen la veta en la cara rota.
		float bed = UV.x * 37.0 + weather * .26 + chips * .10;
		float seam = split_line(bed, .045) *
			smoothstep(.36, .70, weather + stone * .44) *
			mix(.22, 1.0, 1.0 - max(0.0, cave_normal.y));
		float fault = dot(cave_pos, vec3(11.0, -7.5, 5.4)) + weather * .82 + chips * .32;
		float fracture = split_line(fault, .022) * smoothstep(.48, .77, weather + grain * .42);
		float silt = smoothstep(.22, .78, COLOR.a + .41 * (weather - .5) + .29 * seam);
		float settled = smoothstep(.49, .75, weather + fracture * .31 - stone * .5);
		silt = max(silt, settled * smoothstep(.21, .84, cave_normal.y) * .54);
		float mineral = smoothstep(.18, .62, stone * .58 + grain * .72 + weather * .21);
		vec3 limestone = mix(vec3(.065,.073,.072), vec3(.221,.207,.176), mineral);
		limestone *= mix(.76, 1.16, COLOR.r) * mix(vec3(1.0), vec3(.84,.94,1.0), chamber);
		limestone *= 1.0 - seam * .29 - fracture * .26;
		vec3 earth = grain_tex * vec3(.61,.49,.36) * (1.0 - .16 * damp);
		ALBEDO = mix(limestone, earth, silt * .82) * (1.0 - damp * .15);
		ROUGHNESS = clamp(.85 + .11 * silt - .07 * damp + (grain - .25) * .14, .76, .98);
		SPECULAR = mix(.26, .17, silt);
		AO = clamp(1.0 - .17 * silt - .11 * seam - .08 * fracture, .68, 1.0);
		AO_LIGHT_AFFECT = .23;

		// Altura en metros. La derivada proyecta el relieve sobre cada cara,
		// incluidas las fracturas verticales sin tangentes de la malla.
		float h = stone * .007 + grain * .0027 - seam * .0019 - fracture * .0023;
		vec3 dx = dFdx(VERTEX);
		vec3 dy = dFdy(VERTEX);
		vec3 sx = cross(dy, n);
		vec3 sy = cross(n, dx);
		float area = dot(dx, sx);
		vec3 grad = (sx * dFdx(h) + sy * dFdy(h)) * sign(area) / max(abs(area), .00000001);
		NORMAL = normalize(n - grad * min(1.0, .69 / max(length(grad), .001)));
	} else {
		vec2 soil_uv = p * .71 + vec2(.42, .16);
		vec2 grit_uv = p * 1.32 - vec2(.19, .81);
		vec3 soil = texture(soil_tex, soil_uv).rgb;
		vec3 grit = texture(grit_tex, grit_uv).rgb;
		vec3 bedrock = texture(cliff_tex, p * .57 + vec2(.64, .37)).rgb;
		float grit_value = dot(grit, vec3(.299, .587, .114));
		float grit_mix = clamp(.21 + broken * .25 + broad * .20 + chamber * .11, .0, .73);
		float mineral = smoothstep(.40, .78, grit_value * .46 + broken * .52 + broad * .20 + chamber*.10);
		// El agua se concentra en regueros sinuosos y cortos dentro de las manchas húmedas.
		vec2 run = vec2((p.x + p.y * .19 + (broad - .5) * .83) * 2.85, p.y * .55);
		float thread = noise2(run + vec2(3.2, 8.5));
		float slick = smoothstep(.58, .86, thread) * smoothstep(.39, .69, patch) * interior;
		slick *= 1.0 - .46 * mineral;
		vec3 earth = mix(soil * vec3(.85, .73, .58), grit * vec3(.87, .81, .72), grit_mix);
		float rock_exposure = mineral * mix(.35,.76,chamber);
		vec3 rock_colour = mix(vec3(.85,.82,.74), vec3(.61,.70,.79), chamber);
		earth = mix(earth,bedrock * rock_colour,rock_exposure);
		float umber = smoothstep(.20, .79, broad*.61 + broken*.39);
		vec3 cave_earth = mix(vec3(1.0), mix(vec3(.50,.47,.42),vec3(.73,.65,.55),umber),interior);
		ALBEDO = earth * cave_earth * mix(vec3(1.0),vec3(.69,.78,.88),chamber) * (1.0 - .25 * damp - .14 * slick);
		ROUGHNESS = mix(mix(.89, .61, damp), .17, slick);
		SPECULAR = mix(.26, .53, max(damp * .64, slick));
		CLEARCOAT = .41 * slick;
		// El remate inclinado de la cámara pertenece al estrato, no al sedimento.
		float back_face = smoothstep(50.7,54.4,-p.y) * smoothstep(.13,.51,1.0-abs(dot(normalize(NORMAL),cave_y_view)));
		vec2 layer_uv = vec2(p.x*.68+cave_pos.y*.22, cave_pos.y*1.14 + p.y*.18);
		vec3 layered = texture(cliff_tex,layer_uv).rgb;
		float grain = noise2(layer_uv*7.0);
		vec3 gray_rock = mix(vec3(.020,.025,.028),vec3(.17,.18,.176),layered);
		ALBEDO = mix(ALBEDO,gray_rock*mix(.72,1.08,grain),back_face);
		ROUGHNESS = mix(ROUGHNESS,.81,back_face);
		SPECULAR = mix(SPECULAR,.30,back_face);
		CLEARCOAT *= 1.0-back_face;
		CLEARCOAT_ROUGHNESS = .22;
		AO = mix(.76, .97, smoothstep(.14, .67, grit_value));
		AO_LIGHT_AFFECT = .24;

		// La malla original carece de tangentes UV. La proyección XZ define su base.
		vec2 soil_bump = texture(soil_normal, soil_uv).rg * 2.0 - 1.0;
		vec2 grit_bump = texture(grit_normal, grit_uv).rg * 2.0 - 1.0;
		// Readable broken faces on the dry surface, almost flat across the water film.
		vec2 bump = mix(soil_bump, grit_bump, grit_mix) * mix(.57+chamber*.14, .075, slick);
		vec3 n = normalize(NORMAL);
		vec3 t = normalize(cross(n, cave_z_view));
		vec3 b = normalize(cross(t, n));
		NORMAL = normalize(n + t * bump.x - b * bump.y);
	}
}
