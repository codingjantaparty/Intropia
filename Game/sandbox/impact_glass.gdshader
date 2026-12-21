shader_type spatial;
render_mode cull_disabled;
uniform vec4 paint : source_color;
uniform vec4 damage;
uniform float side;
uniform vec4 structure;
uniform bool compact;
varying vec3 local;
void vertex(){ local=VERTEX; }
void fragment(){
	vec3 c=paint.rgb;
	bool flank=abs(local.x)>(compact?.725:.69) && local.z>-.64 && local.z<1.6;
	float level=flank?(local.x<0.?structure.z:structure.w):(local.z<.35?structure.x:structure.y);
	float broken=flank?3.:4.;
	if(level>=broken)discard;
	if(level>=broken-1.){
		vec2 q=vec2(flank?local.z-.32:local.x-.21,local.y-(compact?1.36:1.13));
		float angle=atan(q.y,q.x);
		float web=abs(sin(angle*8.+.58*sin(length(q)*55.)));
		if(web<.105 || abs(sin(length(q)*59.+.79*sin(7.*angle)))<.075)c=vec3(.72,.86,.88);
	}
	vec2 d=local.xz-vec2(.12,compact?-.72:-.64);
	float r=length(d);
	if(local.z<-.1 && local.y>(compact?1.18:.92) && abs(local.x)<.73){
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
