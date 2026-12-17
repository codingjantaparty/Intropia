export const stops=[
 [-3,0,'Ghanta Ghar'],[-54,0,'Moti Bazaar'],[-54,-54,'Raja Cinema'],
 [54,-54,'Civil Lines'],[54,54,'Chai Chowk'],[0,54,'Station Road']
]
export function spawn(id){
 return {id,x:id%2?2:-3,z:33+14*Math.floor(id/2),a:0,v:0,car:null,cash:0,stage:0,horn:false}
}
export function reset(p){
 Object.assign(p,spawn(p.id),{cash:p.cash,stage:p.stage})
}
export function open(x,z,r){
 const lane=n=>Math.abs(n-Math.round(n/54)*54)
 return Math.max(Math.abs(x),Math.abs(z))<=118-r && Math.min(lane(x),lane(z))<=11-r
}
export function toggle(p){
 if(p.car){
  if(Math.hypot(p.x-p.car.x,p.z-p.car.z)<4){
   Object.assign(p,p.car,{car:null,v:0})
  }
 }else if(Math.abs(p.v)<2){
  const {x,z,a}=p
  for(const side of [-2,2]){
   const nx=x+side*Math.cos(a),nz=z+side*Math.sin(a)
   if(open(nx,nz,.35)){Object.assign(p,{car:{x,z,a},x:nx,z:nz,v:0});break}
  }
 }
}
export function tick(p,keys,dt){
 const axis=(a,b)=>Number(keys.includes(a))-Number(keys.includes(b))
 const steer=axis('d','a'),gas=axis('w','s')
 p.horn=!p.car&&keys.includes('h')
 if(p.car){
  p.a+=steer*3*dt
  p.v=gas*(keys.includes('shift')?7:3.6)
 }else{
  const brake=keys.includes(' ')
  const accel=gas*p.v<0?24:12
  p.v+=gas*accel*dt
  p.v=Math.sign(p.v)*Math.max(0,Math.abs(p.v)-(brake?32:gas?0.7:5)*dt)
  p.v=Math.max(-10,Math.min(32,p.v))
  p.a+=steer*dt*(brake?2.7:1.85)*Math.max(-1,Math.min(1,p.v/5))
 }
 const x=p.x+p.v*dt*Math.sin(p.a),z=p.z-p.v*dt*Math.cos(p.a)
 if(open(x,z,p.car ? .35 : 2.25)){p.x=x;p.z=z}
 else p.v*=-.22
 const [tx,tz]=stops[p.stage]
 if(!p.car&&Math.hypot(tx-p.x,tz-p.z)<5){
  p.cash+=p.stage%2?500:0
  p.stage=(p.stage+1)%stops.length
 }
}


