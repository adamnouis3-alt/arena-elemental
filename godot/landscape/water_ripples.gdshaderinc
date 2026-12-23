#include "res://landscape/weather_surface.gdshaderinc"
// Huellas en coordenadas del mundo, recortadas por la propia malla de agua.
uniform int water_ripple_count = 0;
uniform vec4 water_ripples[8]; // x, z, edad, intensidad (negativa en la estela)
uniform vec2 water_wake_dirs[8];

vec3 water_ripple(vec2 pt, float depth){
	vec2 slope = vec2(0.);
	float foam = 0.;
	for (int i=0; i<water_ripple_count; i++){
		vec4 pulse = water_ripples[i];
		vec2 delta = pt-pulse.xy;
		if (dot(delta,delta)>20.) continue;
		vec2 dir = water_wake_dirs[i];
		float along = dot(delta,dir);
		float is_wake = pulse.w<0. ? 1. : 0.;
		delta -= dir*along*.42;
		float dist = length(delta);
		float phase = dist-(.18+pulse.z*mix(2.95,1.9,is_wake));
		float tail = 1.-is_wake*smoothstep(-.20,.14,along);
		float envelope = (1.-smoothstep(.025,.38,abs(phase)))*tail;
		float strength = abs(pulse.w)*(1.-smoothstep(.03,1.18,pulse.z))*envelope;
		slope += delta/max(.12,dist)*sin(phase*16.)*.17*strength;
		foam += strength*(1.-smoothstep(.015,.13,abs(phase)))*mix(.73,.45,is_wake);
	}
	slope += wx_rings(pt,8.)*.34*(1.-smoothstep(.035,.15,length(fwidth(pt)))); // la lluvia pica el agua
	return vec3(slope,clamp(foam,0.,.68))*smoothstep(.015,.30,depth);
}
