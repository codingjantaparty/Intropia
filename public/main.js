import * as T from './three.module.js'
import {city,colors,car,person,auto} from './city.js'
import {stops,story,open as clearPath} from './sim.js'
const el=id=>document.getElementById(id)
const renderer=new T.WebGLRenderer({antialias:true})
renderer.domElement.id='world'
document.body.append(renderer.domElement)
const scene=new T.Scene(),camera=new T.PerspectiveCamera(63,1,.08,500)
function resize(){
 renderer.setPixelRatio(Math.min(devicePixelRatio,1.5))
 renderer.setSize(innerWidth,innerHeight)
 camera.aspect=innerWidth/innerHeight;camera.updateProjectionMatrix()
}
onresize=resize;resize()
scene.fog=new T.FogExp2(0xffbb99,.012)
scene.add(new T.HemisphereLight(0xfff3ef,0xffc1b3,1.85))
const sun=new T.DirectionalLight(0xffdfbb,2.13)
sun.position.set(-60,60,-24);scene.add(sun)
const sky=new T.Mesh(new T.SphereGeometry(350,36,24),new T.ShaderMaterial({
 side:T.BackSide,
 vertexShader:'varying vec3 dir;void main(){dir=position;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}',
 fragmentShader:`varying vec3 dir;
 void main(){
 vec3 d=normalize(dir);
 vec3 col=mix(vec3(1.,.68,.39),vec3(.99,.28,.33),smoothstep(.01,.34,d.y));
 col=mix(col,vec3(.18,.17,.55),smoothstep(.26,.8,d.y));
 float r=distance(d,normalize(vec3(-.095,.189,-1.)));
 gl_FragColor=vec4(col+vec3(1.,.63,.24)*(.34*exp(-7.*r)+1.-smoothstep(.061,.063,r)),1.);
 #include <colorspace_fragment>
 }`
}))
scene.add(sky)
city(scene)
function shadow(m,w,d){
 const mesh=new T.Mesh(new T.CircleGeometry(1,24),new T.MeshBasicMaterial({color:0x190e26,transparent:true,opacity:.55}))
 mesh.rotation.x=-Math.PI/2;mesh.scale.set(w,d,1);mesh.position.y=.042;m.add(mesh)
}
const traffic=[]
for(let i=0;i<10;i++){
 const r=auto();shadow(r,1.2,1.9);scene.add(r);traffic.push(r)
}
const gold=new T.MeshBasicMaterial({color:0xffd12b})
const ring=new T.Mesh(new T.TorusGeometry(3,.13,8,48),gold)
ring.rotation.x=Math.PI/2;scene.add(ring)
const marker=new T.Mesh(new T.OctahedronGeometry(.92),gold);marker.scale.y=1.42;scene.add(marker)
const socket=new WebSocket('ws://'+location.host)
let timeOffset=0,id,players=[],timer,audio,previous
const models=new Map(),keys=new Set()
function toast(text){
 clearTimeout(timer);el('notice').textContent=text
 timer=setTimeout(()=>el('notice').textContent='',2500)
}
function send(data){if(socket.readyState===1)socket.send(JSON.stringify(data))}
onkeydown=e=>{
 if(e.repeat)return
 audio??=new AudioContext()
 const k=e.key.toLowerCase()
 if(['e','r'].includes(k))send(k)
 else {keys.add(k);send([...keys])}
}
onkeyup=e=>{keys.delete(e.key.toLowerCase());send([...keys])}
onblur=()=>{keys.clear();send([])}
function tone(freq){
 if(!audio)return
 const osc=audio.createOscillator(),gain=audio.createGain()
 osc.type='triangle';osc.frequency.value=freq;osc.connect(gain);gain.connect(audio.destination)
 gain.gain.value=.2;gain.gain.exponentialRampToValueAtTime(.001,audio.currentTime+.48)
 osc.start();osc.stop(audio.currentTime+.5)
}
socket.onclose=e=>{clearTimeout(timer);el('notice').textContent=e.code===1013?'Room full':'Disconnected • Reload to join';el('online').textContent='Offline'}
socket.onmessage=e=>{
 const data=JSON.parse(e.data)
 if(!data.players){id=data.id;return}
 players=data.players
 timeOffset=data.time-performance.now()
 el('online').textContent=players.length+' / 8 online'
 for(const m of models.values()){
  m.vehicle.visible=m.body.visible=false;m.tag.hidden=true
 }
 for(const p of players){
  if(!models.has(p.id)){
   const vehicle=car(p.id),body=person(colors[p.id]),tag=document.createElement('div')
   shadow(vehicle,1.55,2.81);shadow(body,.48,.48)
   scene.add(vehicle,body);document.body.append(tag);tag.className='tag'
   tag.textContent='Player '+(p.id+1)
   models.set(p.id,{vehicle,body,tag,x:p.x,z:p.z,a:p.a})
  }
   const m=models.get(p.id)
   if(p.horn&&!m.horn){tone(390);tone(493)}
   m.horn=p.horn
   m.vehicle.visible=true;m.body.visible=!!p.car
   if(p.id===id){
    if(previous!==undefined&&previous!==p.stage){
     toast((p.late?'Late • ':'')+story[previous].done)
     tone(p.late?330:880)
    }
    previous=p.stage
    const mission=story[p.stage]
    el('cash').textContent='₹ '+p.cash.toLocaleString('en-IN')
    el('mode').textContent=p.car?'Enter car':'Exit car'
    el('chapter').textContent='CHAPTER '+String(p.stage+1).padStart(2,'0')
    el('pay').textContent=mission.pay<0?'−₹'+(-mission.pay):mission.pay>0?'+₹'+mission.pay:''
    el('place').textContent=mission.title+' • '+stops[mission.place][2]
    el('brief').textContent=mission.brief
    el('clock').textContent=p.timeLeft===null||p.timeLeft===undefined?'':(p.timeLeft>0?'Time left: '+Math.ceil(p.timeLeft)+'s':'Time up')
    el('speed').textContent=String(Math.round(Math.abs(p.v)*3.6)).padStart(3,'0')
    el('meter').style.width=Math.abs(p.v)*3.125+'%'
   }
 }
}
const ctx=el('map').getContext('2d')
function radar(p,x,z){
 ctx.fillStyle='#222036';ctx.fillRect(0,0,360,360)
 const point=(u,v)=>[180+(u-p.x)*1.65,180+(v-p.z)*1.65]
 ctx.fillStyle='#59546b'
 for(let i=-108;i<=108;i+=54){
  ctx.fillRect(...point(i-7,-116),23,383)
  ctx.fillRect(...point(-116,i-7),383,23)
 }
 const dot=(u,v,c,r)=>{
  let [a,b]=point(u,v),f=Math.max(1,Math.hypot(a-180,b-180)/155)
  ctx.beginPath();ctx.arc(180+(a-180)/f,180+(b-180)/f,r,0,Math.PI*2)
  ctx.fillStyle=c;ctx.fill()
 }
 ctx.strokeStyle='#ffda57';ctx.lineWidth=6;ctx.beginPath();ctx.moveTo(180,180)
 const vertical=Math.abs(p.x-Math.round(p.x/54)*54)<10
 ctx.lineTo(...point(vertical?p.x:x,vertical?z:p.z));ctx.lineTo(...point(x,z));ctx.stroke()
 dot(x,z,'#ffcf36',13)
 for(const q of players)if(q.id!==id)dot(q.x,q.z,'#5dffdf',9)
 if(p.car)dot(p.car.x,p.car.z,'#ff6633',9)
 ctx.save();ctx.translate(180,180);ctx.rotate(p.a);ctx.fillStyle='white'
 ctx.beginPath();ctx.moveTo(0,-20);ctx.lineTo(15,16);ctx.lineTo(0,9);ctx.lineTo(-15,16);ctx.fill();ctx.restore()
 ctx.fillStyle='white';ctx.font='bold 24px Arial';ctx.fillText('N',171,33)
}
let last=0
function draw(ms){
 requestAnimationFrame(draw)
 const p=players.find(q=>q.id===id)
 if(!p)return
 const k=1-Math.exp(-.021*(ms-last));last=ms
 for(const q of players){
  const m=models.get(q.id)
  for(const key of ['x','z','a'])m[key]+=(q[key]-m[key])*k
  const v=q.car||m
  m.vehicle.position.set(v.x,0,v.z);m.vehicle.rotation.y=-v.a
  m.body.position.set(m.x,Math.abs(Math.sin(ms*.012)*q.v*.018),m.z);m.body.rotation.y=-m.a
 }
 const m=models.get(id),sx=Math.sin(m.a),cz=Math.cos(m.a)
 let d=p.car?4.4:8
 while(d>1&&!clearPath(m.x-sx*d,m.z+cz*d,.5))d-=.25
 camera.position.set(m.x-sx*d,p.car?2.6:3.95,m.z+cz*d)
 camera.lookAt(m.x+sx*5,1.1,m.z-cz*5);camera.updateMatrixWorld()
 sky.position.copy(camera.position)
 for(const q of players)if(q.id!==id){
  const {tag,x,z}=models.get(q.id)
  const pt=new T.Vector3(x,2.55,z).project(camera)
  tag.hidden=pt.z>1||pt.z<0||Math.hypot(x-m.x,z-m.z)>48
  tag.style.left=(pt.x+1)*50+'%';tag.style.top=(1-pt.y)*50+'%'
 }
 traffic.forEach((r,i)=>{
  const t=((ms+timeOffset)*.006+96+i*89)%232-116,dir=i%2?1:-1
  r.position.set((Math.floor(i/2)-2)*54+dir*5.3,0,dir*t)
  r.rotation.y=dir===1?Math.PI:0
 })
 const [x,z]=stops[story[p.stage].place]
 ring.position.set(x,.16,z);marker.position.set(x,3.6+.35*Math.sin(ms*.004),z);marker.rotation.y=ms*.002
 const needCar=story[p.stage].kind==='drive'
 el('mission').textContent=(p.car?(Math.hypot(p.car.x-p.x,p.car.z)<4?'Press E to enter your car':'Return to your car'):needCar?'Bring a car':'Go on foot')+'  •  '+Math.round(Math.hypot(p.x-x,p.z-z))+' m'
 radar(p,x,z)
 renderer.render(scene,camera)
}
requestAnimationFrame(draw)

