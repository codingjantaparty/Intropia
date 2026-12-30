"""Convert the four original tree GLBs to textured near and distant meshes.
Run with numpy, scipy and fast-simplification 0.2.0. No runtime add-ons required.
"""
from pathlib import Path
import json, struct
from collections import defaultdict
import numpy as np
from scipy.spatial.transform import Rotation
from scipy.spatial import cKDTree

ROOT = Path(__file__).resolve().parents[1]
SOURCES = ROOT / "Game/assets/Trees"
OUT = ROOT / "Game/island/trees"
MODELS = {"jungle":"realistic_*", "banyan":"big_banyan_*", "ember":"low_poly_*", "palm":"stylized_*"}

def source(name):
    src, = SOURCES.glob(MODELS[name]+".glb")
    with src.open('rb') as f:
        f.seek(12)
        g=json.loads(f.read(struct.unpack('<II',f.read(8))[0]))
        size,_=struct.unpack('<II', f.read(8))
        blob=f.read(size)
    def read(i):
        a=g["accessors"][i]
        v=g["bufferViews"][a["bufferView"]]
        dtype={5121:'u1',5123:'<u2',5125:'<u4',5126:'<f4'}[a['componentType']]
        n={'VEC3':3,'VEC2':2,'SCALAR':1}[a['type']]
        w=np.dtype(dtype).itemsize
        return np.ndarray((a["count"],n),dtype,blob,v.get("byteOffset",0)+a.get("byteOffset",0),strides=(v.get("byteStride",w*n),w))
    parts=defaultdict(list)
    def walk(idx,world):
        node=g["nodes"][idx]
        local=np.eye(4)
        if "matrix" in node:
            local=np.array(node["matrix"]).reshape(4,4).T
        else:
            local[:3,:3]=Rotation.from_quat(node.get("rotation",[0,0,0,1])).as_matrix()*node.get("scale",1.)
            local[:3,3]=node.get("translation",[0,0,0])
        m=world@local
        for child in node.get("children",[]):walk(child,m)
        if "mesh" in node:
            for p in g["meshes"][node["mesh"]]["primitives"]:
                v=read(p["attributes"]["POSITION"])@m[:3,:3].T+m[:3,3]
                t=read(p["indices"]).astype(int).reshape(-1,3)
                if np.linalg.det(m[:3,:3])<0:t=t[:,::-1]
                mat=g["materials"][p["material"]]
                uv=read(p["attributes"]["TEXCOORD_0"])[t]
                foliage=mat.get("alphaMode")=="MASK"
                if name=="banyan" and foliage:
                    cell=p["material"]-1
                    uv=(uv+[cell%2,cell//2])*.5
                parts[foliage].append(np.concatenate((v[t],uv),axis=2))
    for n in g["scenes"][g.get("scene",0)]["nodes"]:walk(n,np.eye(4))
    return {k:np.concatenate(v) for k,v in parts.items()},g["asset"]["extras"]

def components(mesh):
    from scipy.sparse.csgraph import connected_components
    from scipy.sparse import coo_matrix
    v,ix=np.unique(np.round(mesh.reshape(-1,3),6),axis=0,return_inverse=True)
    f=ix.reshape(-1,3).astype(np.int32)
    r=f.ravel()
    c=np.roll(f,1,axis=1).ravel()
    _,keys=connected_components(coo_matrix((np.ones(len(r)),(r,c))),directed=False)
    labels=keys[f[:,0]]
    area=np.bincount(labels,weights=np.linalg.norm(np.cross(mesh[:,1]-mesh[:,0],mesh[:,2]-mesh[:,0]),axis=1))
    return v,f,labels,area

def banyan_shell(wood):
    # The model contains thousands of open bark strips. Closing very small
    # gaps on the source surface before QEM keeps the main root fans intact.
    from scipy import ndimage as nd
    from scipy.sparse import coo_matrix
    origin=np.array([.65,.05,.65])
    scale=168
    vox=np.zeros((219,190,219),bool)
    for i in range(5):
        for j in range(5-i):
            q=wood[:,0]*(i/4)+wood[:,1]*(j/4)+wood[:,2]*((4-i-j)/4)
            vox[tuple(np.rint((q+origin)*scale).astype(int).T)]=True
    solid=nd.gaussian_filter(nd.binary_dilation(vox).astype('f4'),.95)>.43
    solid=nd.binary_fill_holes(nd.binary_closing(solid,iterations=1))
    labels,_=nd.label(solid)
    solid=labels==1+np.argmax(np.bincount(labels.ravel())[1:])
    faces=[]
    for axis in range(3):
        for sign in [-1,1]:
            p=np.argwhere(solid&~np.roll(solid,-sign,axis=axis))
            quad=np.array([[sign,-1,-1],[sign,1,-1],[sign,1,1],[sign,-1,1]])*.5
            if sign<0:quad=quad[::-1]
            q=p[:,None]+np.roll(quad,axis,axis=1)
            faces.extend([q[:,[0,1,2]],q[:,[2,3,0]]])
    v,f,_,_=components(np.concatenate(faces)/scale-origin)
    r=f.ravel()
    c=np.roll(f,1,axis=1).ravel()
    adj=coo_matrix((np.ones(len(r)),(r,c))).tocsr()
    for _ in range(6):v=.3*v+.7*(adj@v)/np.asarray(adj.sum(1))
    v[:,1]-=v[:,1].min()
    return v,f

def root_uv(t):
    # Reproject the vertical grain region in the original bark atlas.
    n=unit(np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0]))
    tangent=np.cross(n,[0.,1.,0.])
    up=np.linalg.norm(tangent,axis=1)<.3
    tangent[up]=np.cross(n[up],[0.,0.,1.])
    tangent=unit(tangent)
    vertical=np.cross(tangent,n)
    uv=np.stack([(t*tangent[:,None]).sum(2)*1.75,(t*vertical[:,None]).sum(2)*1.12],axis=2)
    return .59+uv-np.floor(uv.mean(1,keepdims=True)/.32)*.32

