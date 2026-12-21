"""Adapt sameer's old women character (CC BY 4.0) to the city pedestrian rig."""
import numpy as np
import crowd_io as io
from crowd_io import add, data, smooth

io.read('Temp/old_woman.glb')
g=io.g
io.buf=bytearray()
io.out=out=dict(asset=g['asset'],scene=0,scenes=[dict(nodes=[0,9])],nodes=[],meshes=[dict(primitives=[])],
                materials=[dict(name='Sari',doubleSided=True,pbrMetallicRoughness=dict(metallicFactor=0,roughnessFactor=.84))],
                bufferViews=[],accessors=[])
scale=1.55/13.18
origin=np.array([0,-.0035,.35])
piv=[np.zeros(3)]
names=['Root']
for side,s in [('Left',1),('Right',-1)]:
    for label,(x,y,z) in zip(['UpLeg','Leg','Arm','ForeArm'],[(.86,6.6,.38),(.87,3.6,.18),(1.55,10.48,.58),(2.13,8.63,.49)]):
        piv.append((np.array([s*x,y,z])-origin)*[1,1,-1]*scale)
        names.append(side+label)
inv=[]
for i,pos in enumerate(piv):
    parent=0 if i%2 else max(0,i-1)
    node=dict(name=names[i],translation=(pos-piv[parent]).tolist())
    if not i:node['children']=[1,3,5,7]
    elif i%2:node['children']=[i+1]
    out['nodes'].append(node)
    mat=np.eye(4)
    mat[:3,3]=-pos
    inv.append(mat.T)
out['nodes'].append(dict(name='Citizen',mesh=0,skin=0))
out['skins']=[dict(joints=list(range(9)),skeleton=0,inverseBindMatrices=add(inv,'MAT4'))]
# Skip duplicate expression meshes, displaced modelling helpers and clear eye shells.
palette={2:'b77857',10:'ebb348',11:'f7e5cd',12:'aaa6a1',13:'514640',14:'822348',15:'168981'}
verts=[]
indices=[]
for i,color in palette.items():
    p=g['meshes'][i]['primitives'][0]
    attr=p['attributes']
    src=data(attr['POSITION'])
    normal=data(attr['NORMAL'])[:,[0,2,1]]*[1,1,-1]
    tri=data(p['indices']).reshape(-1,3)
    x,z,y=src.T
    ax=abs(x)
    # Bend the T pose down, with clearance around the drape.
    arm=smooth((ax-1.18)/.83)*smooth((y-9.48)/.63) if i in (2,10,14) else np.zeros(len(x))
    v=(src[:,[0,2,1]]-origin)*[1,1,-1]*scale
    if i==2:
        # Keep the upper arm beneath the sleeve during the shoulder swing.
        mask=(ax>1.15)&(ax<2.45)&(y>9.7)&(y<11)
        v[mask,2]=v[mask,2]*.74-.008
    w=np.zeros((len(x),9))
    for s,j in [(1,1),(-1,5)]:
        side=smooth((s*x+.95)/1.9) if i==15 else (s*x>0)
        leg=smooth((7.45-y)/1.55)*side
        knee=smooth((4.3-y)/1.45)
        elbow=smooth((ax-3.05)/.76)
        influence=arm*(s*x>0)
        w[:,j:j+4]=np.column_stack([leg*(1-knee),leg*knee,influence*(1-elbow),influence*elbow])
        a=-s*1.29
        R=np.array([[np.cos(a),-np.sin(a),0],[np.sin(a),np.cos(a),0],[0,0,1]])
        center=piv[j+2]
        v+=influence[:,None]*((v-center)@R.T+center-v)
        normal+=influence[:,None]*(normal@R.T-normal)
    w[:,0]=1-w.sum(1)
    normal/=np.maximum(1e-7,np.linalg.norm(normal,axis=1)[:,None])
    rgb=np.tile(np.frombuffer(bytes.fromhex(color),np.uint8),(len(x),1))
    if i==2:
        rgb[(y>11.32)&(y<11.61)&(z<-.48)&(ax<.31)]=[128,61,52]
        rgb[(y>12.2)&(y<12.36)&(ax<.07)&(z<-.33)]=[164,28,29]
    if i==11:
        radius=np.hypot(ax-.266,y-12.05)
        rgb[(radius<.081)&(z<-.30)]=[60,35,25]
        rgb[(radius<.042)&(z<-.30)]=[28,19,17]
    # Weld split vertices, preserving material boundaries and skinning.
    values=np.column_stack([v,normal,(rgb/255.)**2.2,w])
    _,pick,idx=np.unique(np.round(np.column_stack([v*10000,rgb])),axis=0,return_index=True,return_inverse=True)
    normals=np.zeros((len(pick),3))
    np.add.at(normals,idx.ravel(),normal)
    values[pick,3:6]=normals/np.maximum(1e-7,np.linalg.norm(normals,axis=1)[:,None])
    if i!=15:
        indices.append(idx.ravel()[tri]+sum(map(len,verts)))
        verts.append(values[pick])
        continue
    # Slice the sloped drape so continuous gold trim bends with the cloth.
    def clip(poly,h,below):
        result=[]
        for a,b in zip(poly[-1:]+poly[:-1],poly):
            if (a[1]<h)!=(b[1]<h):
                result.append(a+(b-a)*((h-a[1])/(b[1]-a[1])))
            if (b[1]<h)==below:result.append(b)
        return result
    bands=[(1.91,'edb552'),(2.24,'8f2646'),(2.31,'f5c868'),(20,color)]
    rows=[]
    faces=[]
    for face in pick[idx.ravel()[tri]]:
        poly=list(values[face])
        for height,tint in bands:
            h=(height-origin[1])*scale
            strip=clip(poly,h,True)
            if len(strip)>=3:
                base=len(rows)
                segment=np.array(strip)
                segment[:,6:9]=(np.frombuffer(bytes.fromhex(tint),np.uint8)/255.)**2.2
                rows.extend(segment)
                faces.extend([[base,base+j,base+j+1] for j in range(1,len(strip)-1)])
            poly=clip(poly,h,False)
            if not poly:break
    block,remap=np.unique(np.round(rows,6),axis=0,return_inverse=True)
    indices.append(remap.ravel()[faces]+sum(map(len,verts)))
    verts.append(block)
v=np.concatenate(verts)
weights=v[:,9:]
joints=np.argsort(-weights,axis=1)[:,:4]
weights=np.take_along_axis(weights,joints,axis=1)
tri=np.concatenate(indices)
attrs=dict(POSITION=add(v[:,:3],'VEC3'),NORMAL=add(v[:,3:6],'VEC3'),COLOR_0=add(v[:,6:9],'VEC3'),
           JOINTS_0=add(joints,'VEC4',5123),WEIGHTS_0=add(weights,'VEC4'))
out['meshes'][0]['primitives'].append(dict(attributes=attrs,indices=add(tri.ravel(),'SCALAR',5125),material=0))
io.save('Game/crowd/old_woman')
print(len(v),'vertices',len(tri),'triangles')
