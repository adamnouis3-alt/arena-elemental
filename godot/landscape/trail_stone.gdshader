shader_type spatial;
uniform sampler2D stone_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 world_p;
varying vec3 world_n;
void vertex(){
 world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 world_n=MODEL_NORMAL_MATRIX*NORMAL;
}
void fragment(){
 vec3 n=normalize(world_n);
 vec3 a=pow(abs(n),vec3(3.0));
 a/=a.x+a.y+a.z+.001;
 vec3 c=texture(stone_tex,world_p.zy*.71).rgb*a.x+
        texture(stone_tex,world_p.xz*.74).rgb*a.y+
        texture(stone_tex,world_p.xy*.73).rgb*a.z;
 float layer=sin((world_p.y+world_p.x*.16)*10.);
 vec3 tint=mix(vec3(.50,.45,.36),vec3(.73,.73,.67),smoothstep(-.4,.78,n.y+.16*layer));
 float mineral=dot(c,vec3(.2126,.7152,.0722));
 vec3 limestone=mix(vec3(mineral)*vec3(1.09,1.08,1.02),c,.32);
 ALBEDO=(limestone*tint+vec3(.027,.027,.023))*(.87+.19*COLOR.rgb);
 ROUGHNESS=.91;
 SPECULAR=.32;
}
