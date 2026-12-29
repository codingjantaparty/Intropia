"""Intropia conversion of RahulD's CC BY 4.0 model. See Play/Vehicle-credits.txt.
Run from the MCV folder with the original GLB at Temp/kamraz-source.glb.
"""
from collections import defaultdict
import numpy as np
import crowd_io as io

io.read("Temp/kamraz-source.glb")
g=io.g
assert "1a85da7678ba4f708cfbee0d9303c5d7" in g['asset']['extras']['source']
assert len(g["meshes"])==80
# Never ship source texture atlases. Even the tyre sidewalls, rim photographs,
# cabin labels and instrument atlas contain badges or product names.
styles={
 "Coachwork":("efa31b",.28,.29,[72]),
 "Roof":("242933",.35,.25,[26]),
 "Windows":("4b6178",.05,.12,[12]),
 "DRLs":("e4f5ff",.35,.16,[22,23,25]),
 "RedMain":("ed212b",.18,.2,[11,13,16,17,33]),
 "Reflectors":("86101b",.3,.24,[7,8,37,38]),
 "Amber":("ff9e38",.13,.28,[24,30]),
 "Black1":("1c2129",.1,.68,[14,19,35,41,42]),
 "WindowsTrims":("11151b",.21,.22,[5,9,10,15,34,36,40]),
 "Alloy":("b7bfc8",.64,.24,[4,18,39,45,48,61]),
 "Mirrors":("8194a5",.64,.14,[29]),
 "Interior":("282930",.03,.73,[1,2,3,21,27,43,47,49,52,53,54,55,57,58,60,67,70,71,73,75]),
 "Lining":("8e8478",.0,.8,[50,51,56,64,65,74]),
 "Trim":("b86b2e",.07,.46,[0,44,59,63]),
 "Screen":("132639",.1,.24,[20,66]),
 "Rubber":("17191c",.02,.88,[31,32]),
 "Rim":("303944",.38,.3,[]),
}
mid={mat:name for name,(_,_,_,group) in styles.items() for mat in group}
skip={6,28,46,62,68,69,76,77}
names=['Body','FrontLeft','FrontRight','RearLeft','RearRight']
groups=[defaultdict(list) for _ in names]
scale=np.array([-1.07,1.13,-1.13])
offset=np.array([0,.00057,-.088])
centers=[np.zeros(3)]+[(np.array([x,.334,z])+offset)*scale for z in [1.220,-1.232] for x in [.753,-.753]]
for i,m in enumerate(g["meshes"]):
    p=m['primitives'][0]
    material=p['material']
    if material in skip:continue
    xyz=io.data(p['attributes']['POSITION']).astype(float)
    n=io.data(p['attributes']['NORMAL'])/scale
    n/=np.maximum(np.linalg.norm(n,axis=1,keepdims=True),1e-7)
    faces=io.data(p['indices']).reshape(-1,3)
    x,y,z=xyz[faces].mean(1).T
    keep=np.ones(len(x),bool)
    if material==4:
        # Front grille emblem, boot badge and the five raised letters.
        keep &= ~((abs(x)<.070)&(z>1.91)&(y>.819)&(y<.913))
        keep &= ~((abs(x)<.210)&(z< -1.787)&(y>.785))
    if material==45:
        # Steering wheel emblem.
        keep &= ~((abs(x+.334)<.04)&(abs(y-1.018)<.025)&(abs(z-.335)<.025))
    if material==5:
        keep &= ~((abs(x)<.071)&(z>1.919)&(y>.82)&(y<.91))
    owner=np.zeros(len(x),int)
    if material in (31,32):
        owner=1+(x<0).astype(int)+2*(z<0).astype(int)
    for k in np.unique(owner):
        sub=faces[keep & (owner==k)]
        if not len(sub):continue
        idx,re=np.unique(sub,return_inverse=True)
        v=(xyz[idx]+offset)*scale-centers[k]
        groups[k][mid[material]].append((v,n[idx],re.reshape(-1,3)))

# Five split spokes in a recessed barrel. The bevels, outer lip, hub and
# fasteners are real geometry, with no flat image or manufacturer's centre cap.
def quad(k,key,points):
    v=np.array(points)
    normal=np.cross(v[1]-v[0],v[2]-v[0])
    normal/=max(1e-9,np.linalg.norm(normal))
    groups[k][key].append((v,np.tile(normal,(4,1)),np.array([[0,1,2],[2,3,0]])))
