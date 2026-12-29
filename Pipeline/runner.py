"""Build the playable runner's head from Ice Cream Girl by YØD (CC BY 4.0).
Run from MCV with NumPy, SciPy and Pillow.
Download the credited GLB to Temp/ice-cream-girl.glb before regenerating.
The shipped game only needs the baked vertex data and the credits.
"""
import struct
from pathlib import Path

import crowd_io as io
import numpy as np
from scipy.spatial import cKDTree, Delaunay
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial.transform import Rotation
from scipy.interpolate import RBFInterpolator
from PIL import Image
from io import BytesIO

def source():
    io.read('Temp/ice-cream-girl.glb')
    g=io.g
    primitives=[m['primitives'][0] for m in g['meshes']]
    def attr(k):
        return np.concatenate([io.data(t['attributes'][k]) for t in primitives])
    a=g['bufferViews'][g['images'][0]['bufferView']]
    img=np.asarray(Image.open(BytesIO(io.b[a['byteOffset']:a['byteOffset']+a['byteLength']])).convert('RGB'))
    uv=attr('TEXCOORD_0')%1
    col=img[(uv[:,1]*len(img)).astype(int),(uv[:,0]*img.shape[1]).astype(int)]
    xyz=attr('POSITION')[:,[0,2,1]]*[1,-1,1]
    tris=[]
    j=0
    for pr in primitives:
        tris.append(io.data(pr['indices']).reshape(-1,3).astype(np.int32)+j)
        j+=g['accessors'][pr['attributes']['POSITION']]['count']
    v,ix,inv=np.unique(xyz.round(6),axis=0,return_index=True,return_inverse=True)
    return v,inv.ravel()[np.concatenate(tris)],col[ix]

def compact(v,f,c):
    ids,rev=np.unique(f,return_inverse=True)
    return v[ids],rev.reshape(-1,3),c[ids]

def edges(f):
    e=f[:,[0,1,1,2,2,0]].reshape(-1,2)
    _,ind,count=np.unique(np.sort(e,axis=1),axis=0,return_index=True,return_counts=True)
    return e[ind[count==1]]

def cut(v,f,c):
    # Local face coordinates in mm. Isolate the bob, ears, jaw and face.
    rot=Rotation.from_euler('yxz',[32,12,-3.5],degrees=True).as_matrix()
    v=(v-[0,.905,.015])@rot.T*1000
    v[:,0]+=5
    x,y,z=v.T
    mask=(y> -123)&~((y< -61)&(z>46+.48*(y+61)))
    v,f,c=compact(v,f[mask[f].all(1)],c)
    graph=coo_matrix((np.ones(f.size),(f.flatten(),f[:,[1,2,0]].flatten())),shape=(len(v),)*2)
    _,lab=connected_components(graph,directed=False)
    v,f,c=compact(v,f[lab[f[:,0]]==np.bincount(lab).argmax()],c)
    return v,f,c

def reduce_head(v,f):
    # Use a tighter spatial grid at the eyes, ears and jaw than on the hair.
    x,y,z=v.T
    small=(z>5)&(abs(x)<85)&(y<67)
    step=np.where(small,2.9,6.)
    cells=np.rint(v/step[:,None]).astype(np.int32)
    cells[small,0]+=1000
    _,clusters=np.unique(cells,axis=0,return_inverse=True)
    clusters=clusters.ravel()
    size=np.bincount(clusters)
    p=np.stack([np.bincount(clusters,weights=t)/size for t in v.T],1)
    r=clusters[f]
    a,b,c=r.T
    r=r[(a!=b)&(a!=c)&(b!=c)]
    # Drop duplicate and reversed facets formed at very thin strands.
    _,ids,count=np.unique(np.sort(r,axis=1),axis=0,return_index=True,return_counts=True)
    r=r[ids[count==1]]
    e=edges(f)
    rim=np.unique(clusters[e[:,0][v[e[:,0],2]>8]])
    return p,r,rim
