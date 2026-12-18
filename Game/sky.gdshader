shader_type sky;
uniform vec3 solar = vec3(0.0,0.15,-0.99);
uniform float daylight = 0.0;
uniform float twilight = 1.0;
uniform float darkness = 0.0;
float hash(vec2 p) {
 return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);
}
void sky() {
 vec3 p=EYEDIR;
 float h=max(p.y,0.);
 vec3 day=mix(vec3(.83,.91,.99),vec3(.16,.51,.92),smoothstep(0.,.62,h));
 vec3 sunset=mix(vec3(1.,.66,.38),vec3(.99,.36,.44),smoothstep(0.,.31,h));
 sunset=mix(sunset,vec3(.23,.19,.49),smoothstep(.21,.74,h));
 vec3 night=mix(vec3(.165,.143,.305),vec3(.027,.047,.142),smoothstep(0.,.38,h));
 vec3 col=day*daylight+sunset*twilight+night*darkness;
 float streak=sin(47.*p.y+sin(10.*p.x)+sin(p.x*23.+p.z*14.)*.5);
 col+=.095*smoothstep(.7,1.,streak)*smoothstep(.11,.31,h)*(1.-smoothstep(.32,.6,h))*(1.-darkness*.91);
 float d=distance(p,solar);
 col+=vec3(.44,.30,.13)*exp(-6.*d)*(1.-darkness);
 float radius=mix(.061,.039,daylight);
 col=mix(col,vec3(1.,.98,.77),(1.-smoothstep(radius-.002,radius,d))*smoothstep(-.09,.01,solar.y));
 vec2 field=p.xz/(1.+h)*185.;
 float seed=hash(floor(field));
 float star=1.-smoothstep(.02,.17,length(fract(field)-.5));
 col+=vec3(.85,.87,1.)*star*step(.976,seed)*darkness*smoothstep(.04,.25,h);
 vec3 moon=normalize(vec3(-.15,.35,-1.));
 float r=distance(p,moon);
 col+=vec3(.32,.43,.66)*exp(-11.*r)*darkness;
 col=mix(col,vec3(.92,.95,1.),(1.-smoothstep(.038,.041,r))*darkness);
 COLOR=col;
}
