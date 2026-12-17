export const stops=[
 [-3,0,'Ghanta Ghar'],[-54,0,'Moti Bazaar'],[-54,-54,'Raja Cinema'],
 [54,-54,'Civil Lines'],[54,54,'Chai Chowk'],[0,54,'Station Road']
]
export const story=[
 {place:0,title:'Chai Run',kind:'walk',pay:100,brief:"Papa's salary is stuck. Run chai for Sharma Sweets.",done:'₹100 earned. Small, but it is something.'},
 {place:1,title:'Coaching Fees',kind:'walk',pay:150,brief:'Your cousin needs tuition fees by evening. Moti Bazaar pays cash.',done:'₹150. The clerk counted the notes twice.'},
 {place:3,title:'The Interview',kind:'drive',pay:800,limit:75,brief:'The IT firm in Civil Lines is hiring. Take the car. Do not be late.',done:'₹800 advance. The job is promised "by Monday".'},
 {place:2,title:'Bike Repair',kind:'walk',pay:200,brief:"Ravi bhai's scooter died near Raja Cinema. He pays what he can.",done:'₹200 and a promise of more "when the film money comes".'},
 {place:5,title:'Wedding Shift',kind:'drive',pay:300,brief:'Catering shift at a Station Road wedding. They pay after the baraat.',done:'₹300. Your shoes will never be the same.'},
 {place:4,title:'EMI Day',kind:'walk',pay:-500,brief:"The two-wheeler EMI is due. The branch at Chai Chowk does not care about your mood.",done:'₹500 gone. One month of peace, if you are lucky.'},
 {place:0,title:'Night Shift',kind:'drive',pay:600,limit:60,brief:'A call-centre cab run to Ghanta Ghar at 2 AM. Double pay. Keep your eyes open.',done:'₹600. The city never fully sleeps, and neither do you.'},
 {place:2,title:'Hospital Run',kind:'drive',pay:-300,brief:"Aai's checkup at the clinic near Raja Cinema. The bill arrives before the medicines.",done:'₹300 lighter. Aai says it is nothing. It is never nothing.'},
 {place:1,title:'The Offer',kind:'walk',pay:2000,brief:'A man at Moti Bazaar offers ₹2000 for one small errand. He does not say what it is.',done:'₹2000. The envelope feels heavier than it looks.'},
 {place:3,title:'Second Chances',kind:'walk',pay:0,brief:'Return the envelope at Civil Lines, or keep walking. The city is watching.',done:'You returned it. Maybe that is the middle-class way. Maybe it is yours.'}
]
export function spawn(id){
 return {id,x:id%2?2:-3,z:33+14*Math.floor(id/2),a:0,v:0,car:null,cash:0,stage:0,horn:false,late:false,timeLeft:story[0].limit??null}
}
export function reset(p){
 Object.assign(p,spawn(p.id),{cash:p.cash,stage:p.stage})
 p.timeLeft=story[p.stage].limit??null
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
 const mission=story[p.stage]
 const [tx,tz]=stops[mission.place]
 const arrived=Math.hypot(tx-p.x,tz-p.z)<5&&(mission.kind==='drive'?!!p.car:!p.car)
 if(arrived)finish(p,false)
 else if(p.timeLeft!==null&&p.timeLeft!==undefined){
  p.timeLeft-=dt
  if(p.timeLeft<=0)finish(p,true)
 }
}
function finish(p,late){
 const mission=story[p.stage]
 p.cash+=late&&mission.pay>0?Math.round(mission.pay/2):mission.pay
 p.late=late
 p.stage=(p.stage+1)%story.length
 p.timeLeft=story[p.stage].limit??null
}


