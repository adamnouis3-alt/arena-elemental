// Ojo de la elfa: UV en milímetros reales centrada en el iris (eyes/build.py: uv = 0,5 + mm / 40).
shader_type spatial;
uniform sampler2D detail : filter_linear_mipmap, repeat_disable; // fibras del iris (MakeHuman, CC0)
uniform vec3 iris_col = vec3(0.40, 0.46, 0.50); // gris azulado
uniform float iris_r = 0.0062; // m
uniform vec2 gaze = vec2(0.0); // desvío del iris (m) sobre el globo; el globo no gira
uniform float side = 1.0; // (los dos ojos usan el mismo UV: no se invierte)
void fragment() {
	vec2 d = (UV - 0.5) * 0.04 - vec2(gaze.x * side, -gaze.y);
	float r = length(d) / iris_r;
	float a = atan(d.y, d.x);
	vec3 col = vec3(0.80, 0.77, 0.75) * (1.0 - 0.10 * smoothstep(1.4, 3.2, r)); // esclerótica, más oscura hacia los lados
	float rays = mix(1.0, texture(detail, d / (iris_r * 2.0) + 0.5).r * 2.0, 0.35) + 0.06 * sin(a * 41.0 + sin(a * 13.0) * 2.0);
	vec3 iris = mix(iris_col * 1.25, iris_col * 0.85, smoothstep(0.35, 0.8, r)) * rays;
	iris = mix(iris, iris_col * 0.35, smoothstep(0.82, 0.99, r)); // anillo
	iris = mix(vec3(0.02), iris, smoothstep(0.19, 0.25, r)); // pupila
	col = mix(iris, col, smoothstep(0.96, 1.06, r));
	ALBEDO = col * 0.85;
	ROUGHNESS = 0.08;
	SPECULAR = 0.45;
}
