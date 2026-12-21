shader_type spatial;
render_mode cull_disabled;
uniform sampler2D body_tex : source_color;
uniform mat4 model_to_body;
uniform vec4 structure;
uniform bool blown_0;
uniform bool blown_2;
uniform bool blown_3;
varying vec3 p;
varying float wear;
void vertex(){
	p=(model_to_body*vec4(VERTEX,1.)).xyz;
	vec3 q=p;
	float tip=(p.z<0.?structure.x:structure.y)*smoothstep(.57,1.31,abs(p.z));
	float flank=(p.x<0.?structure.z:structure.w)*smoothstep(.28,.68,abs(p.x));
	wear=max(tip,flank);
	float fold=sin(16.*p.z+12.*p.y+6.*p.x);
	q.z-=sign(p.z)*tip*tip*(.012+.0018*fold);
	q.x-=sign(p.x)*flank*flank*(.009+.002*fold);
	q.y+=wear*.008*fold;
	if(p.y<.42 && (p.z<-.88?blown_0:(p.z>.47 && (p.x<0.?blown_2:blown_3)))){
		q.y*=.75;
		q.x+=p.y*.34;
	}
	VERTEX=(inverse(model_to_body)*vec4(q,1.)).xyz;
}
void fragment(){
	vec3 c=texture(body_tex,UV).rgb*(1.-.075*wear);
	if(wear>.3 && abs(p.y-.77)<.1+.04*wear && sin(p.y*159.+sin(p.z*12.+p.x*7.)*3.)>.91-.09*wear)c=mix(c,vec3(.23,.18,.13),.83);
	if(p.z<-.89 && length(p.xy-vec2(0.,.862))<.115){
		if(structure.x>=2.)c=vec3(.036);
		else if(structure.x>=1. && abs(sin(71.*p.y+p.x*38.))<.17)c=vec3(.04);
	}
	if(p.z>1.19 && length(vec2(abs(p.x)-.55,p.y-.645))<.094 && structure.y>=2.)c=vec3(.04);
	if(p.z<-.72 && p.y>1.09 && p.y<1.46 && abs(p.x)<.47){
		if(structure.x>=4.)discard;
		if(structure.x>=3. && abs(sin(8.*atan(p.y-1.25,p.x)+sin(47.*p.y)))<.11)c=vec3(.76,.84,.84);
	}
	ALBEDO=c;
	ROUGHNESS=.57;
}
