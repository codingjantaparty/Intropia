import test from 'node:test'
import assert from 'node:assert/strict'
import {spawn,toggle,tick,reset,stops,story} from './public/sim.js'
function drive(p,keys,frames){
 for(let i=0;i<frames;i++)tick(p,keys,1/60)
}
test('drive up to Ghanta Ghar and brake',()=>{
 const p=spawn(0)
 drive(p,['w'],124)
 drive(p,[' '],60)
 assert.equal(p.stage,1)
 assert.equal(p.v,0)
 assert.ok(Math.abs(p.z)<4)
})
test('all story missions pay once and loop',()=>{
 const p=spawn(0)
 for(const m of story){
  const [x,z]=stops[m.place]
  Object.assign(p,{x,z,car:m.kind==='drive'?{x,z,a:0}:null})
  drive(p,[],60)
 }
 assert.equal(p.stage,0)
 assert.equal(p.cash,3350)
 reset(p)
 assert.equal(p.cash,3350)
})
test('a timed mission pays half when late',()=>{
 const p=spawn(0)
 p.stage=2
 p.timeLeft=story[2].limit
 drive(p,[],story[2].limit*60+60)
 assert.equal(p.stage,3)
 assert.equal(p.cash,400)
 assert.equal(p.late,true)
})
test('drive missions need the car',()=>{
 const p=spawn(0)
 p.stage=2
 const [x,z]=stops[story[2].place]
 Object.assign(p,{x,z})
 drive(p,[],60)
 assert.equal(p.stage,2)
 p.car={x,z,a:0}
 drive(p,[],1)
 assert.equal(p.stage,3)
})
test('car stays parked until driver returns',()=>{
 const p=spawn(0)
 toggle(p)
 drive(p,['w'],120)
 toggle(p)
 assert.equal(p.car.z,33)
 drive(p,['s'],120)
 toggle(p)
 assert.deepEqual(p,spawn(0))
})
test('buildings block cars and outer roads have boundaries',()=>{
 const p=spawn(0)
 p.a=Math.PI/2
 drive(p,['w'],300)
 assert.ok(p.x<9)
 reset(p)
 drive(p,['s'],900)
 assert.ok(p.z<116)
})
