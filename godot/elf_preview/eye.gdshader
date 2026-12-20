// Ojo de la elfa: UV en milímetros reales centrada en el iris (eyes/build.py: uv = 0,5 + mm / 40).
shader_type spatial;
uniform float character_night = 0.0;
uniform sampler2D detail : filter_linear, repeat_disable, hint_default_black; // fibras del iris, sin mipmaps: el mip bajo promedia el blanco de fuera del disco y el iris se quema a blanco
uniform vec3 iris_col = vec3(0.38, 0.445, 0.423); // gris azulado
uniform float emerald_power = 0.0;
uniform float iris_r = 0.00524; // m (0.0049 +10 %: el iris llena más la abertura; la pupila sigue siendo ~33 % del diámetro)
uniform float iris_aspect = 1.0; // alto/ancho del estiramiento de la malla del ojo (cara.gd): el iris se contraestira para seguir siendo un círculo
uniform vec2 gaze = vec2(0.0); // desvío del iris (m) sobre el globo; el globo no gira
uniform float side = 1.0; // (los dos ojos usan el mismo UV: no se invierte)
uniform vec2 iris_off = vec2(0.0); // m sobre el UV plano: centra el iris en la abertura (x positivo = hacia la nariz en los dos ojos)
uniform float push = 0.0; // m: hunde el globo hacia dentro de la cabeza (el ojo asomaba por delante del párpado)
varying float v_y;
uniform vec3 ctr = vec3(0.0);   // centro de la esfera (espacio de la malla)
uniform float infla = 1.0;      // escala uniforme de la esfera: sigue siendo esfera, pero llena el hueco bajo los párpados
uniform float cx = 0.0; // centro del globo en x (espacio de la malla)
uniform float ancho = 0.07;
uniform float nasal = 1.0;      // signo de dd.x hacia la nariz
uniform float fill = 0.0;   // luz de relleno propia (fracción del color): el globo no se queda gris cuando la cabeza baja y la luz principal ya no le da
uniform float crudo = 0.0;      // 1 = sin los retoques de forma (la malla del ojo ya viene moldeada desde Blender)
uniform vec2 relleno = vec2(0.0014, 0.0006); // m: cuánto se adelanta el globo hacia las esquinas y hacia los párpados (tapa el hueco que se veía de lado)
// Godot entrega VERTEX ya con el esqueleto aplicado: las cuentas de abajo (centros y umbrales en espacio del reposo) se hacían con el globo desplazado por la animación de la cabeza y la bola se deformaba / oscurecía al andar y correr. skin_d = pose del hueso Head · inversa de su reposo (lo pone cara.gd cada fotograma): se deshace, se calcula en reposo y se vuelve a aplicar.
uniform mat4 skin_d = mat4(1.0);
uniform float cierre = 0.0;   // 0..1 lo pone cara.gd. En 0 la sombra extra vale cero: el ojo abierto no cambia
void vertex() {
	mat4 inv = inverse(skin_d); vec3 V = (inv * vec4(VERTEX, 1.0)).xyz;
	vec2 q = ((UV - 0.5) * 0.04 - iris_off) / vec2(0.0150, 0.0075);
	float qxr = abs(q.x);
	V.y = ctr.y + (V.y - ctr.y) * infla * (1.0 + 0.07 * (1.0 - smoothstep(0.70, 1.20, qxr)));   // más alto solo hacia el centro: en los cantos asomaba un escalón
	V.z = ctr.z + (V.z - ctr.z) * infla;
	q *= 1.0 - smoothstep(0.95, 1.25, abs(q.x));   // pasada la esquina no se adelanta: ahí asomaba un bulto fuera de la piel
	V.x = cx + (V.x - cx) * (1.0 + ancho * q.x * q.x * (1.0 - smoothstep(0.8, 1.05, abs(q.x))));   // el globo se ensancha hacia las esquinas: de lado ya no se ve la piel rosada detrás de su borde
	float w = (V.x - cx) * (cx > 0.0 ? -1.0 : 1.0) / 0.0150;     // >0 hacia la nariz (esquina interna)
	float di = length((UV - 0.5) * 0.04 - iris_off) / iris_r;                      // distancia al iris en radios: el empuje no llega a él
	float wi = smoothstep(0.25, 0.85, w) * (1.0 - smoothstep(1.05, 1.35, w)) * smoothstep(1.3, 2.1, di);
	wi *= 1.0 - crudo;
	V.x += (cx > 0.0 ? -1.0 : 1.0) * 0.0035 * wi;               // la bola llega hasta el lagrimal
	V.z += 0.0030 * wi;
	vec2 dc = (UV - 0.5) * 0.04 - vec2(gaze.x * side, -gaze.y) - iris_off;
	V += normalize(mat3(inv) * NORMAL) * 0.00012 * (1.0 - smoothstep(0.60, 1.20, length(dc) / iris_r));   // córnea: el iris abomba un poco sobre la esclera
	V.z -= push; V.z += relleno.x * q.x * q.x + relleno.y * q.y * q.y; v_y = V.y;
	VERTEX = (skin_d * vec4(V, 1.0)).xyz;
}
void fragment() {
	vec2 d = (UV - 0.5) * 0.04 - vec2(gaze.x * side, -gaze.y) - iris_off;
	d.y *= 1.171 * iris_aspect;      // el UV del ojo mide un 17 % más en vertical que en horizontal: así el iris es un círculo de verdad
	float r = length(d) / iris_r;
	float a = atan(d.y, d.x);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	// esclerótica: blanco cálido, más oscuro y rosado hacia las esquinas y bajo el párpado de arriba
	vec3 col = vec3(0.84, 0.78, 0.71) * (1.0 - 0.10 * smoothstep(2.0, 4.0, r)) * (1.0 - 0.10 * fres);      // marfil grisáceo cálido, no blanco puro
	col = mix(col, vec3(0.90, 0.68, 0.65), 0.28 * smoothstep(2.4, 3.6, r));                 // rojo suave en los lagrimales
	vec2 dd = (UV - 0.5) * 0.04 - iris_off;                                                    // posición sobre el globo sin la mirada: los párpados no se mueven con ella
	float ao = smoothstep(0.40, 1.05, length(vec2(dd.x / 0.0150, dd.y / 0.0075)));            // oclusión: el blanco se oscurece hacia los bordes de la abertura y los lagrimales
	col *= 1.0 - 0.36 * ao;      // el blanco se curva y se oscurece hacia los párpados: se lee como esfera
	col = mix(col, col * vec3(1.0, 0.95, 0.94), smoothstep(0.7, 1.2, length(vec2(dd.x / 0.0150, dd.y / 0.0075))));   // y se tiñe de rosa donde toca la piel
	col *= 1.0 - 0.28 * smoothstep(0.0, 1.0, (v_y - 0.0468) / 0.0040);                        // sombra del párpado superior sobre el globo
	{
		float lyy = dd.y / 0.0075;      // -1 arriba ... +1 abajo
		float sombra_sup = 1.0 - smoothstep(-1.0, -0.38, lyy);      // ~30 % de arriba del globo: sombra suave del párpado superior
		col *= 1.0 - 0.42 * sombra_sup;
		col = mix(col, col * vec3(1.0, 0.86, 0.84), 0.55 * sombra_sup);      // y algo más rosada/cálida
		float rx = abs(dd.x) / 0.0150;
		col = mix(col, col * vec3(1.04, 0.80, 0.78), 0.40 * smoothstep(0.55, 1.0, rx) * smoothstep(1.5, 2.6, r));      // esquinas más oscuras y rosadas
		float ao_orb = smoothstep(0.55, 1.15, length(vec2(dd.x / 0.0150, dd.y / 0.0075)));      // oclusión de la cuenca
		col *= 1.0 - 0.20 * ao_orb;
	}
	col *= 0.97 + 0.03 * sin(dd.x * 900.0 + sin(dd.y * 400.0) * 3.0);                         // leve variación de tono (no es un blanco plano)
	// la textura trae una pupila negra enorme (hasta la mitad del radio) y blanco fuera del disco.
	// si el sample sale blanco (mip incompleto, textura sin cargar) no puede blanquear el iris: manda el dibujo procedural.
	float rtex = mix(0.34, 0.88, clamp((r - 0.18) / 0.82, 0.0, 1.0));
	vec2 idir = r > 1e-4 ? d / max(length(d), 1e-6) : vec2(1.0, 0.0);
	float tex = texture(detail, idir * rtex * 0.5 + 0.5).r;
	float blanco = smoothstep(0.90, 0.99, tex);
	float fibre = 0.55 + 0.45 * sin(a * 40.0 + sin(a * 7.0) * 2.0);
	fibre *= 0.80 + 0.20 * sin(a * 16.0 - r * 24.0);
	float spokes = 0.86 + 0.14 * sin(a * 27.0 + r * 36.0);
	float fino = 0.5 + 0.5 * sin(a * 95.0 + sin(a * 11.0 + r * 5.0) * 2.2) * sin(a * 41.0 - r * 14.0);      // fibras radiales finas
	fibre = mix(fibre, fibre * (0.55 + 0.9 * fino), 0.65);
	float rays = mix(fibre * spokes, clamp(tex * 1.55, 0.35, 1.1), 0.40 * (1.0 - blanco));
	vec3 iris = mix(iris_col * 1.18, iris_col * 0.58, smoothstep(0.25, 0.92, r));
	iris *= mix(0.62, 1.18, rays);
	iris *= vec3(0.92, 1.0, 1.07);      // azul-gris más rico
	float colar = exp(-pow((r - 0.42) / 0.055, 2.0));                                          // anillo claro alrededor de la pupila
	iris = mix(iris, iris * vec3(1.32, 1.16, 0.94) + vec3(0.05, 0.035, 0.02), colar * 0.72);
	iris = mix(iris, iris * 0.22 + iris_col * 0.04, smoothstep(0.76, 0.99, r));                 // anillo límbico
	iris *= 1.0 - 0.62 * smoothstep(0.80, 0.93, r) * (1.0 - smoothstep(0.985, 1.03, r)) - 0.20 * smoothstep(0.70, 0.84, r);      // anillo límbico oscuro en el borde
	iris = min(iris, vec3(0.50, 0.60, 0.72));                                                   // el iris no puede quemarse a blanco
	iris *= 1.0 - 0.55 * smoothstep(0.0, 1.0, (v_y - 0.0468) / 0.0040);                      // sombra del párpado
	float tapa = smoothstep(0.08, 0.40, cierre) * smoothstep(0.0, 1.0, (v_y - 0.0340) / 0.0090);   // al entornar, la sombra baja con el párpado y cae sobre el iris que aún se ve
	col *= 1.0 - 0.62 * tapa;
	iris *= 1.0 - 0.55 * tapa;
	float pup = 1.0 - smoothstep(0.215, 0.43, r);                                                // pupila ~33 % del diámetro, borde suave
	float energized = clamp(emerald_power,0.0,1.0);
	float emerald_disk = (1.0-smoothstep(.88,1.015,r))*(1.0-smoothstep(.055,.90,pup));
	float solar=exp(-pow((r-.57)/.065,2.0));
	float flare=(.56+.44*sin(a*24.0+r*12.0+TIME*2.7))*smoothstep(.23,.52,r)*(1.0-smoothstep(.76,.97,r));
	vec3 facet=mix(vec3(.020,.234,.079),vec3(.29,.83,.33),clamp(.24+rays*.40+solar*.26,0.,1.));
	iris=mix(iris,facet,energized*emerald_disk);

	iris = mix(iris, vec3(0.018, 0.018, 0.022), smoothstep(0.12, 0.82, pup));
	col = mix(iris, col * (1.0 - 0.22 * (1.0 - smoothstep(1.0, 1.5, r))), smoothstep(0.94, 1.04, r));   // el iris entra en el blanco con una sombra suave (apoyado en la bola)
	if (length(vec2(dd.x / 0.0150, dd.y / 0.0075)) > 1.35) discard;   // fuera de la abertura del ojo no se dibuja el globo: así no asoma por debajo del párpado ni con gestos
	// borde del párpado de abajo: sombra suave que envuelve el iris y la esclerótica (antes el corte era seco) y un menisco de lágrima húmedo justo en el borde
	float ly = clamp(dd.y / 0.0075, -1.5, 1.5);
	float abajo = smoothstep(0.35, 1.0, ly);
	
	col *= 1.0 - mix(0.06, 0.28, 1.0 - smoothstep(0.9, 1.5, r)) * smoothstep(-0.2, 0.95, ly);      // sombra del párpado de abajo: fuerte sobre el iris, casi nada en el blanco      // el párpado de abajo envuelve el iris con una sombra gradual, sin corte seco
	// línea de agua inferior: franja fina rosada y húmeda justo antes del borde, en vez de un corte oscuro
	float wl = smoothstep(0.40, 0.54, ly);
	
	// lagrimal (carúncula): bultito rosa suave en la esquina de la nariz con transición gradual
	float nx = dd.x * nasal / 0.0150;
	float car = smoothstep(0.80, 0.97, nx) * (1.0 - smoothstep(0.10, 0.50, abs(dd.y) / 0.0075));
	
	      // brillo más claro en el centro de la carúncula
	wl = 0.0;
	// esclerótica: venitas finas hacia las esquinas, leve tinte azulado arriba y variación suave
	float nz = sin(dd.x * 1900.0 + sin(dd.y * 900.0) * 2.6) * sin(dd.y * 1500.0 - dd.x * 700.0);
	float veins = smoothstep(0.82, 0.97, nz) * smoothstep(0.35, 0.95, abs(dd.x) / 0.0150) * smoothstep(1.5, 2.6, r);
	
	ALBEDO = col; vec3 relleno_luz = col * fill * mix(1.0,.12,character_night);
	vec2 hl = d / iris_r - vec2(0.38, -0.40);   // reflejo de la ventana en la córnea
	float menisco = wl * 0.07 + (1.0 - smoothstep(0.0, 0.10, abs(ly - 0.84))) * 0.06;      // hilo brillante de lágrima en el párpado de abajo
	EMISSION = relleno_luz + (vec3(menisco) + vec3(1.0) * (1.0 - smoothstep(0.10, 0.20, length(hl * vec2(1.0, 1.25)))) * 0.6 + vec3(1.0) * (1.0 - smoothstep(0.06, 0.12, length(d / iris_r - vec2(-0.30, 0.45)))) * 0.25) * mix(1.0,.075,character_night);
	EMISSION += energized*emerald_disk*(1.0-smoothstep(.22,.91,cierre))*vec3(.10,.74,.27)*(.22+.39*solar+.45*flare);
	ROUGHNESS = max(mix(0.30, 0.03, smoothstep(0.9, 1.1, r)), .11*character_night);      // la esclerótica menos pulida que la córnea: sin blanco vítreo
	CLEARCOAT = mix(0.30, 0.12, smoothstep(0.95, 1.15, r)) * mix(1.0,.54,character_night); CLEARCOAT_ROUGHNESS = 0.08;      // capa de lágrima: aspecto húmedo
	RIM = 0.15; RIM_TINT = 0.5;
	SPECULAR = mix(0.45, 0.9, smoothstep(0.9, 1.1, r));
}