def ring(k,key,side,r1,r2,h1,h2,offset=(0,0),count=40):
    for angle in np.arange(count)*2*np.pi/count:
        def point(h,r,a):
            return [side*h,offset[0]+r*np.cos(a),offset[1]+r*np.sin(a)]
        end=angle+2*np.pi/count
        pts=[point(h1,r1,angle),point(h2,r2,angle),point(h2,r2,end),point(h1,r1,end)]
        quad(k,key,pts[::side])

for k in range(1,5):
    s=1 if k%2==0 else -1
    ring(k,"Rim",s,.001,.235,.076,.076)
    ring(k,"Rim",s,.213,.235,.077,.12)
    ring(k,"Alloy",s,.215,.234,.121,.118)
    ring(k,"Rim",s,.001,.067,.136,.128)
    ring(k,"Alloy",s,.029,.035,.138,.137)
    for a in np.arange(5)*np.pi*.4:
        for branch in [-1,1]:
            def point(radius,angle,depth):
                return np.array([s*depth,radius*np.cos(angle),radius*np.sin(angle)])
            tip=a+branch*.27
            spoke=[point(.055,a-.17,.13),point(.224,tip-.059,.122),
                   point(.224,tip+.059,.122),point(.055,a+.17,.13)]
            quad(k,'Alloy',spoke[::s])
            for j in [0,2]:
                q,b=spoke[j:j+2]
                depth=np.array([s*.023,0,0])
                quad(k,'Rim',[q,b,b-depth,q-depth])
        ring(k,'Alloy',s,.001,.008,.138,.139,(.05*np.cos(a),.05*np.sin(a)),8)

io.buf=bytearray()
io.out=out=dict(asset=dict(version="2.0",extras=dict(title="Kamraz",author="RahulD / Intropia adaptation",
    license="CC BY 4.0",source="https://skfb.ly/oGq76")),scene=0,scenes=[dict(nodes=list(range(5)))],
    nodes=[],meshes=[],bufferViews=[],accessors=[],materials=[])
for name,(hexcolor,metal,rough,_) in styles.items():
    color=np.frombuffer(bytes.fromhex(hexcolor),np.uint8)/255
    linear=np.where(color<.04045,color/12.92,((color+.055)/1.055)**2.4)
    pbr=dict(baseColorFactor=linear.tolist()+[.25 if name=="Windows" else 1.0],
             metallicFactor=metal,roughnessFactor=rough)
    mat=dict(name=name,pbrMetallicRoughness=pbr,doubleSided=True)
    if name=='Windows':mat['alphaMode']='BLEND'
    out['materials'].append(mat)
for k,batches in enumerate(groups):
    out['nodes'].append(dict(mesh=k,name=names[k],translation=centers[k].tolist()))
    mesh=dict(name=names[k],primitives=[])
    for name,batch in batches.items():
        v=np.concatenate([a[0] for a in batch])
        n=np.concatenate([a[1] for a in batch])
        starts=np.cumsum([0]+[len(a[0]) for a in batch])
        f=np.concatenate([a[2]+start for a,start in zip(batch,starts)])
        # Weld old UV splits and reduce fine interior details, retaining sharp edges.
        step=.012 if name in ('Interior','Lining') else .00001
        cells=np.round(np.column_stack((v/step,n*9)))
        _,idx,re=np.unique(cells,axis=0,return_index=True,return_inverse=True)
        f=re.ravel()[f]
        x,y,z=f.T
        f=f[(x!=y)&(x!=z)&(y!=z)]
        if not len(f):continue
        attr=dict(POSITION=io.add(v[idx],'VEC3'),NORMAL=io.add(n[idx],'VEC3'))
        mesh['primitives'].append(dict(attributes=attr,indices=io.add(f.ravel(),'SCALAR',5123 if len(idx)<65536 else 5125),material=list(styles).index(name)))
    out['meshes'].append(mesh)
    print(names[k],centers[k],len(mesh['primitives']),sum(out['accessors'][p['indices']]['count']//3 for p in mesh['primitives']))
io.save('Game/vehicles/kamraz')