def reduce_mesh(v,f,count):
    import fast_simplification as fs
    ids,inv=np.unique(f.ravel(),return_inverse=True)
    a,b=fs.simplify(v[ids],inv.reshape(-1,3).astype(np.int32),target_count=min(count,len(f)),agg=10 if count<1500 else 7)
    return a[b]


def unit(v):
    return v/np.maximum(np.linalg.norm(v,axis=-1,keepdims=True),1e-12)

def restore_uv(tri,source):
    # Choose one original UV island per collapsed face, even at bark seams.
    old=source[:,:,:3]
    ids=cKDTree(old.mean(1)).query(tri.mean(1))[1]
    p=old[ids]
    transform=np.linalg.pinv(p[:,1:]-p[:,:1],rcond=1e-5)
    b=(tri-p[:,:1])@transform
    uv=source[ids,:,3:]
    return uv[:,:1]+b.clip(-4,5)@(uv[:,1:]-uv[:,:1])

def pack(tri,uv,leaf=False):
    v,ix=np.unique(tri.reshape(-1,3),axis=0,return_inverse=True)
    f=ix.reshape(-1,3)
    normals=np.zeros_like(v)
    n=unit(np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0]))
    for i in range(3):np.add.at(normals,f[:,i],n)
    if leaf:
        # Give the fine, double-sided leaf sprays softly rounded lighting.
        normals=unit(v-[0,.62,0])+[0,1.3,0]
    color=np.ones_like(v)
    color[:,0]=float(leaf)
    return np.concatenate((tri,unit(normals)[f],uv,color[f]),axis=2).reshape(-1,11)

def sprays(leaves,name,far):
    # Retain complete sprays, incl. source UVs and their individual orientations.
    # The jungle source bends each spray across a 2x5 grid. Use the four
    # corners of each such grid at game scale instead of all twenty triangles.
    rows=leaves.reshape(-1,60 if name=='jungle' else 6,5)
    if name=='jungle':
        uv=rows[:,:,3:]
        norm=(uv-uv.min(1,keepdims=True))/np.maximum(np.ptp(uv,axis=1)[:,None,:],1e-9)
        ids=np.stack([np.argmax(norm@d,axis=1) for d in [[-1.,-1.],[1.,-1.],[1.,1.],[-1.,1.]]],axis=1)
        rows=rows[np.arange(len(rows))[:,None],ids[:,[0,1,2,0,2,3]]]
    mid=rows[:,:,:3].mean(1)
    rows=rows[mid[:,1]>.09]
    rng=np.random.default_rng(772)
    # Nested subsets give both distance meshes the same outer silhouette.
    order=rng.permutation(len(rows))
    target={'jungle':(3220,488),'banyan':(2320,394),'ember':(1300,320)}[name][far]
    cards=rows[order[:target]].copy()
    pos=cards[:,:,:3]
    center=pos.mean(1,keepdims=True)
    scale={'jungle':(2.12,5.0),'banyan':(1.36,2.95),'ember':(1.24,2.21)}[name][far]
    pos[:]=center+(pos-center)*scale
    cards=cards.reshape(-1,3,5)
    return pack(cards[:,:,:3],cards[:,:,3:],True)

