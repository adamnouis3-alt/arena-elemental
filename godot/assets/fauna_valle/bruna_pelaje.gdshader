// Pelaje de Bruna: el mismo triplanar del StandardMaterial de Godot (uv1_triplanar, espacio de objeto),
// pero proyectado en la pose de REPOSO (posición y normal de enlace guardadas en UV2/CUSTOM0 del GLB).
// Así las formas (cuello al pastar, respiración) llevan el pelo pegado a la piel en vez de deslizarlo.
// El marco tangente de reposo se gira a la normal deformada (giro mínimo de Rodrigues) para iluminar bien.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 albedo : source_color = vec4(0.8029721, 0.62001395, 0.47364742, 1.0);
uniform sampler2D texture_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D texture_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float roughness : hint_range(0.0, 1.0) = 0.95;
uniform float specular : hint_range(0.0, 1.0) = 0.5;
uniform float normal_scale : hint_range(-16.0, 16.0) = 0.6;
uniform vec3 uv1_scale = vec3(3.5);
uniform float uv1_blend_sharpness = 4.0;

varying vec3 tri_pos;
varying vec3 tri_w;

// Gira v con la rotación mínima que lleva a (unitaria) a b (unitaria).
vec3 rot_min(vec3 v, vec3 a, vec3 b) {
	vec3 c = cross(a, b);
	float d = dot(a, b);
	if (d < -0.9999) {
		// Robusto si una forma futura llega a una normal antiparalela.
		vec3 axis = normalize(cross(a, abs(a.x) < 0.8 ? vec3(1., 0., 0.) : vec3(0., 1., 0.)));
		return 2.0 * axis * dot(axis, v) - v;
	}
	return v * d + cross(c, v) + c * (dot(c, v) / (1.0 + d));
}

void vertex() {
	vec3 rp = vec3(UV2, CUSTOM0.x);          // posición de reposo
	vec3 rn = normalize(CUSTOM0.yzw);        // normal de reposo
	vec3 dn = normalize(NORMAL);             // normal deformada por las formas
	vec3 an = abs(rn);
	// Marco tangente del triplanar de Godot, calculado en reposo
	vec3 t = normalize(vec3(0.0, 0.0, -1.0) * an.x + vec3(1.0, 0.0, 0.0) * an.y + vec3(1.0, 0.0, 0.0) * an.z);
	vec3 b = normalize(vec3(0.0, 1.0, 0.0) * an.x + vec3(0.0, 0.0, -1.0) * an.y + vec3(0.0, 1.0, 0.0) * an.z);
	TANGENT = rot_min(t, rn, dn);
	BINORMAL = rot_min(b, rn, dn);
	vec3 w = pow(an, vec3(uv1_blend_sharpness));
	tri_w = w / dot(w, vec3(1.0));
	tri_pos = rp * uv1_scale * vec3(1.0, -1.0, 1.0);
}

vec4 tri(sampler2D s) {
	return texture(s, tri_pos.xy) * tri_w.z + texture(s, tri_pos.zy) * tri_w.x
		+ texture(s, tri_pos.xz * vec2(1.0, -1.0)) * tri_w.y;
}

void fragment() {
	vec4 a = tri(texture_albedo);
	ALBEDO = albedo.rgb * a.rgb * COLOR.rgb;
	METALLIC = 0.0;
	SPECULAR = specular;
	ROUGHNESS = a.a * roughness;
	NORMAL_MAP = tri(texture_normal).rgb;
	NORMAL_MAP_DEPTH = normal_scale;
}
