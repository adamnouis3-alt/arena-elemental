float hash(vec3 p) { return fract(sin(dot(p, vec3(12.99, 78.23, 37.72))) * 43758.5); }
float noise3(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1,0,0)), f.x), mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x), mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}
varying vec3 mp;
void vertex() {
	float f = COLOR.b * COLOR.b;
	float a = VERTEX.y * 7.0 + VERTEX.x * 11.0;
	VERTEX.x += sway * f * sin(TIME * 2.1 + a);
	VERTEX.z += sway * f * sin(TIME * 1.6 + a * 0.7);
	mp = VERTEX;
}
float edge_of(vec3 p, float d) {
	return noise3(p * 14.0) * 0.6 + noise3(p * 37.0) * 0.25 + (1.0 - clamp(p.y / 1.9, 0.0, 1.0)) * 0.15 - d * 1.05;
}
bool gone(vec3 p, float d) { return d > 0.0 && edge_of(p, d) < 0.0; }
