from pathlib import Path
import numpy as np
import sys
sys.path.insert(0,'Temp/patrol-libs')
import fast_simplification as fs
from scipy.spatial import cKDTree
import crowd_io as io
from crowd_io import data,add,save
io.read(next(Path('Temp').glob('95451*.glb')))
g=io.g
def parts(index,parent):
 n=g['nodes'][index]
 M=parent@np.array(n.get('matrix',np.eye(4))).reshape(4,4).T
 if 'mesh' in n:
  for p in g['meshes'][n['mesh']]['primitives']:
   a=p['attributes']
   v=data(a['POSITION'])@M[:3,:3].T+M[:3,3]
   normals=data(a['NORMAL'])@M[:3,:3].T
   yield index,n['name'],p['material'],v,normals,data(p['indices']).reshape(-1,3)
 for j in n.get('children',[]):yield from parts(j,M)

# No original textures or branded chrome parts enter the game mesh.
from collections import defaultdict
batches=defaultdict(list)
for i,name,m,v,n,tri in parts(0,np.eye(4)):
 if i in [168,169,252,253,46] or 36<=i<=42 or 70<=i<=75 or 80<=i<=87:continue
 if name.startswith(('speedometer','radio','screen','sidewall','sidebar','movsteer')):continue
 color='graphite'
 if i<33:
  continue # Unbranded rolling wheels are built by the vehicle rig.
 elif m==19:color='ivory'
 elif 'tailight' in name or 'taillight' in name or m in [31,32,33]:color='red'
 elif 'indicator' in name:color='amber'
 elif name.startswith(('headlight','foglight','mb02','revlight')):color='lens'
 elif m in [22,38,39] or 'glass' in name:color='window'
 elif m==2:color='alloy'
 elif name.startswith('seats'):color='fabric'
 elif name.startswith('mb01'):continue
 if i==167:
  p=v[tri].mean(1)
  tri=tri[(np.abs(p[:,0])>.16)|(p[:,1]<.46)]
 batches[color].append((v,n,tri))
io.buf=bytearray()
io.out=out=dict(asset={'version':'2.0'},scene=0,scenes=[dict(nodes=[0])],nodes=[dict(mesh=0,name='Sedan')],meshes=[dict(primitives=[])],bufferViews=[],accessors=[],materials=[])
palette=dict(graphite='242635',rubber='161620',alloy='9aa2ae',ivory='c4c6c7',red='bc1525',amber='ff8a16',lens='c3def3',window='304159',fabric='595565')
for name,group in batches.items():
 vs=[];ns=[];ts=[];count=0
 for v,n,t in group:
  vs.append(v);ns.append(n);ts.append(t+count);count+=len(v)
 v=np.vstack(vs);n=np.vstack(ns);t=np.vstack(ts)
 step=.00005 if name=='ivory' else .022
 key=np.column_stack([np.round(v/step),np.round(n*1.25)])
 _,ids,remap=np.unique(key.astype('i'),axis=0,return_index=True,return_inverse=True)
 t=remap.ravel()[t]
 t=t[(t[:,0]!=t[:,1])&(t[:,1]!=t[:,2])&(t[:,0]!=t[:,2])]
 if not t.size:continue
 used,t=np.unique(t.ravel(),return_inverse=True)
 ids=ids[used]
 rgb=(np.array(list(bytes.fromhex(palette[name])))/255)**2.2
 mat=dict(name=name,doubleSided=True,pbrMetallicRoughness=dict(baseColorFactor=[*rgb,.42 if name=='window' else 1],metallicFactor=.65 if name=='alloy' else .12,roughnessFactor=.36))
 if name=='window':mat.update(alphaMode='BLEND')
 out['materials'].append(mat)
 v,n=v[ids],n[ids]
 goal=dict(ivory=67000,graphite=14500,alloy=8500,rubber=4500,fabric=3000,red=3500,lens=5200,amber=1100,window=3400)[name]
 if len(t)//3>goal:
  verts,faces=fs.simplify(v,t.reshape(-1,3).astype('i'),target_count=goal)
  n=n[cKDTree(v).query(verts)[1]]
  v,t=verts,faces.ravel()
  # Recover smooth surface normals after simplification.
  if name=='ivory':
   triangles=v[faces]
   normals=np.cross(triangles[:,1]-triangles[:,0],triangles[:,2]-triangles[:,0])
   normals*=np.sign((normals*n[faces].mean(1)).sum(1))[:,None]
   result=np.zeros_like(n)
   for k in range(3):np.add.at(result,faces[:,k],normals)
   lengths=np.linalg.norm(result,axis=1)
   ok=lengths>1e-7
   n[ok]=result[ok]/lengths[ok,None]
 attr=dict(POSITION=add(v,'VEC3'),NORMAL=add(n,'VEC3'))
 out['meshes'][0]['primitives'].append(dict(attributes=attr,indices=add(t.ravel(),'SCALAR',5125),material=len(out['materials'])-1))
 print(name,len(t)//3)
save('Game/vehicles/patrol')
credits=[]
for prefix in ['43814','95451']:
 io.read(next(Path('Temp').glob(prefix+'*.glb')))
 info=io.g['asset']['extras']
 credits.append('\n'.join(info[k] for k in ['title','author','source','license']))
Path('Play/Police-credits.txt').write_text('Adaptations for Gulabpur. Officer re-rigged, materials and geometry optimized. Sedan simplified with replacement materials, de-badging, fictional police markings and roof siren.\n\n'+'\n\n'.join(credits),encoding='utf8')

