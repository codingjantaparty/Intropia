shader_type spatial;
render_mode cull_disabled;
uniform vec4 paint : source_color;
uniform bool textured;
uniform sampler2D paint_tex : source_color;
uniform vec4 damage;
uniform bool hood;
uniform bool lens;
uniform float light_level;
// x selects bumper, lid, door. y is the attachment side in local space.
uniform vec2 loose;
uniform vec4 structure;
varying float panel;
varying float flank;
varying float end;
uniform bool compact;
uniform float side;
varying vec3 local;
void vertex(){
	local=VERTEX;
	panel=0.;
	flank=0.;
	end=0.;
	if(dot(abs(structure),vec4(1.))+dot(abs(damage),vec4(1.))>=.001){
		float nose=local.z<0.0?structure.x:structure.y;
		float door=local.x<0.0?structure.z:structure.w;
		float tip=abs(local.z)/(compact?2.16:1.99);
		float width=abs(local.x)/(compact?.94:.87);
		end=nose*smoothstep(.47,1.,tip);
		flank=door*smoothstep(.48,.98,width)*(1.-smoothstep(.42,.94,tip));
		panel=max(end,flank);
		float bend=sin(15.*local.z+8.*local.x+11.*local.y);
		float crush=pow(max(end-.6,0.),1.55);
		VERTEX.z-=sign(local.z)*crush*(.071+.011*bend);
		VERTEX.x-=sign(local.x)*pow(max(flank-.7,0.),1.65)*(.041+.007*bend);
		VERTEX.y+=.012*crush*bend+.008*flank*bend;
		if(local.y<(compact?.77:.6))VERTEX.y-=min(.16,.03*end);
		else if(hood)VERTEX.y+=smoothstep(2.0,4.,end)*.19;
		NORMAL=normalize(NORMAL+.034*panel*vec3(bend,sin(local.z*27.),cos(local.y*19.)));
		float mirror=local.x<0.0?damage.z:damage.w;
		if(abs(local.x)>.86 && local.y>(compact?1.14:.89) && local.y<(compact?1.35:1.14) && abs(local.z+(compact?.51:.36))<.24 && mirror>.0){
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
}
void fragment(){
	vec3 c=textured?texture(paint_tex,UV).rgb:paint.rgb;
	float tip=abs(local.z)/(compact?2.16:1.99);
	float level=local.z<0.0?structure.x:structure.y;
	bool bumper=tip>.89 && local.y<(compact?.76:.56);
	bool lid=tip>.63 && abs(local.x)<.68 && local.y>(compact?.84:.69) && hood;
	bool door=abs(local.x)>(compact?.78:.72) && local.z>-.52 && local.z<.51 && local.y>.48 && local.y<(compact?1.22:.94) && hood;
	if(loose.x>0.){
		if(loose.x==1. && (!bumper || local.z*loose.y<0.))discard;
		if(loose.x==2. && (!lid || local.z*loose.y<0.))discard;
		if(loose.x==3. && (!door || local.x*loose.y<0.))discard;
	}else{
		if(level>=3. && bumper)discard;
		if(level>=5. && lid)discard;
		if((local.x<0.?structure.z:structure.w)>=5. && door)discard;
	}
	if(panel>.18){
		float along=flank>end?local.z:local.x;
		float rake=local.y+.045*along+.012*sin(along*11.);
		float streak=sin(rake*197.+.63*sin(along*21.));
		float belt=1.-smoothstep(.04,.07+panel*.031,abs(rake-.72));
		float scuff=belt*smoothstep(.14,.45,.48+.31*sin(along*7.+rake*39.)+.22*sin(along*17.));
		c*=1.-.065*panel;
		if(streak>.968-panel*.037)c=mix(c,vec3(.27,.255,.24),scuff*.87);
	}
	if(lens){
		if(level>=2.)c=vec3(.043,.04,.046);
		else {
			if(level>=1. && abs(sin(local.y*83.+local.x*32.+sin(local.x*87.)))<.13)c=vec3(.07);
			EMISSION=c*light_level*2.15;
		}
	}
	if(hood && damage.y>0.0 && local.y>(compact?1.0:.73) && length((local.xz+vec2(.08,1.51))*vec2(1.6,.92))<.26+.04*sin(local.x*83.0))c=vec3(.24,.012,.022);
	ALBEDO=c;
	ROUGHNESS=.39;
	METALLIC=.12;
}
