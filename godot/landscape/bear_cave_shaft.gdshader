shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, blend_add, fog_disabled;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 tint : source_color = vec3(.64,.77,.94);
uniform float intensity = .17;
varying vec3 proxy_position;
varying vec3 camera_position;

void vertex() {
	proxy_position=VERTEX;
	camera_position=(inverse(MODEL_MATRIX)*vec4(INV_VIEW_MATRIX[3].xyz,1.0)).xyz;
}

void fragment() {
	// Analytic density through a finite ellipsoid, clipped by the actual opaque scene depth.
	vec3 ray=normalize(proxy_position-camera_position);
	float middle=-dot(camera_position,ray);
	float dist2=dot(camera_position,camera_position)-middle*middle;
	if (dist2>=1.0) { discard; }
	float radius=sqrt(max(0.0,1.0-dist2));
	float near_at=max(0.0,middle-radius);
	float scene_z=texture(scene_depth,SCREEN_UV).r;
	vec4 scene=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.0-1.0,scene_z,1.0);
	vec3 scene_world=(INV_VIEW_MATRIX*vec4(scene.xyz/max(scene.w,0.00001),1.0)).xyz;
	vec3 scene_local=(inverse(MODEL_MATRIX)*vec4(scene_world,1.0)).xyz;
	float far_at=min(middle+radius,dot(scene_local-camera_position,ray));
	if (far_at<=near_at) { discard; }
	float a=near_at-middle;
	float b=far_at-middle;
	float density=max(0.0,radius*radius*(b-a)-(b*b*b-a*a*a)/3.0);
	vec3 p=camera_position+ray*(near_at+far_at)*.5;
	float ribbons=.86+.14*sin(16.0*p.x+6.0*p.y+.45*sin(TIME*.34+p.z*4.0));
	ALBEDO=tint;
	ALPHA=min(.34,intensity*density*ribbons);
}
