// (copia sin armadura: sin el acolchado oscuro bajo el cuello, se ve la piel entera)
// Piel del cuerpo (hy1). Sin textura pintada: color medio del cuello de la cabeza (albedo_4096, z -0,165…-0,10 = 0,814 0,671 0,601) más
// detalle procedural en espacio del modelo (manchas suaves de tono y poro fino como relieve, como los que da la normal de la cara).
// Mismo brillo, rim y rugosidad que skin.gdshader. Cerca del cuello el color se acerca más al de la cara para que la costura no se note.
shader_type spatial;
uniform vec3 skin : source_color = vec3(0.83, 0.68, 0.585);
uniform vec3 neck_skin : source_color = vec3(0.795, 0.655, 0.586);
uniform float blotch = 0.035;     // variación de tono (±)
uniform float pore = 0.00007;     // relieve del poro (m)
uniform float pore_scale = 900.0;
uniform mat4 skin_d = mat4(1.0);   // pose de Neck · inversa del reposo: el borde de arriba pesa a Neck
varying vec3 mp;
varying vec3 n_cuello;
varying float en_cima;
float h3(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float vnoise(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
void vertex() {
	mp = VERTEX;   // el degradado y el poro quedan como estaban; solo la costura usa el reposo de Neck
	vec3 rest = (inverse(skin_d) * vec4(VERTEX, 1.0)).xyz;
	vec3 radial = vec3(rest.x, 0.0, rest.z);
	vec3 n_rest = length(radial) > 0.004 ? normalize(radial + vec3(0.0, 0.16, 0.0)) : vec3(0.0, 0.15, 1.0);
	n_cuello = normalize((VIEW_MATRIX * vec4(normalize((skin_d * vec4(n_rest, 0.0)).xyz), 0.0)).xyz);
	float banda = smoothstep(-0.132, -0.110, rest.y) * (1.0 - smoothstep(-0.102, -0.078, rest.y));
	banda *= smoothstep(-0.02, 0.012, rest.z) * (1.0 - smoothstep(0.045, 0.070, abs(rest.x)));
	vec3 neck_o = (skin_d * vec4(0.0, -0.108, 0.012, 1.0)).xyz;
	en_cima = banda * (1.0 - smoothstep(0.045, 0.11, length(VERTEX - neck_o)));
}
void fragment() {
	float bl = vnoise(mp * 9.0) * 0.6 + vnoise(mp * 23.0) * 0.4;
	vec3 c = mix(neck_skin, skin, smoothstep(0.0, 0.12, -mp.y - 0.12));  // mp.y es la altura (glTF): cuello cerca de -0,12
	c = mix(c, vec3(0.795, 0.655, 0.586), en_cima * 0.8);   // el mismo tono que la cabeza en la costura
	c *= 1.0 + (bl - 0.5) * 2.0 * blotch;
	c *= 1.0 - 0.05 * smoothstep(-0.25, -1.1, mp.y);
	float h = (vnoise(mp * pore_scale) * 0.6 + vnoise(mp * pore_scale * 2.3) * 0.4 - 0.5) * pore;
	vec3 fwp = fwidth(mp); h *= 1.0 - smoothstep(0.0004, 0.0012, max(fwp.x, max(fwp.y, fwp.z)));   // el poro se apaga con la distancia: evita los puntos blancos por aliasing
	vec3 dpx = dFdx(VERTEX); vec3 dpy = dFdy(VERTEX);
	vec3 r1 = cross(dpy, NORMAL); vec3 r2 = cross(NORMAL, dpx); float det = dot(dpx, r1);
	vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	NORMAL = normalize(abs(det) * NORMAL - grad);
	NORMAL = normalize(mix(NORMAL, n_cuello, en_cima));
	ALBEDO = c;
	ROUGHNESS = mix(0.55, 0.66, en_cima); RIM = mix(0.075,0.0,en_cima); RIM_TINT = 0.7;
}
