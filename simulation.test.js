import test from 'node:test'
import assert from 'node:assert/strict'
import {spawn,toggle,tick,reset,stops} from './public/sim.js'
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
test('all deliveries pay once and loop',()=>{
 const p=spawn(0)
 for(const [x,z] of stops){
  Object.assign(p,{x,z})
  drive(p,[],60)
 }
 assert.equal(p.stage,0)
 assert.equal(p.cash,1500)
 reset(p)
 assert.equal(p.cash,1500)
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
