// Barba del enano en tiras (Compatibility): misma luz por las dos caras, brillo a lo largo del pelo,
// brisa en las puntas y cobertura que no se pierde de lejos. Basado en el pelo del elfo.
shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(0.66, 0.58, 0.51);
uniform float sheen : hint_range(0.0, 1.0) = 0.11;
uniform float breeze : hint_range(0.0, 0.05) = 0.003;
uniform float cut : hint_range(0.0, 1.0) = 1.0;   // 0 = masa y trenzas (opacas)

varying vec3 strand;

void vertex() {
	float flex = UV2.x * UV2.x;
	float ph = UV2.y * 6.2831;
	VERTEX.x += breeze * flex * sin(TIME * 2.1 + ph + VERTEX.y * 9.0) * cut;
	VERTEX.z += breeze * flex * sin(TIME * 1.4 + ph * 1.7) * cut;
}

void fragment() {
	vec4 c = texture(albedo_tex, UV);
	vec2 px = UV * vec2(textureSize(albedo_tex, 0));
	float mip = 0.5 * log2(max(max(dot(dFdx(px), dFdx(px)), dot(dFdy(px), dFdy(px))), 1.0));
	ALBEDO = c.rgb * tint;
	ALPHA = mix(1.0, clamp(c.a * (1.2 + mip * 0.4), 0.0, 1.0), cut);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ROUGHNESS = 0.6;
	SPECULAR = 0.08;
	strand = BINORMAL;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float wrap = clamp((nl + 0.45) / 1.45, 0.0, 1.0);
	float att = LIGHT_IS_DIRECTIONAL ? mix(0.4, 1.0, ATTENUATION) : ATTENUATION;
	DIFFUSE_LIGHT += LIGHT_COLOR * att * wrap / PI;
	vec3 t = normalize(strand + NORMAL * 0.12);
	float th = dot(t, normalize(LIGHT + VIEW));
	float band = pow(max(1.0 - th * th, 0.0), 40.0);
	SPECULAR_LIGHT += LIGHT_COLOR * att * band * sheen * clamp(nl + 0.2, 0.0, 1.0) / PI;
}
