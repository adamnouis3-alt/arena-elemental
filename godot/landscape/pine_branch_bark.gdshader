shader_type spatial;
#include "res://landscape/weather_surface.gdshaderinc"
uniform sampler2D bark_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_rough : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wp;
varying vec3 wn;
void vertex(){ if(wx_wind.z>.05) VERTEX+=inverse(mat3(MODEL_MATRIX))*wx_sway(MODEL_MATRIX[3].xyz,VERTEX.y); wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; wn=MODEL_NORMAL_MATRIX*NORMAL; }
void fragment(){
 vec3 weights=pow(abs(normalize(wn)),vec3(3.));
 weights/=max(dot(weights,vec3(1)),.001);
 vec3 p=wp*vec3(1.75,1.42,1.75);
 vec3 a=texture(bark_color,p.zy).rgb*weights.x+texture(bark_color,p.xz).rgb*weights.y+texture(bark_color,p.xy).rgb*weights.z;
 float r=dot(vec3(texture(bark_rough,p.zy).r,texture(bark_rough,p.xz).r,texture(bark_rough,p.xy).r),weights);
 ALBEDO=a*vec3(.77,.74,.66);
 ROUGHNESS=.67+.26*r;
 SPECULAR=.27;
	WX_COVER(.55, .8)
}