def face_map(v,c):
    # Project the original brow, eye and nose detail onto the simplified face.
    # The front half of the face is single valued in this projection.
    x,y,z=v.T
    mask=(abs(x)<74)&(y>-62)&(y<78)&(z>14)
    uv=v[mask,:2]
    z=z[mask]
    q=np.mgrid[0:256,0:256].reshape(2,-1).T[:,::-1]/2-64
    ds,near=cKDTree(uv).query(q,k=7)
    front=z[near].max(1)
    score=1/(.14+ds**2+np.maximum(0,front[:,None]-z[near]-3)**2)
    rgb=(c[mask][near]*score[:,:,None]).sum(1)/score.sum(1)[:,None]
    return np.clip(rgb,0,255).astype('u1')

def close_mouth(v,f,c,rim):
    # Fill the scan opening with a rounded jaw, chin and closed lips.
    assert len(rim)>=8
    boundary=v[rim]
    def plane(xyz):
        return np.array([xyz[:,0],xyz[:,1]+xyz[:,2]]).T
    border=plane(boundary)
    base=Delaunay(border)
    grid=np.mgrid[-43:44:2,-107:14:2].reshape(2,-1).T
    grid=grid[base.find_simplex(grid)>=0]
    grid=grid[cKDTree(border).query(grid)[0]>2.2]
    control=list(boundary)
    for h,z,w in [(-63,74,12),(-70,71,13),(-79,68,17),(-91,62,19),(-99,58,19),(-108,56,18),(-117,52,14),(-123,43,10),(-124,32,11)]:
        control.extend([[0,h,z],[w,h,z-4],[-w,h,z-4]])
    control=np.array(control)
    z=RBFInterpolator(plane(control),control[:,2],smoothing=1.5)(grid)
    x,y=grid.T
    u=x/27.
    d=y+11+9*u*u
    span=np.clip(1-u*u,0,1)
    top=(9-2*np.exp(-(x/4.)**2))*span
    bottom=10*span
    soft=np.exp(-((d-4)/5)**2)+.83*np.exp(-((d+5)/5)**2)
    lift=3.25*soft*span
    patch=np.column_stack([x,y-z-.46*lift,z+lift*.54])
    tri=Delaunay(np.vstack([border,grid])).simplices
    tri=tri[(tri>=len(rim)).any(1)]
    links=np.r_[rim,np.arange(len(v),len(v)+len(patch))]
    lip=np.clip(np.minimum(top-d,bottom+d)*.6+.18,0,1)*(span>0)
    tone=np.array([217,151,134])+np.clip((y+85)/30,-1,0)[:,None]*[44,51,44]
    red=np.array([200,90,96])+np.clip(-d/10,-1,1)[:,None]*[29,43,45]
    line=np.clip(1.12-abs(d)/2.4,0,1)*np.clip(span*5,0,1)
    tint=tone+(red-tone)*lip[:,None]
    tint+=(np.array([88,29,43])-tint)*line[:,None]
    distance,ind=cKDTree(border).query(grid,k=4)
    w=1/(distance**2+1)
    tint+=(np.average(c[rim][ind],axis=1,weights=np.tile(w[:,:,None],(1,1,3)))-tint)*np.clip(1-distance[:,:1]/15,0,1)
    return np.vstack([v,patch]),np.vstack([f,links[tri]]),np.vstack([c,tint])

def bake(v,f,c):
    p,r,rim=reduce_head(v,f)
    m=face_map(v,c)
    dist,sample=cKDTree(v).query(p,k=6)
    w=1/(.5+dist**2)
    rgb=(c[sample]*w[:,:,None]).sum(1)/w.sum(1)[:,None]
    p,r,rgb=close_mouth(p,r,rgb,rim)
    # Godot uses clockwise face order. Turn to face the player's local -Z.
    p=(p+[1,134,58])*[-.000963,.001,-.000903]
    dst=Path('Game/runner/head.bin')
    dst.parent.mkdir(exist_ok=True)
    with dst.open('wb') as stream:
        stream.write(struct.pack('<II',len(p),len(r)))
        stream.write(p.astype('<f4').tobytes())
        stream.write(rgb.clip(0,255).astype('u1').tobytes())
        stream.write(r[:,::-1].astype('<i4').tobytes())
        stream.write(m.tobytes())
    print('Runner head',len(p),'vertices,',len(r),'triangles,',dst.stat().st_size,'bytes')

if __name__=='__main__':
    v,f,c=cut(*source())
    bake(v,f,c)