def write_glb(path,lods,meta):
    data=bytearray()
    doc=dict(asset=dict(version="2.0",extras=meta),scene=0,scenes=[dict(nodes=[0,1])],nodes=[],meshes=[],accessors=[],bufferViews=[])
    def attribute(a,kind):
        idx=len(doc['accessors'])
        indices=kind=='SCALAR'
        doc['bufferViews'].append(dict(buffer=0,byteOffset=len(data),byteLength=a.nbytes,target=34963 if indices else 34962))
        doc['accessors'].append(dict(bufferView=idx,componentType=5125 if indices else 5126,count=len(a),type=kind,min=a.min(0).tolist(),max=a.max(0).tolist()))
        data.extend(a.tobytes())
        return idx
    for i,mesh in enumerate(lods):
        name=['CrownNear','CrownFar'][i]
        a,ix=np.unique(mesh.astype('<f4'),axis=0,return_inverse=True)
        attr={label:attribute(a[:,start:end],'VEC'+str(end-start)) for label,start,end in
            [('POSITION',0,3),('NORMAL',3,6),('TEXCOORD_0',6,8),('COLOR_0',8,11)]}
        doc['meshes'].append(dict(name=name,primitives=[dict(attributes=attr,indices=attribute(ix.astype('<u4').reshape(-1,1),'SCALAR'))]))
        doc['nodes'].append(dict(name=name,mesh=i))
    doc['buffers']=[dict(byteLength=len(data))]
    js=json.dumps(doc,separators=(',',':')).encode()
    js+=b' '*(-len(js)%4)
    path.write_bytes(struct.pack('<4sIIII',b'glTF',2,28+len(data)+len(js),len(js),0x4e4f534a)+js+struct.pack('<II',len(data),0x004e4942)+data)

def build(name):
    parts,meta=source(name)
    leaves=parts[True]
    raw=sum(len(x) for x in parts.values())
    if name=='palm':
        v,f,labels,area=components(leaves[:,:,:3])
        trunk=labels==labels[v[f].mean(1)[:,1].argmin()]
        wood=leaves[trunk]
        leaves=leaves[~trunk]
    else:wood=parts[False]
    pts=wood[:,:,:3].reshape(-1,3)
    base=pts[:,1].min()
    height=leaves[:,:,1].max()-base
    root=np.median(pts[pts[:,1]<base+.035*height],axis=0)
    root[1]=base
    for arr in [wood,leaves]:arr[:,:,:3]=(arr[:,:,:3]-root)/height
    if name=="banyan":
        # Keep aerial roots separate. Joining these slender strands into
        # the structural mesh would merge the spaces between them.
        mid=wood[:,:,:3].mean(1)
        aerial=(np.hypot(mid[:,0],mid[:,2])>.166)&(mid[:,1]>.033)&(mid[:,1]<.335)
        v,f=banyan_shell(wood[~aerial,:,:3])
        rv,rf,rl,ra=components(wood[aerial,:,:3])
    else:
        v,f,labels,area=components(wood[:,:,:3])
        order=np.argsort(-area)
    lods=[]
    for far in [0,1]:
        budget={'jungle':(4750,510),'banyan':(10800,1280),'ember':(5300,640),'palm':(48,24)}[name][far]
        if name=="banyan":
            stem=reduce_mesh(v,f,budget)
            if not far:
                sel=np.isin(rl,np.argsort(-ra)[:115])
                strands=reduce_mesh(rv,rf[sel],3020)
                stem=np.concatenate([stem,strands])
            trunk=pack(stem,root_uv(stem))
        else:
            keep={'jungle':(225,26),'ember':(75,1),'palm':(1,1)}[name][far]
            mask=np.isin(labels,order[:keep])
            stem=reduce_mesh(v,f[mask],budget)
            trunk=pack(stem,restore_uv(stem,wood[mask]))
        if name=='palm':
            if far:
                lv,lf,_,_=components(leaves[:,:,:3])
                fronds=reduce_mesh(lv,lf,164)
                foliage=pack(fronds,restore_uv(fronds,leaves),True)
            else:foliage=pack(leaves[:,:,:3],leaves[:,:,3:],True)
        else:foliage=sprays(leaves,name,far)
        lods.append(np.concatenate([trunk,foliage]))
    counts=[len(t)//3 for t in lods]
    print(name,raw,counts,flush=True)
    write_glb(OUT/(name+'.glb'),lods,meta)
    return f"{meta['title']} by {meta['author']}\n{meta['source']}\n{meta['license']}\n{name}.glb    {raw:,} source triangles, {counts[0]:,} near, {counts[1]:,} distant\n"

if __name__=='__main__':
    credits=[build(n) for n in MODELS]
    (ROOT/'Play/Tree-credits.txt').write_text("Nature Park trees\n\nAdapted for Intropia with reduced geometry, repacked materials, color grading and distance meshes.\n\n"+"\n".join(credits),encoding="utf-8")
