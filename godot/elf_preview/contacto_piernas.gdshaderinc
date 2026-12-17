uniform vec3 fit_hip_l;
uniform vec3 fit_knee_l;
uniform vec3 fit_ankle_l;
uniform vec3 fit_hip_r;
uniform vec3 fit_knee_r;
uniform vec3 fit_ankle_r;
uniform bool fit_ready = false;
uniform float fit_margin = .005;
uniform float fit_stride = 0.0;
uniform bool fit_idle = false;
vec4 leg_slice(vec3 h, vec3 k, vec3 a, float y) {
	vec3 c;
	vec2 r;
	if (y >= k.y) {
		float t = clamp((h.y-y)/max(h.y-k.y,.025),0.0,1.0);
		c = mix(h,k,t);
		r = vec2(mix(.146,.076,pow(t,1.12)),mix(.126,.076,pow(t,.77)))
			- vec2(.002,.011)*(1.0-fit_stride)*smoothstep(.06,.27,t)*(1.0-smoothstep(.52,.96,t));
		r += vec2(.031,.031) * fit_stride * (1.-smoothstep(.41,.88,t));
	} else {
		float t = clamp((k.y-y)/max(k.y-a.y,.025),0.0,1.0);
		c = mix(k,a,t);
		float bulge = exp(-pow((t-.31)/.24,2.0));
		r = mix(vec2(.076,.076),vec2(.054,.066),t) + vec2(.032,.024)*bulge*smoothstep(0.0,.15,t) + vec2(.048,.038)*fit_stride*smoothstep(0.0,.36,t);
	}
	return vec4(c.xz,r+vec2(fit_margin));
}
float ellipse_outer(vec2 mid, vec2 ray, vec4 slice) {
	vec2 rel=(mid-slice.xy)/slice.zw;
	vec2 dv=ray/slice.zw;
	float aq=dot(dv,dv);
	float bq=dot(rel,dv);
	float cq=dot(rel,rel)-1.;
	float discr=bq*bq-aq*cq;
	if (discr<=0.0) return 0.0;
	return max(0.0, (-bq+sqrt(discr))/max(aq,.0001));
}
vec3 guard_skirt(vec3 p) {
	if (!fit_ready) return p;
	if (fit_idle) return p;
	float ytop=max(fit_hip_l.y,fit_hip_r.y);
	float ybase=min(fit_ankle_l.y,fit_ankle_r.y)-.082;
	if (p.y > ytop+.065 || p.y < ybase-.004) return p;
	vec4 L=leg_slice(fit_hip_l,fit_knee_l,fit_ankle_l,p.y);
	vec4 R=leg_slice(fit_hip_r,fit_knee_r,fit_ankle_r,p.y);
	vec2 mid=(L.xy+R.xy)*.5;
	vec2 radial=p.xz-mid;
	float distance=length(radial);
	if (distance < .006) return p;
	vec2 ray=radial/distance;
	float outer=max(ellipse_outer(mid,ray,L),ellipse_outer(mid,ray,R));
	// A single sheet of cloth spans both legs; fill the unsupported valley
	// between the two leg contours instead of wrapping each shin separately.
	for (int i=1;i<=5;i++) {
		outer=max(outer,ellipse_outer(mid,ray,mix(L,R,float(i)/6.0)));
	}
	float ankle = 1.0-smoothstep(.03,.17,p.y-ybase);
	vec4 shoeL=vec4(L.x,L.y+.060,L.z+.026,L.w+.076);
	vec4 shoeR=vec4(R.x,R.y+.060,R.z+.026,R.w+.076);
	outer=max(outer,mix(outer,max(ellipse_outer(mid,ray,shoeL),ellipse_outer(mid,ray,shoeR)),ankle));
	float influence=smoothstep(-(.026+.039*fit_stride),.074-.056*fit_stride,ytop-p.y)*smoothstep(-.004,.065,p.y-ybase);
	float push=clamp(outer-distance,0.0,.200)*influence;
	p.xz+=ray*push;
	return p;
}
