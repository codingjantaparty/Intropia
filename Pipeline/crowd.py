from pathlib import Path
import struct,json,numpy as np
def read(p):
 global g,b
 f=open(p,'rb');f.seek(12);n=struct.unpack('<I',f.read(4))[0];f.read(4);g=json.loads(f.read(n));f.read(8);b=f.read()
def data(i):
 a=g['accessors'][i];v=g['bufferViews'][a['bufferView']];n={'MAT4':16,'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[a['type']]
 t=np.dtype({5126:'f',5125:'I',5123:'H',5121:'B'}[a['componentType']])
 return np.ndarray((a['count'],n),t,b,v.get('byteOffset',0)+a.get('byteOffset',0),strides=(v.get('byteStride',t.itemsize*n),t.itemsize))
# Run from MCV with Python + numpy. Preserve source albedo and attribution.
import sys
files=['man_in_suit','office_woman','teenager','teen_in_shorts_female','village_old_man_famous']
source=Path(sys.argv[1]) if len(sys.argv)>1 else Path.home()/'Downloads'
credits=[]
def view(raw):
 i=len(out['bufferViews'])
 out['bufferViews'].append(dict(buffer=0,byteOffset=len(buf),byteLength=len(raw)))
 buf.extend(raw);buf.extend(bytes(-len(buf)%4))
 return i
def add(x,t,c=5126):
 x=np.ascontiguousarray(x,dtype={5126:'<f4',5125:'<u4',5123:'<u2'}[c])
 a=dict(bufferView=view(x.tobytes()),componentType=c,count=len(x),type=t)
 if t=='VEC3':a.update(min=x.min(0).tolist(),max=x.max(0).tolist())
 out['accessors'].append(a)
 return len(out['accessors'])-1
def smooth(x):
 x=np.clip(x,0,1);return x*x*(3-2*x)
def save(name):
 out['buffers']=[dict(byteLength=len(buf))]
 raw=json.dumps(out,separators=(',',':')).encode()
 raw+=b' '*(-len(raw)%4)
 Path('Game/crowd/'+name+'.glb').write_bytes(struct.pack('<4sIII4s',b'glTF',2,len(raw)+len(buf)+28,len(raw),b'JSON')+raw+struct.pack('<I4s',len(buf),b'BIN\0')+buf)

for k,name in enumerate(['suit','office','boy','girl','elder','officer']):
 if sys.argv[-1]=='officer' and k!=5:continue
 if name=='officer':
  if sys.argv[-1]!='officer':continue
  read(next(source.glob('43814*.glb')))
 else:read(source/('indian_'+files[k]+'.glb'))
 info=g['asset']['extras']
 credits.append('\n'.join(info[i] for i in ('title','author','source','license')))
 if len(sys.argv)>2 and name!=sys.argv[2]:continue
 buf=bytearray()
 out=dict(asset=g['asset'],scene=0,scenes=[dict(nodes=[0,9])],nodes=[],meshes=[dict(primitives=[])],bufferViews=[],accessors=[],images=[],textures=[],materials=[])
 parts=[p for m in g['meshes'] for p in m['primitives']]
 low=min(data(p['attributes']['POSITION'])[:,1].min() for p in parts)
 high=max(data(p['attributes']['POSITION'])[:,1].max() for p in parts)
 scale=[1.8,1.68,1.66,1.54,1.72,1.86][k]/(high-low)
 def norm(v):return (v-[0,low,0])*scale
 piv=[np.zeros(3)]; names=['Root']; parents=[-1]
 if k==5:
  bones=[g['nodes'][j]['name'] for j in g['skins'][0]['joints']]
  jointmap=np.zeros(len(bones),int)
  for j,key in enumerate(bones):
   for side,start in [('L',1),('R',5)]:
    if '_'+side+'_' not in key:continue
    token=key.split('_')[3]
    if token.startswith('Thigh'):jointmap[j]=start
    elif token.startswith(('Calf','Knee','Foot','Toe')) or 'Toe' in token:jointmap[j]=start+1
    elif token.startswith('Upperarm'):jointmap[j]=start+2
    elif token.startswith(('Forearm','Elbow','Hand','Pinky','Ring','Mid','Index','Thumb')):jointmap[j]=start+3
 elif k!=4:
  skin=g['skins'][0]
  bones=[g['nodes'][j]['name'].split('_')[0] for j in skin['joints']]
  pts=norm(np.linalg.inv(data(skin['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1))[:,:3,3])
  jointmap=np.zeros(len(bones),int)
 for side,sign in [('Left',1),('Right',-1)]:
  for label,pos in zip(['UpLeg','Leg','Arm','ForeArm'],[[.105,.0,0],[.114,-.46,0],[.208,.52,-.018],[.268,.19,.005]]):
   idx=len(piv);names.append(side+label);parents.append(0 if idx%2 else idx-1)
   if k==5:
    pivot=[[9,98,-4],[10,53,-3],[18,150,-9],[43,135,-11]][(idx-1)%4]
    piv.append(norm(np.array(pivot)*[sign,1,1]))
   elif k==4:piv.append(norm(np.array(pos)*[sign,1,1]))
   else:
    piv.append(pts[bones.index(side+label)].copy())
    for j,key in enumerate(bones):
     if key.startswith(side+label) or (label=='ForeArm' and key.startswith(side+'Hand')) or (label=='Leg' and key.startswith((side+'Foot',side+'Toe'))):jointmap[j]=idx
 rotations={}
 if k!=4:
  for idx,s in [(3,1),(7,-1)]:
   a=-s*(.84 if k==5 else 1.435)
   R=np.array([[np.cos(a),-np.sin(a),0],[np.sin(a),np.cos(a),0],[0,0,1]])
   rotations[idx]=R
   piv[idx+1]=piv[idx]+R@(piv[idx+1]-piv[idx])
 inv=[]
 for j,pos in enumerate(piv):
  node=dict(name=names[j],translation=(pos if not j else pos-piv[parents[j]]).tolist())
  kids=[i for i,p in enumerate(parents) if p==j]
  if kids:node['children']=kids
  out['nodes'].append(node)
  matrix=np.eye(4);matrix[:3,3]=-pos;inv.append(matrix.T)
 out['nodes'].append(dict(mesh=0,skin=0,name='Citizen'))
 out['skins']=[dict(joints=list(range(9)),skeleton=0,inverseBindMatrices=add(inv,'MAT4'))]
 mats={}
 for pr in parts:
  mid=pr['material'];mat=g['materials'][mid];key=mat['name']
  if k==5 and mid in [0,6,13,14,15,16,18,19,31,32,35]:continue
  if 'Cornea' in key or 'Teeth' in key or 'Eyelashes' in key:continue
  if mid not in mats:
   pbr=mat.get('pbrMetallicRoughness',{});mats[mid]=len(out['materials'])
   material=dict(name=key,doubleSided=True,pbrMetallicRoughness=dict(metallicFactor=0,roughnessFactor=.85))
   if k==5 and 'baseColorFactor' in pbr:material['pbrMetallicRoughness']['baseColorFactor']=pbr['baseColorFactor']
   if 'baseColorTexture' in pbr:
    image=g['images'][g['textures'][pbr['baseColorTexture']['index']]['source']]
    v=g['bufferViews'][image['bufferView']];start=v.get('byteOffset',0)
    material['pbrMetallicRoughness']['baseColorTexture']=dict(index=len(out['textures']))
    out['textures'].append(dict(source=len(out['images'])))
    if k==5:
     from PIL import Image
     import io
     im=Image.open(io.BytesIO(b[start:start+v['byteLength']]))
     im.thumbnail((1024,1024) if mid in [1,17,22] else (512,512))
     stream=io.BytesIO()
     im.save(stream,format='PNG')
     out['images'].append(dict(bufferView=view(stream.getvalue()),mimeType='image/png'))
     if mid in [21,28,29,30,33,34,38]:material.update(alphaMode='MASK',alphaCutoff=.45)
    else:out['images'].append(dict(bufferView=view(b[start:start+v['byteLength']]),mimeType=image['mimeType']))
   if key=='glasses':material.update(alphaMode='MASK',alphaCutoff=.56)
   out['materials'].append(material)
  at=pr['attributes'];v=norm(data(at['POSITION']));n=data(at['NORMAL']).copy();uv=data(at['TEXCOORD_0'])
  tri=data(pr['indices']).reshape(-1,3)
  # Cluster dense scans locally, preserving UV seams and hard edges.
  step=.014 if k==4 else (.011 if k==5 else .007)
  if len(v)>4500 and k!=4:
   cells=np.column_stack((np.floor(v/step),np.floor(uv*25),np.floor(n*1.4)))
   _,pick,remap=np.unique(cells.astype('i'),axis=0,return_index=True,return_inverse=True)
   tri=remap.ravel()[tri]
   tri=tri[(tri[:,0]!=tri[:,1])&(tri[:,0]!=tri[:,2])&(tri[:,1]!=tri[:,2])]
  else:pick=np.arange(len(v))
  v,n,uv=v[pick],n[pick],uv[pick]
  w=np.zeros((len(v),9))
  if k==4:
   x,y,z=v.T;ax=abs(x)
   arm=smooth((ax-(.175+.035*smooth((.91-y)/.18)))/.047)*smooth((y-.61)/.08)*smooth((1.45-y)/.19)
   leg=smooth((.97-y)/.19)*(1-arm)
   for j,s in [(1,1),(5,-1)]:
    knee=smooth((.51-y)/.16);elbow=smooth((1.11-y)/.15)
    w[:,j:j+4]=np.column_stack((leg*(1-knee),leg*knee,arm*(1-elbow),arm*elbow))*(s*x>0)[:,None]
   w[:,0]=1-w.sum(1)
  else:
   np.add.at(w,(np.arange(len(v))[:,None],jointmap[data(at['JOINTS_0'])[pick]]),data(at['WEIGHTS_0'])[pick])
   for idx,R in rotations.items():
    influence=w[:,idx:idx+2].sum(1)[:,None]
    v+=influence*((v-piv[idx])@R.T+piv[idx]-v)
    n+=influence*(n@R.T-n)
  n/=np.maximum(1e-7,np.linalg.norm(n,axis=1)[:,None])
  joints=np.argsort(-w,axis=1)[:,:4];weights=np.take_along_axis(w,joints,axis=1)
  weights/=np.maximum(1e-7,weights.sum(1)[:,None])
  attr=dict(POSITION=add(v,'VEC3'),NORMAL=add(n,'VEC3'),TEXCOORD_0=add(uv,'VEC2'),JOINTS_0=add(joints,'VEC4',5123),WEIGHTS_0=add(weights,'VEC4'))
  out['meshes'][0]['primitives'].append(dict(attributes=attr,indices=add(tri.ravel(),'SCALAR',5125),material=mats[mid]))
 save(name)
 print(name,round(piv[1][1],3),len(buf),sum(out['accessors'][p['indices']]['count']//3 for p in out['meshes'][0]['primitives']))
if Path("Game/crowd/old_woman.glb").exists():
 read(Path("Game/crowd/old_woman.glb"))
 credits.append('\n'.join(g['asset']['extras'][i] for i in ('title','author','source','license'))+'\nAdapted for Intropia with mesh cleanup, new colours, rig and poses.')
if sys.argv[-1]!='officer':Path('Play/Citizen-credits.txt').write_text('Gulabpur pedestrians and drivers. Adapted meshes, rigs, materials and poses.\n\n'+'\n\n'.join(credits),encoding='utf8')
