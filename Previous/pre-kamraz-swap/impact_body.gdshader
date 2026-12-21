shader_type spatial;
render_mode cull_disabled;
uniform vec4 paint : source_color;
uniform vec4 damage;
uniform bool hood;
uniform float side;
varying vec3 local;
void vertex(){
	local=VERTEX;
	float mirror=local.x<0.0?damage.z:damage.w;
	if(abs(local.x)>.86 && local.y>.89 && local.y<1.14 && abs(local.z+.36)<.24 && mirror>.0){
		VERTEX.x*=mirror>1.5?.73:.86;
		VERTEX.y-=mirror>1.5?.21:.055;
	}
	if(hood){
		float f=1.0-smoothstep(.0,.68,length(local.xz-vec2(side*.72,-1.68)));
		float crease=sin(local.x*31.0+local.z*7.0)*.12;
		VERTEX.y-=min(.092,damage.x)*f*(.78+crease)*smoothstep(.54,.85,local.y);
		NORMAL=normalize(NORMAL+vec3(crease,0.,local.z+1.68)*damage.x*6.*f);
		VERTEX.z+=damage.x*f*.19;
	}
}
void fragment(){
	vec3 c=paint.rgb;
	if(hood && damage.y>0.0 && local.y>.73 && length((local.xz+vec2(.08,1.51))*vec2(1.6,.92))<.26+.04*sin(local.x*83.0))c=vec3(.24,.012,.022);
	ALBEDO=c;
	ROUGHNESS=.39;
	METALLIC=.12;
}
