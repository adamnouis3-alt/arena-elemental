// Ojo del elfo: esclerótica, iris que se mueve con la mirada, córnea húmeda y brillo.
// Las coordenadas son las del esqueleto en reposo (elf_face.gd construye la malla así).
shader_type spatial;
render_mode cull_back;

uniform vec3 center;
uniform float x0; // |x| de los lagrimales: de dentro a fuera
uniform float x1;
uniform float top_y[9]; // borde de la abertura, muestreado de x0 a x1
uniform float bot_y[9];
uniform vec2 gaze; // desvío del iris (m)
uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_disable; // fibras del iris (MakeHuman, CC0); 0.5 = ni más ni menos
uniform float blink; // lo que ya tapa el párpado no se dibuja
uniform vec3 iris_col = vec3(0.298, 0.369, 0.439); // color medio del iris (elf_traits.gd); el azul de siempre

varying vec3 p;

void vertex() {
	p = VERTEX;
}

vec3 lin(float r, float g, float b) {
	return vec3(r, g, b) / 255.0; // el renderizador Compatibility ya trabaja en sRGB
}

float edge(bool top, float u) {
	float f = clamp(u, 0.0, 1.0) * 8.0;
	int i = int(min(floor(f), 7.0));
	return top ? mix(top_y[i], top_y[i + 1], f - float(i)) : mix(bot_y[i], bot_y[i + 1], f - float(i));
}

void fragment() {
	float u = (abs(p.x) - x0) / (x1 - x0);
	float top = edge(true, u);
	float bot = edge(false, u);
	// solo cerca de la abertura (va siempre por detrás de la piel: de lado se ve el globo entero)
	if (u < -0.3 || u > 1.3 || p.y > top + 0.0050 || p.y < bot - 0.0050) discard;
	if (blink > 0.02 && p.y > mix(top, bot, blink) + 0.0007) discard;
	vec2 d = p.xy - center.xy - gaze - vec2(sign(p.x) * 0.0005, 0.0); // como en el retrato: el iris algo hacia fuera
	// la córnea abulta: el iris se desplaza un poco según desde dónde se mira
	d -= (VIEW.xy / max(VIEW.z, 0.4)) * 0.0007 * vec2(-1.0, -1.0);
	float r = length(d) / 0.0059;
	float corner = smoothstep(0.35, 0.95, abs(u - 0.5) * 2.0);
	vec3 col = mix(lin(168.0, 157.0, 153.0), lin(132.0, 112.0, 108.0), corner);
	float a = atan(d.y, d.x);
	col *= 1.0 - 0.05 * corner * smoothstep(0.55, 1.0, sin(a * 17.0 + sin(r * 3.0) * 2.0)); // venitas
	// fibras de la textura, suaves, y rayos finos que salen de la pupila
	float rays = mix(1.0, texture(detail, d / 0.0118 * vec2(1.0, -1.0) + 0.5).r * 2.0, 0.32) + 0.07 * sin(a * 41.0 + sin(a * 13.0) * 2.0) + 0.05 * sin(a * 97.0);
	rays *= 1.0 + 0.14 * smoothstep(0.1, -0.9, sin(a)) * smoothstep(0.45, 0.7, r); // la mitad de abajo coge luz
	vec3 iris = mix(lin(104.0, 114.0, 122.0), lin(76.0, 94.0, 112.0), smoothstep(0.34, 0.55, r));
	iris = mix(iris, lin(66.0, 82.0, 100.0), smoothstep(0.55, 0.80, r)) * rays;
	iris = mix(iris, lin(36.0, 44.0, 54.0), smoothstep(0.80, 0.98, r));
	iris = mix(lin(18.0, 19.0, 22.0), iris, smoothstep(0.33, 0.43, r));
	iris *= 0.76 * iris_col / lin(76.0, 94.0, 112.0); // el color elegido, con las mismas fibras y anillos
	col = mix(iris, col, smoothstep(0.92, 1.08, r));
	col *= 1.0 - 0.42 * smoothstep(top - 0.0040, top + 0.0004, p.y); // sombra del párpado de arriba
	col *= 1.0 - 0.16 * (1.0 - smoothstep(bot, bot + 0.0022, p.y));
	vec3 glow = col * 0.03;
	glow += vec3(0.9) * (1.0 - smoothstep(0.55, 1.0, length(d - vec2(0.0020, 0.0016)) / 0.00072)); // brillo
	glow += vec3(0.10) * (1.0 - smoothstep(0.4, 1.0, length(d - vec2(-0.0017, -0.0021)) / 0.00070));
	ALBEDO = col;
	ROUGHNESS = 0.3;
	SPECULAR = 0.12;
	EMISSION = glow;
}
