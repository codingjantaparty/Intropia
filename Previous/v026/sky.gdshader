shader_type sky;
void sky() {
 vec3 p=EYEDIR;
 float h=max(p.y,0.);
 vec3 col=mix(vec3(1.,.72,.45),vec3(.99,.41,.45),smoothstep(0.,.31,h));
 col=mix(col,vec3(.25,.23,.55),smoothstep(.2,.74,h));
 float d=distance(p,normalize(vec3(.10,.18,-1.)));
 col+=vec3(.44,.32,.14)*exp(-6.*d);
 col=mix(col,vec3(1.,.98,.77),1.-smoothstep(.063,.065,d));
 float streak=sin(47.*p.y+sin(10.*p.x)+sin(p.x*23.+p.z*14.)*.5);
 col+=.1*smoothstep(.7,1.,streak)*smoothstep(.11,.31,h)*(1.-smoothstep(.32,.6,h));
 COLOR=col;
}
