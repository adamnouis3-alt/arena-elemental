shader_type sky;
uniform sampler2D hdr : source_color, filter_linear_mipmap, repeat_enable;
uniform float rotation_u = .38923069;
void sky() {
	vec3 d=normalize(EYEDIR);
	vec2 uv=vec2(fract(.5+atan(d.x,d.z)*.159154943+rotation_u),acos(clamp(d.y,-1.,1.))*.318309886);
	vec3 rgb=texture(hdr,uv).rgb*.77;
	float peak=max(rgb.r,max(rgb.g,rgb.b));
	rgb/=1.+max(0.,peak-1.10)*.36;
	// Do not bake a second direct sun into the reflection/ambient radiance cube.
	if (AT_CUBEMAP_PASS) rgb=min(rgb,vec3(3.5));
	else rgb=min(rgb,vec3(18.));
	COLOR=rgb;
}
