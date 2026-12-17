import * as T from './three.module.js'
const box=new T.BoxGeometry(),cyl=new T.CylinderGeometry(.5,.5,1,12),oval=new T.SphereGeometry(.5,10,7),cone=new T.ConeGeometry(.5,1,3)
const dark=0x201e30,glass=0x233849,cream=0xffe4bb
export const colors=[0xff5222,0x17bbd4,0xffcf33,0xd54b87,0x8e74ed,0x3cb780,0xffffde,0x428cff]
function model(){
 const root=new T.Group(),batches=new Map()
 function add(x,y,z,w,h,d,c,geo=box,rx=0,ry=0,rz=0){
  const obj=new T.Object3D()
  obj.position.set(x,y,z);obj.rotation.set(rx,ry,rz);obj.scale.set(w,h,d);obj.updateMatrix()
  if(!batches.has(geo))batches.set(geo,[])
  batches.get(geo).push([obj.matrix,new T.Color(c)])
 }
 function finish(){
  for(const [geo,items] of batches){
   const m=new T.InstancedMesh(geo,new T.MeshLambertMaterial(),items.length)
   items.forEach(([mat,c],i)=>{m.setMatrixAt(i,mat);m.setColorAt(i,c)})
   root.add(m)
  }
  return root
 }
 return [add,finish,root]
}
const signs=new Map()
function sign(g,x,y,z,w,h,a,bg,hi,en){
 let map=signs.get(en)
 if(!map){
 const canvas=document.createElement('canvas')
 canvas.width=512;canvas.height=96
 const ctx=canvas.getContext('2d')
 ctx.fillStyle=bg;ctx.fillRect(0,0,512,96);ctx.textAlign='center';ctx.fillStyle=hi?'#fff5cd':'#232031'
 ctx.font='bold 49px Nirmala UI';ctx.fillText(hi,256,53)
 ctx.font=hi?'bold 26px Arial':'bold 78px Arial';ctx.fillText(en,256,hi?86:76)
 map=new T.CanvasTexture(canvas);map.colorSpace=T.SRGBColorSpace;map.anisotropy=4
 signs.set(en,map)
 }
 const m=new T.Mesh(new T.PlaneGeometry(w,h),new T.MeshBasicMaterial({map}))
 m.position.set(x,y,z);m.rotation.y=a;g.add(m)
}
export function car(id){
 const [b,end,g]=model(),c=colors[id]
 b(0,.52,0,2.19,.52,4.48,c)
 b(0,.85,0,2.24,.27,4.32,c)
 b(0,1.2,.04,1.88,.49,1.83,glass)
 b(0,1.22,-1.12,1.86,.08,.88,glass,box,.68)
 b(0,1.21,1.12,1.86,.08,.83,glass,box,-.68)
 b(0,1.49,.02,1.94,.1,1.8,c)
 b(0,1.19,2,2.24,.08,.32,dark)
 b(0,.72,2.23,2.13,.33,.06,dark)
 b(0,.38,2.25,2.21,.12,.1,dark)
 for(const i of [-1,1]){
  b(i*.935,1.23,.27,.055,.5,.1,dark)
  b(i*.935,1.23,1.12,.095,.11,.9,c,box,-.68)
  b(i*1.1,1.1,-.78,.32,.14,.23,c)
  b(i*.22,1.545,0,.33,.014,1.79,dark)
  for(const j of [-1,1]){
   b(i*1.05,.394,j*1.45,.79,.28,.79,0x151420,cyl,0,0,1.57)
   b(i*1.2,.394,j*1.45,.46,.03,.46,0xa8a4ac,cyl,0,0,1.57)
   b(i*.22,.99,j*1.85,.33,.02,.65,dark)
  }
  b(i*.76,.75,-2.23,.57,.22,.05,0xfffdd2)
  b(i*.77,1.08,2,.08,.23,.12,dark)
  b(i*.82,.29,2.27,.21,.12,.16,0xbab4ac)
  for(let j=0;j<3;j++)b(i*(.54+j*.19),.73,2.27,.13,.19,.035,0xff1831)
 }
 sign(g,0,.62,2.29,.79,.19,0,'#ffd351','','GP 0'+(id+1)+' 77')
 return end()
}
function human(b,x,y,z,c){
 b(x,y+1,z,.55,.75,.35,c)
 b(x,y+1.57,z,.41,.46,.4,0xa85b3a)
 b(x,y+1.79,z,.45,.19,.46,dark)
 for(const s of [-1,1]){
  b(x+s*.34,y+1,z,.14,.64,.2,0xa85b3a)
  b(x+s*.15,y+.36,z,.23,.72,.27,dark)
 }
}
export function person(c){
 const [b,end]=model();human(b,0,0,0,c);return end()
}
export function auto(){
 const [b,end]=model()
 b(0,.63,0,1.57,.8,2.7,0x008456)
 b(0,1.45,.1,1.56,.91,2.36,glass)
 b(0,1.925,.05,1.72,.23,2.6,0xffb51b)
 b(0,1.43,1.25,1.58,.98,.15,0xffb51b)
 b(0,1.53,1.34,1.04,.44,.04,dark)
 b(0,.7,1.37,.49,.21,.04,0xffb51b)
 for(const i of [-1,1]){
  b(i*.76,.32,.82,.63,.26,.63,dark,cyl,0,0,1.57)
  b(i*.63,.74,1.36,.15,.23,.04,0xff1821)
  b(i*.78,1.45,-.99,.08,.96,.09,0xffb51b)
 }
 b(0,.32,-1.27,.63,.26,.63,dark,cyl,0,0,1.57)
 return end()
}
const shops=[
 ['शर्मा स्वीट्स','SHARMA SWEETS','#ba3142'],['राजा सिनेमा','RAJA CINEMA','#802c66'],['चाय घर','CHAI HOUSE','#0e766e'],['भारत वस्त्र','BHARAT TEXTILES','#225795'],['गुलाब ढाबा','GULAB DHABA','#d84c27'],['मोती ज्वेलर्स','MOTI JEWELLERS','#8a283d'],['किराना स्टोर','KIRANA STORE','#247c46']
]
export function city(scene){
 let seed=37
 const rand=()=> (seed=seed*16807%2147483647)/2147483647
 const [b,end,g]=model()
 b(0,-.18,0,350,.34,350,0x494458)
 for(let i=-2;i<=2;i++)for(const turn of [0,1]){
  const road=(x,y,z,w,h,d,c)=>turn?b(z,y,x+54*i,d,h,w,c):b(x+54*i,y,z,w,h,d,c)
  for(let j=-114;j<=114;j+=6)if(Math.abs(j%54)>8&&Math.abs(j%54)<46)
   road(0,.01,j,.15,.025,3,cream)
  for(let j=-81;j<=81;j+=54)for(const s of [-1,1]){
   road(s*7.4,0,j,.12,.035,37,0xffc254)
   for(let k=-18;k<18;k+=2)road(s*8,.12,j+k+1,.3,.24,2,k%4?dark:0xffbb29)
   for(let k=-6;k<=6;k+=1.5)road(k,.01,j+s*17,.75,.025,2,0xc9bdaf)
  }
 }
 const walls=[0xec8567,0xffce83,0x68bcb4,0xed9aaa,0xf5b878,0x86aacd,0xffdfa8]
 for(let x=-81;x<=81;x+=54)for(let z=-81;z<=81;z+=54){
  const [b,finish,g]=model()
  b(x,.09,z,38,.18,38,0xc79780)
  b(x,3,z,31.9,6,31.9,0xca8072)
  for(let side=0;side<4;side++){
   const a=side*Math.PI/2,C=Math.cos(a),S=Math.sin(a)
   const pos=(u,y,v)=>[x+C*u+S*v,y,z+C*v-S*u]
   const row=(u,y,v,w,h,d,c,geo)=>b(...pos(u,y,v),w,h,d,c,geo,0,a)
   for(let n=-1;n<=1;n++){
    const q=(u,y,v,...args)=>row(n*10.65+u,y,16+v,...args)
    const floors=1+Math.floor(rand()*3),h=4+3*floors
    q(0,h/2,-3,10.6,h,6,walls[Math.floor(rand()*7)])
    q(0,h,-3,10.8,.32,6.5,cream)
    if(rand()<.6)q(2,h+1,-2,1.8,1.9,1.8,dark,cyl)
    for(let j=0;j<floors;j++){
     for(const k of [-3.3,0,3.3]){
      q(k,5.5+j*3,.03,1.87,1.99,.1,glass)
      q(k,5.5+j*3,.11,.08,2,.1,cream)
      q(k,6.55+j*3,.22,2.3,.13,.6,cream)
     }
     if(rand()<.6){
      q(0,4.35+j*3,.55,10.7,.17,1.25,cream)
      for(const y of [4.7,5.21])q(0,y+j*3,1.15,10.5,.08,.08,dark)
      for(let k=-5;k<=5;k++)q(k,4.83+j*3,1.15,.06,1,.06,dark)
     }
    }
    q(0,1.55,.04,9.6,2.96,.13,dark)
    for(const k of [-3,0,3])q(k,1.48,.13,2.68,2.58,.1,rand()<.5?0x386274:0xffb554)
    const [hi,en,col]=shops[Math.floor(rand()*shops.length)]
    sign(g,...pos(n*10.65,3.62,16.32),9.95,1.56,a,col,hi,en)
    for(let k=-5;k<=5;k++)q(k*.9,2.8,.88,.9,.17,1.68,k%2?cream:col)
   }
   const px=rand()*19-9
   row(px,4,18,.39,8,.39,0x714635,cyl)
   for(let k=0;k<10;k++){
    const [xx,,zz]=pos(px,8,18),r=k*.628
    b(xx+1.6*Math.sin(r),8+rand(),zz+1.6*Math.cos(r),.87,.43,4,k%2?0x197852:0x506f31,oval,0,r)
   }
   row(-12,3.6,18.4,.16,7,.16,dark)
   row(-12,7,19.6,.16,.15,2.55,dark)
   row(-12,6.9,20.7,.55,.18,1.15,0xffdfa2)
   human(b,...pos(6,.17,18),colors[Math.floor(rand()*8)])
  }
  scene.add(finish())
 }
 for(const z of [18,-31,78])for(let i=-15;i<=15;i++){
  const x=i*.68,y=6+x*x*.015
  b(x,y,z,.72,.035,.05,dark,box,0,0,.03*x)
  b(x,y-.32,z,.65,.68,.08,[0xff753e,0xffda50,0x12ba9f,0xed3772][(i+16)%4],cone,0,0,Math.PI)
 }
 for(let x=-100;x<=100;x+=18)for(const z of [-104,104,0]){
  if(Math.abs(z)<12)continue
  const h=10+rand()*6
  b(x,0,z,1.1,h,1.1,0x6b4a32,cyl)
  for(let k=0;k<7;k++){
   const a=k*.9,r=3.1+rand()
   b(x+Math.sin(a)*r,h+1.2,z+Math.cos(a)*r,1.6,.35,4.2,k%2?0x1f7a45:0x2f9c58,cone,1.2,a,0)
  }
 }
 for(const [y,w,h,c] of [[10,6.5,20,0xc76049],[13,7.5,.6,cream],[19,7.3,.6,cream],[20,5,2,0xcd6940],[21,6,.5,cream],[25,.2,4,0xffac25]])
  b(14,y,-14,w,h,w,c)
 b(14,21.5,-14,5.6,5.5,5.6,0xffad4e,oval)
 b(14,16,-10.67,4.8,.2,4.8,cream,cyl,1.57)
 b(14,16.7,-10.55,.18,1.56,.14,dark)
 b(14.57,16.3,-10.54,.22,1.41,.14,dark,box,0,0,-1.1)
 for(const s of [-1,1])b(14+s*2.9,10,-10.72,.35,19,.25,cream)
 for(let i=0;i<60;i++){
  const a=i*6.28/60
  b(148*Math.sin(a),0,148*Math.cos(a),55,18+rand()*50,46,0x865676,oval)
 }
 scene.add(end())
}

