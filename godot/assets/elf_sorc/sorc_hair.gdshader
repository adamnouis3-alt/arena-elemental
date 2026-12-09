// Pelo de la hechicera en tiras (Compatibility). Misma luz por las dos caras, brillo a lo largo del mechón,
// brisa en las puntas y cobertura que no se pierde de lejos.
shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;   // núcleo opaco y bordes suaves

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 tint : source_color = vec3(0.68, 0.67, 0.73);
uniform float cut : hint_range(0.2, 1.0) = 1.0;           // largo del pelo: 1 entero, menos = más corto (los hay de pelo corto)
uniform float sheen : hint_range(0.0, 1.0) = 0.20;
uniform float roots_end = 0.14;      // hasta aquí no oscurece la sombra propia de la piel (0 = nunca)
uniform float breeze : hint_range(0.0, 0.05) = 0.011;   // metros en las puntas
uniform vec3 wind = vec3(0.5, 0.0, -1.0);              // en el espacio del modelo

varying vec3 strand;
varying float along;   // 0 en la raíz

void vertex() {
	float flex = UV2.x * UV2.x;          // 0 en la raíz, 1 en las puntas
	float ph = UV2.y * 6.2831;           // cada mechón a su ritmo
	float gust = 0.6 + 0.4 * sin(TIME * 0.9 + VERTEX.x * 4.0) * sin(TIME * 0.41 + 1.3);
	vec3 w = normalize(wind);
	VERTEX += w * breeze * flex * gust * (0.55 + 0.45 * sin(TIME * 2.4 + ph + VERTEX.y * 8.0));
	VERTEX += cross(w, vec3(0.0, 1.0, 0.0)) * breeze * 0.7 * flex * sin(TIME * 3.3 + ph * 1.7 + VERTEX.y * 15.0);
}

void fragment() {
	vec4 c = texture(albedo_tex, UV);
	vec2 px = UV * vec2(textureSize(albedo_tex, 0));
	float mip = 0.5 * log2(max(max(dot(dFdx(px), dFdx(px)), dot(dFdy(px), dFdy(px))), 1.0));
	ALBEDO = c.rgb * tint;
	if (roots_end > 0.0) {
		ALBEDO *= 1.0 + 0.30 * (1.0 - smoothstep(0.03, roots_end, UV.y));   // la raíz sale en sombra: se aclara
	}
	ALPHA = clamp(c.a * (1.25 + mip * 0.35), 0.0, 1.0);
	if (cut < 1.0) {
		ALPHA *= 1.0 - smoothstep(cut - 0.08, cut, UV.y);
		if (UV.y > cut) { discard; }
	}
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;                // las normales son "de la cabeza": no se giran por detrás
	}
	ROUGHNESS = 0.55;
	SPECULAR = 0.1;
	strand = BINORMAL;
	along = UV.y;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float wrap = clamp((nl + 0.6) / 1.6, 0.0, 1.0);      // la luz se cuela entre los pelos
	// sombras del sol suavizadas: entre tiras salen rayas duras
	float near_skin = roots_end > 0.0 ? 1.0 - smoothstep(roots_end * 0.45, roots_end, along) : 1.0;
	float att = LIGHT_IS_DIRECTIONAL ? mix(0.55, 1.0, max(ATTENUATION, near_skin)) : ATTENUATION;
	DIFFUSE_LIGHT += LIGHT_COLOR * att * wrap / PI;
	vec3 t = normalize(strand + NORMAL * 0.12);
	float th = dot(t, normalize(LIGHT + VIEW));
	float band = pow(max(1.0 - th * th, 0.0), 48.0);
	SPECULAR_LIGHT += LIGHT_COLOR * att * band * sheen * smoothstep(0.14, 0.40, along) * clamp(nl + 0.35, 0.0, 1.0) / PI;
}
