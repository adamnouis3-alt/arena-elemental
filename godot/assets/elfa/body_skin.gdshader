// Piel del cuerpo (hy1). Sin textura pintada: color medio del cuello de la cabeza (albedo_4096, z -0,165…-0,10 = 0,814 0,671 0,601) más
// detalle procedural en espacio del modelo (manchas suaves de tono y poro fino como relieve, como los que da la normal de la cara).
// Mismo brillo, rim y rugosidad que skin.gdshader. Cerca del cuello el color se acerca más al de la cara para que la costura no se note.
shader_type spatial;
uniform vec3 skin : source_color = vec3(0.83, 0.68, 0.585);
uniform vec3 neck_skin : source_color = vec3(0.81, 0.67, 0.60);
uniform float blotch = 0.035;     // variación de tono (±)
uniform float pore = 0.00007;     // relieve del poro (m)
uniform float pore_scale = 900.0;
varying vec3 mp;
float h3(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float vnoise(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
void vertex() { mp = VERTEX; }
void fragment() {
	float bl = vnoise(mp * 9.0) * 0.6 + vnoise(mp * 23.0) * 0.4;
	vec3 c = mix(neck_skin, skin, smoothstep(0.0, 0.12, -mp.y - 0.12));  // mp.y es la altura (glTF): cuello cerca de -0,12
	c *= 1.0 + (bl - 0.5) * 2.0 * blotch;
	c *= 1.0 - 0.05 * smoothstep(-0.25, -1.1, mp.y);
	float h = (vnoise(mp * pore_scale) * 0.6 + vnoise(mp * pore_scale * 2.3) * 0.4 - 0.5) * pore;
	vec3 dpx = dFdx(VERTEX); vec3 dpy = dFdy(VERTEX);
	vec3 r1 = cross(dpy, NORMAL); vec3 r2 = cross(NORMAL, dpx); float det = dot(dpx, r1);
	vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	NORMAL = normalize(abs(det) * NORMAL - grad);
	c = mix(vec3(0.075, 0.060, 0.052), c, smoothstep(-0.30, -0.16, mp.y));   // bajo el cuello: acolchado oscuro (va armada de pies a cabeza; no debe asomar piel entre placas ni mallas)
	ALBEDO = c;
	ROUGHNESS = 0.55; RIM = 0.08; RIM_TINT = 0.7;
}
