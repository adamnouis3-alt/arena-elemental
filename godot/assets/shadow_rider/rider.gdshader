// Jinete espectral con sus texturas propias (color, normales, ORM): lo suelto ondea y al morir se deshace. Sin brillos:
// lo negro (el hueco de la capucha) no refleja nada. Color de vértice b = suelto.
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_tex : filter_linear_mipmap_anisotropic;
uniform float sway = 0.012;
uniform float dissolve = 0.0;
uniform float lift = 1.3;
uniform vec3 tint = vec3(1.0);
uniform vec4 flash : source_color = vec4(0.0, 0.0, 0.0, 1.0); // destello al recibir un golpe
#include "rider_common.gdshaderinc"
void fragment() {
	if (gone(mp, dissolve)) discard;
	EMISSION = flash.rgb;
	vec3 orm = texture(orm_tex, UV).rgb;
	vec3 c = texture(albedo_tex, UV).rgb;
	vec3 l = c * lift;
	l = min(l, vec3(0.42) + max(l - vec3(0.42), vec3(0.0)) * 0.25); // remaches y filos sin quemarse (aquí el color va en sRGB)
	ALBEDO = l * tint;
	float lit = smoothstep(0.0, 0.012, c.r);
	SPECULAR = 0.4 * lit * (1.0 - 0.75 * smoothstep(0.7, 0.9, orm.g));
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = orm.g;
	METALLIC = orm.b * 0.8;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	// el revés de la ropa es sombra: por las roturas no se ve el fondo ni un forro claro
	if (!FRONT_FACING) {
		ALBEDO *= 0.08;
		SPECULAR = 0.0;
		METALLIC = 0.0;
		ROUGHNESS = 1.0;
	}
	// un hilo de luz en los bordes para separar la silueta, solo en la tela (rugosa y sin metal)
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO += vec3(0.030, 0.027, 0.024) * edge * smoothstep(0.7, 0.9, orm.g) * float(FRONT_FACING) * lit;
}
