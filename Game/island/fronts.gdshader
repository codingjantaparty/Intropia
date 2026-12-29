shader_type spatial;
render_mode diffuse_lambert;
uniform float evening=0.;
float hash(vec2 p){
	vec3 v=fract(vec3(p.xyx)*.1031);
	v+=dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
void fragment(){
	float h=UV2.x;
	float seed=UV2.y;
	float y=UV.y;
	float x=UV.x;
	float base=4.35;
	float floors=max(1.,round((h-base)/3.48));
	vec2 grid=vec2(x/(2.74+.32*seed),(y-base)*floors/max(2.,h-base));
	vec2 loc=fract(grid);
	float u=abs(loc.x-.5);
	float v=loc.y;
	float variant=fract(seed*7.13);
	vec3 stone=mix(vec3(.44,.369,.277),vec3(.79,.73,.60),variant);
	vec3 wall=mix(vec3(.225,.059,.041),vec3(.485,.194,.089),variant);
	if(seed>.57)wall=stone*.80;
	if(seed<.11)wall=vec3(.22,.24,.224);
	vec3 trim=vec3(.81,.75,.60);
	vec3 glass=mix(vec3(.028,.055,.069),vec3(.111,.188,.245),v);
	vec3 paint=mix(vec3(.012,.072,.057),vec3(.022,.105,.127),variant);
	if(seed<.32)paint=vec3(.20,.019,.028);
	if(seed>.74)paint=vec3(.056,.044,.061);
	float detail=1.-smoothstep(16.,50.,length(VERTEX));
	vec3 color=wall;
	ROUGHNESS=.91;
	if(y>=h-.001 && abs(NORMAL.y)>.6 && abs(UV.y-h)<.01){
		color=vec3(.098,.101,.122);
	}else if(y<base){
		color=paint;
		if(y<.31)color=stone*.43;
		if(y>3.83 || (y>3.0 && y<3.13))color=trim*.86;
		if(y>3.55 && y<3.84)color=paint*.45;
		if(y>.32 && y<2.94 && u<.41){
			color=glass*vec3(.63,.86,1.1);
			if(u<.017 || abs(y-2.3)<.043 || u>.379)color=paint*.62;
			else if(hash(floor(grid+vec2(0.,.08)))>.43)EMISSION=vec3(.8,.42,.155)*(.13+.63*evening);
		}
		if(u>.44)color=stone*.65;
	}else{
		if(seed<.57 && detail>.01){
			vec2 brick=UV*vec2(3.6,8.);
			brick.x+=.5*mod(floor(brick.y),2.);
			color+=detail*(hash(floor(brick))-.5)*.052;
			color+=detail*.063*step(.926,max(fract(brick.x),fract(brick.y)));
		}
		if(v<.065 || y>h-.54)color=stone;
		if(y>h-.23)color=paint*.8;
		if(u<.274 && v>.128 && v<.82){
			color=trim;
			if(u<.226 && v>.177 && v<.763){
				color=glass;
				ROUGHNESS=.38;
				if(u<.012 || abs(v-.46)<.017 || abs(v-.61)<.009 || abs(v-.31)<.009)color=trim*.85;
				else if(hash(floor(grid)+seed)>.55)EMISSION=vec3(.98,.55,.21)*evening*.97;
			}
		}
		if(u<.324 && abs(v-.133)<.028)color=trim;
		if(u<.308 && abs(v-.837)<.025)color=stone*.72;
	}
	ALBEDO=color;
}

