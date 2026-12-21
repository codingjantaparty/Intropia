shader_type spatial;
render_mode cull_disabled;
uniform vec4 paint : source_color;
uniform vec4 damage;
uniform float side;
varying vec3 local;
void vertex(){ local=VERTEX; }
void fragment(){
	vec3 c=paint.rgb;
	vec2 d=local.xz-vec2(.12,-.64);
	float r=length(d);
	if(local.z<-.1 && local.y>.92 && abs(local.x)<.73){
		float a=atan(d.y,d.x);
		if(damage.y>2.5 && r<.5+.08*sin(a*17.0))discard;
		float crack=abs(sin(11.0*a+.43*sin(r*65.0+a*4.0)));
		if(r<damage.y*.29 && (crack<.077 || abs(fract(r*13.0+.17*sin(a*10.0))-.5)<.033))c=vec3(.7,.82,.88);
		if(damage.y>=2.0 && length((d+vec2(.28,.1))*vec2(1.1,1.8))<.19+.025*sin(a*35.0))c=vec3(.18,.009,.016);
	}
	ALBEDO=c;
	ROUGHNESS=.16;
	ALPHA=c.r>.1?.77:.32;
}
