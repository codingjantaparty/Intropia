"""Generate Zoya's playable GLB from the original Sketchfab mesh.

Requires NumPy, SciPy, Pillow and the Node meshoptimizer package.
"""
import json
import io
import struct
import subprocess
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.sparse import coo_matrix
from scipy.ndimage import uniform_filter
from scipy.sparse.csgraph import connected_components
from scipy.spatial.transform import Rotation

ROOT=Path(__file__).resolve().parents[1]
FEMALE=ROOT/'Game/assets/Characters/female'
SOURCE=FEMALE/'Zoya.glb'
OUTPUT=FEMALE/'ZoyaPlayable.glb'

def load(path=SOURCE):
    b=path.read_bytes()
    n=struct.unpack_from('<I',b,12)[0]
    doc=json.loads(b[20:20+n])
    def block(i):
        v=doc['bufferViews'][i]
        start=28+n+v.get('byteOffset',0)
        return b[start:start+v['byteLength']]
    def array(i):
        a=doc['accessors'][i]
        m={'VEC2':2,'VEC3':3,'VEC4':4,'SCALAR':1}[a['type']]
        return np.frombuffer(block(a['bufferView']),{5125:'<u4',5126:'<f4',5123:'<u2'}[a['componentType']],
                             a['count']*m,a.get('byteOffset',0)).reshape(-1,m)
    p,uv,f=[],[],[]
    for mesh in doc['meshes']:
        for part in mesh['primitives']:
            f.append(array(part['indices']).reshape(-1,3)+sum(map(len,p)))
            p.append(array(part['attributes']['POSITION']))
            uv.append(array(part['attributes']['TEXCOORD_0']))
    pos=np.vstack(p).astype(float)
    if path==SOURCE:
        pos=pos[:,[0,2,1]]*[1,1,-1]
    return pos,np.vstack(uv),np.vstack(f),block(doc['images'][0]['bufferView']),doc

def graph(p,f):
    edges=np.vstack([f[:,[0,1]],f[:,[1,2]],f[:,[2,0]]])
    return coo_matrix((np.ones(len(edges)),edges.T),shape=(len(p),)*2).tocsr()


def normals(p,f):
    n=np.zeros_like(p)
    a=np.cross(p[f[:,1]]-p[f[:,0]],p[f[:,2]]-p[f[:,0]])
    for i in range(3):
        np.add.at(n,f[:,i],a)
    return n/np.maximum(np.linalg.norm(n,axis=1,keepdims=True),1e-10)

def simplify():
    p,uv,f,_,_=load()
    # Merge the artificial 16-bit partitions, retaining different UV corners.
    _,k,inv=np.unique(np.c_[p,uv],axis=0,return_index=True,return_inverse=True)
    p=p[k];uv=uv[k];f=inv[f]
    weld,wi=np.unique(p,axis=0,return_inverse=True)
    n=normals(weld,wi[f])[wi]
    buf=np.c_[p,n,uv].astype('<f4').tobytes()+f.astype('<u4').tobytes()
    # Meshoptimizer collapses matching seam edges together and penalizes
    # texture distortion. The output indexes the original UV coordinates.
    script="""
const { MeshoptSimplifier: M } = require('meshoptimizer');
const data = require('fs').readFileSync(0);
const count = +process.argv[1];
const a = new Float32Array(data.buffer,data.byteOffset,count*8);
const indices = new Uint32Array(data.buffer,data.byteOffset+count*32,(data.length-count*32)/4);
const attr = new Float32Array(count*7);
for (let i=0;i<count;i++) {
    attr.set(a.subarray(8*i+3,8*i+8),7*i);
    const y=a[8*i+1]*36;
    attr[7*i+5]=Math.sin(y);
    attr[7*i+6]=Math.cos(y);
}
const lock=new Uint8Array(count);
for (let i=0;i<count;i++) {
    if(a[8*i+1]>1.416 && a[8*i+2]>.149 && Math.abs(a[8*i])<.065 && i%4===0)lock[i]=1;
}
M.ready.then(()=>{
    const [out] = M.simplifyWithAttributes(indices,a,8,attr,7,[.017,.017,.017,.55,.55,.006,.006],lock,32200*3,.05);
    process.stdout.write(Buffer.from(out.buffer,out.byteOffset,out.byteLength));
});
"""
    result=subprocess.run(['node','-e',script,str(len(p))],input=buf,stdout=subprocess.PIPE,check=True)
    tris=np.frombuffer(result.stdout,'<u4').reshape(-1,3)
    ids,fi=np.unique(tris,return_inverse=True)
    print("Simplified",len(f),"to",len(tris),"triangles")
    return p[ids],uv[ids],fi.reshape(-1,3)

def ease(y,lo,hi):
    t=np.clip((y-lo)/(hi-lo),0.,1.)
    return t*t*(3.-2.*t)

# Measurements in the supplied walking scan. X positive is anatomical left.
arms={1:np.array([[.158,1.328,.055],[.179,1.085,.029],[.204,.899,.154]]),
     -1:np.array([[-.140,1.333,.028],[-.152,1.072,-.006],[-.196,.853,.041]])}
legs={1:np.array([[.091,.838,.014],[.064,.466,-.046],[.032,.123,-.246]]),
     -1:np.array([[-.073,.837,.12],[-.046,.469,.16],[-.009,.085,.130]])}

def regions(p,f):
    from scipy.sparse.csgraph import dijkstra
    # Measure distance along the body surface from the arm, hand and torso.
    # This disambiguates fingers a few millimetres from the jeans.
    weld,idx=np.unique(p,axis=0,return_inverse=True)
    x,y,z=weld.T
    g=graph(weld,idx[f]).tocoo()
    length=np.linalg.norm(weld[g.row]-weld[g.col],axis=1)
    g=coo_matrix((length,(g.row,g.col)),shape=g.shape).tocsr()
    def distance(seed):
        return dijkstra(g,indices=np.where(seed)[0],directed=False,min_only=True)
    mid=(y>.70)&(y<1.4)
    torso=distance(mid&(abs(x-.011)<.084))
    score=[]
    for sign in [-1,1]:
        exterior=(x-.01)*sign
        limb=distance((y>.70)&(y<1.34)&(exterior>.175))
        # Prefer the true axilla over the wider part of the torso.
        delta=np.full(len(weld),-1.)
        np.subtract(torso,limb,out=delta,where=np.isfinite(limb)&np.isfinite(torso))
        score.append(delta-.006)
    r=np.zeros(len(f),dtype=int)
    xyz=p[f].mean(1)
    for sign,a in zip([-1,1],score):
        r[(a[idx[f]].mean(1)>0)&(xyz[:,1]<1.398)]=sign
    leg_zone=(r==0)&(xyz[:,1]<.932)
    r[leg_zone]=np.where(xyz[leg_zone,0]-.01>.74*(xyz[leg_zone,2]-.079),2,-2)
    low=xyz[:,1]<.583
    r[low]=np.where(xyz[low,2]<np.interp(xyz[low,1],[.1,.4,.58],[0,.045,.08]),2,-2)
    return r


def align(v,w):
    a,b=v/np.linalg.norm(v),w/np.linalg.norm(w)
    axis=np.cross(a,b)
    return Rotation.from_rotvec(axis*np.arccos(np.clip(a@b,-1,1))/np.linalg.norm(axis)).as_matrix()

def segment(p,a,b,c,d):
    # Change bone length only along its axis and preserve limb thickness.
    axis=(b-a)/np.linalg.norm(b-a)
    rel=p-a
    dist=(rel@axis)/np.linalg.norm(b-a)
    return c+rel@align(b-a,d-c).T+np.outer(dist,(d-c)*(1-np.linalg.norm(b-a)/np.linalg.norm(d-c)))

def mix(a,b,t):
    return a+(b-a)*t[:,None]

def skeleton():
    joints={}
    def bone(name,parent,x,y,z):
        joints[name]=(parent,np.array([x,y,z]))
    bone('Hips',None,0,.86,0)
    bone('Spine','Hips',0,.963,0)
    bone('Spine1','Spine',0,1.083,0)
    bone('Spine2','Spine1',0,1.213,0)
    bone('Neck','Spine2',0,1.39,0)
    bone('Head','Neck',0,1.465,0)
    for prefix,s in [('Left',1),('Right',-1)]:
        bone(prefix+'UpLeg','Hips',s*.093,.86,0)
        bone(prefix+'Leg',prefix+'UpLeg',s*.093,.466,0)
        bone(prefix+'Foot',prefix+'Leg',s*.093,.084,0)
        bone(prefix+'ToeBase',prefix+'Foot',s*.093,.027,.135)
        bone(prefix+'Shoulder','Spine2',s*.045,1.314,0)
        bone(prefix+'Arm',prefix+'Shoulder',s*.158,1.343,0)
        bone(prefix+'ForeArm',prefix+'Arm',s*.265,1.105,0)
        bone(prefix+'Hand',prefix+'ForeArm',s*.362,.886,0)
        for i,finger in enumerate(['Thumb','Index','Middle','Ring','Pinky']):
            parent=prefix+'Hand'
            for k in range(3):
                key=prefix+'Hand'+finger+str(k+1)
                joint=stretched_hand(s,i,k)
                bone(key,parent,*joint)
                parent=key
    return joints

def stretched_hand(s,i,k):
    t=([.030,.054,.073] if i==0 else [.062,.088,.110])[k]
    return [s*(.362+.405*t-(.016 if i==0 else 0)),.886-.915*t,[.043,.025,.006,-.012,-.029][i]]

def repose(p,zones,joints):
    x,y,z=p.T
    # Remove lateral sway, pelvic yaw and shoulder counter-rotation.
    yaw=np.interp(y,[.82,1.,1.17,1.33,1.48],[-.64,-.2,.025,.09,0.])
    cx=x-np.interp(y,[.82,1.,1.33,1.53],[.01,.012,.011,0.])
    cz=z-np.interp(y,[.82,1.,1.18,1.33,1.46],[.072,.088,.074,.047,.056])
    body=np.c_[cx*np.cos(yaw)+cz*np.sin(yaw),y+.022,-cx*np.sin(yaw)+cz*np.cos(yaw)]
    q=body.copy()
    w=np.zeros((len(p),len(joints)))
    def put(name,amount):
        w[:,list(joints).index(name)]+=amount
    spine=['Hips','Spine','Spine1','Spine2','Neck','Head']
    # Hair laying on shoulders follows a blend of the head and upper spine.
    yy=y+.022
    level=np.interp(yy,[.902,1.,1.1,1.28,1.396,1.47],np.arange(6))
    for i,key in enumerate(spine):
        put(key,np.maximum(0,1.-abs(level-i)))
    for s,side in [(1,'Left'),(-1,'Right')]:
        def joint(key):
            return joints[side+key][1]
        leg=zones==2*s
        arm=zones==s
        hi,knee,foot=legs[s]
        hip=joint("UpLeg")
        # Untwist the thighs together near the waistband. Preserve the jeans'
        # shared crotch while bringing each knee directly below its hip.
        thigh=segment(p,hi,knee,hip,joint('Leg'))
        yaw_hip=-.62*ease(y,.48,.775)
        dx=x-np.interp(y,[.47,.61,.74,.84],[knee[0],.077 if s==1 else -.054,
                                          .087 if s==1 else -.073,hi[0]])
        dz=z-np.interp(y,[.47,.61,.74,.84],[knee[2],.003 if s==1 else .14,
                                           .036 if s==1 else .112,hi[2]])
        plane=np.c_[s*.093+dx*np.cos(yaw_hip)+dz*np.sin(yaw_hip),
                    .466+(y-.466)*1.05,-dx*np.sin(yaw_hip)+dz*np.cos(yaw_hip)]
        thigh=mix(thigh,plane,ease(y,.51,.638))
        calf=segment(p,knee,foot,joint('Leg'),joint('Foot'))
        shoe=p-foot
        if s==1:
            # The raised shoe bends across the ball. Level the heel and toe
            # separately so the toe box is not driven below the sole.
            shoe[:,1]-=np.maximum(0.,-.181-z)*.452
            shoe[:,1]+=.123-.084
            shoe[:,2]=shoe[:,2]*1.055
        else:
            shoe[:,1]+=.001
            shoe[:,0]-=np.maximum(0.,z-.142)*.09
        shoe+=joint("Foot")
        shin=ease(y,knee[1]+.067,knee[1]-.069)
        boot=ease(y,foot[1]+.077,foot[1]+.019)
        legmix=ease(y,.799,.703)
        q[leg]=mix(body,mix(mix(thigh,calf,shin),shoe,boot),legmix)[leg]
        # The instep of each shoe can never fall below the floor.
        q[leg,1]=np.maximum(0.,q[leg,1])
        thigh_w=ease(y,.917,.774)*leg
        thigh_w*=1.-ease(y,.74,.795)*ease(abs(body[:,0]),.092,.014)
        w[leg]*=1.-thigh_w[leg,None]
        put(side+'UpLeg',thigh_w*(1-shin))
        put(side+'Leg',thigh_w*shin*(1-boot))
        put(side+'Foot',thigh_w*boot)

        sh,el,wr=arms[s]
        upper=segment(p,sh,el,joint('Arm'),joint('ForeArm'))
        lower=segment(p,el,wr,joint('ForeArm'),joint('Hand'))
        direction=np.array([-.015,-.129,.044] if s==1 else [-.007,-.134,.029])
        axis=joint('Hand')-joint('ForeArm')
        hand=(p-wr)@align(direction,axis).T+joint('Hand')
        elbow=ease(y,el[1]+.048,el[1]-.054)
        wrist=ease(y,wr[1]+.032,wr[1]-.028)
        shoulder=ease(y,1.397,1.258)*ease(abs(x-.01),.093,.151)
        shoulder=np.maximum(shoulder,ease(y,1.32,1.246))*np.maximum(ease(y,1.273,1.188),ease(abs(x-.01),.135,.182))
        q[arm]=mix(body,mix(mix(upper,lower,elbow),hand,wrist),shoulder)[arm]
        # Limit residual torso fragments to the natural upper-arm envelope.
        # This matters when the shoulder rotates behind the back at full sprint.
        axis=joint('ForeArm')-joint('Arm')
        center=joint('Arm')+np.outer((q-joint('Arm'))@axis/(axis@axis),axis)
        d=q-center
        scale=np.minimum(1.,.045/np.maximum(1e-6,np.linalg.norm(d,axis=1)))
        blend=arm*ease(y,1.08,1.135)*ease(y,1.29,1.212)
        q=mix(q,center+d*scale[:,None],blend)
        factor=arm*shoulder
        w[arm]*=1.-factor[arm,None]
        put(side+'Arm',factor*(1-elbow))
        put(side+'ForeArm',factor*elbow*(1-wrist))
        grip=factor*wrist
        down=(hand-joint('Hand'))@(axis/np.linalg.norm(axis))
        lane=np.interp(hand[:,2],[-.029,-.012,.006,.025,.043],[4,3,2,1,0])
        # The source fingers touch. Use soft lanes rather than separating
        # fused fingertips or assigning them to the nearby trouser leg.
        fingers=np.zeros(len(p))
        for i,finger in enumerate(['Thumb','Index','Middle','Ring','Pinky']):
            t=(down-(.022 if i==0 else .051))/.025
            level=np.clip(t,0,3)
            for j in range(3):
                a=grip*np.clip(1-abs(lane-i),0,1)*np.maximum(0,1-abs(level-(j+1)))
                put(side+'Hand'+finger+str(j+1),a)
                fingers+=a
        put(side+'Hand',np.maximum(0,grip-fingers))
    # Remove the residual ridge where each upper arm touched the tank.
    side=(zones==0)*ease(y,1.055,1.133)*ease(y,1.28,1.223)
    radius=.115+.015*ease(y,1.11,1.22)
    q[:,0]+=side*(np.clip(q[:,0],-radius,radius)-q[:,0])
    # Blend the inset edges into the jeans on each side of the groin.
    leg=abs(zones)==2
    q[leg,0]=np.sign(zones[leg])*np.maximum(np.sign(zones[leg])*q[leg,0],
            .010*ease(y[leg],.794,.71))
    return q,w

def split(p,uv,f,r):
    # Duplicate vertices only at the three fused garment interfaces. Above
    # each cut both sides share the same rest position and skin weights.
    welded,wi=np.unique(p,axis=0,return_inverse=True)
    corners=wi[f]
    labels=np.zeros(len(welded),int)
    seam=np.zeros(len(welded),bool)
    for region in (-1,1,2):
        shared=np.intersect1d(corners[r==region],corners[r!=region])
        seam[shared]=True
        # End the cut inside the join at the groin or armpit.
        labels[shared]=np.where(welded[shared,1]<(.787 if region==2 else 1.262),region,0)
    zones=np.repeat(r[:,None],3,axis=1)
    zones[seam[corners] & (labels[corners]==0)]=0
    # Share the transition to the torso across the base of the pelvis.
    zones[(abs(zones)==2)&(p[f,1]>.905)]=0
    records,idx=np.unique(np.stack((f,zones),axis=2).reshape(-1,2),axis=0,return_inverse=True)
    return p[records[:,0]],uv[records[:,0]],idx.reshape(-1,3),records[:,1],wi[records[:,0]]


def shirt_side(x,y,z,r):
    hair=(z<-.012)&(y>1.217)&((x>0)|(x>-.083))
    return (r==0)&(y>1.075)&(y<1.247)&(abs(x-.01)>.074)&~hair

def materials(p,uv,f,r,img):
    # Sample the baked fabric, complexion and hair within the original UV
    # islands, then use anatomical boundaries to disambiguate similar hues.
    tex=np.array(Image.open(io.BytesIO(img)).convert('RGB'))
    uv_center=uv[f].mean(1)
    pixel=(uv_center*[tex.shape[1],tex.shape[0]]).astype(int)
    rgb=tex[pixel[:,1],pixel[:,0]].astype(float)
    red,green,blue=rgb.T
    x,y,z=p[f].mean(1).T
    mat=np.zeros(len(f),int) # skin
    leg=abs(r)==2
    mat[leg & (y>.17)]=1
    mat[(r==0)&(y<1.126)]=1
    mat[leg & (y<.185) & (red>150) & (blue>red-29)]=3
    torso=(y>.876)&(y<1.411)&(abs(x-.01)<.158)
    mat[torso&(red<93)]=1
    # The silhouette of the parted fringe varies from the forehead to the
    # chin. Follow it down the face, retaining the eyes and brows as skin.
    gold=(green-blue)-.74*(red-green)
    border=np.interp(y,[1.42,1.453,1.493,1.535,1.565,1.58,1.595],
                        [.05,.054,.062,.059,.048,.034,.0])
    face_hair=(y>1.434)&((abs(x)>border)|(z<.058))
    face_hair|=(y>1.44)&(abs(x)>.037)&(gold>np.where(x<0,-4.,-1.))&(z>.128)
    face_hair|=(y>1.48)&(z<.124)
    face_hair|=(y>1.38)&(x<-.048)&(x>-.147)&(y<1.451)
    # The long lock on her right passes in front of the shoulder. The
    # opposite lock ends behind the collarbone.
    right=(x<-.03)&(x>-.132)&(z>.114)&(y>1.315)
    right|=(x<-.04)&(x>-.133)&(z>.084)&(y>1.36)
    right|=(x<-.07)&(x>-.124)&(z>.133)&(y>1.27)&(gold>-1.)
    right|=(y>1.296)&(x<-.055)&(x>-.12)&(z>.128)&(gold>2.)
    right&=(y<1.439)&((y>1.368)|(gold>-5.))
    right|=(x<-.082)&(x>-.144)&(y>1.317)&(y<1.39)&(gold>3.)
    left=(x>.056)&(x<.123)&(z<.113)&(y>1.365)&(gold>-.8)
    left|=(x>.065)&(y>1.405)&(z<.107)
    back=(z<np.interp(y,[1.24,1.32,1.385,1.44],[-.014,-.01,.011,.038]))&(y>1.214)&(red>66)
    back&=(x>-.092)|(y>1.328)
    mat[face_hair|right|left|back]=2
    # The shirt tapers around the underarm. The jeans and highlights on
    # their pocket stitching stay on the same surface as the rest of the denim.
    mat[shirt_side(x,y,z,r)]=1
    mat[(abs(r)==1)&(y<1.286)]=0
    return mat

def repair_colours(p,uv,f,r,q,w,img):
    # Parts that were touching in the scan share painted pixels. Remap
    # mixed inner-arm and tank-top corners to matching intact atlas patches.
    tex=np.array(Image.open(io.BytesIO(img)).convert('RGB'))
    px=(uv[f]*[tex.shape[1],tex.shape[0]]).astype(int)
    red=tex[px[:,:,1],px[:,:,0],0]
    x,y,z=p[f].mean(1).T
    band=(y>1.07)&(y<1.277)
    bare=band&(abs(r)==1)&(red.min(1)<105)
    cloth=shirt_side(x,y,z,r)&(red.max(1)>97)
    cool=tex[px[:,:,1],px[:,:,0],2].astype(float)>red-12.
    bare|=(abs(r)==1)&(y<1.165)&(y>.913)&cool.any(1)
    for mask,colour in [(bare,[214,161,137]),(cloth,[7,7,12])]:
        dist=np.linalg.norm(tex-np.array(colour),axis=2)
        yy,xx=np.unravel_index(uniform_filter(dist,7).argmin(),dist.shape)
        ids,idx=np.unique(f[mask],return_inverse=True)
        f[mask]=idx.reshape(-1,3)+len(q)
        coords=([xx+.5,yy+.5]+(q[ids,1:]-[1.2,0])*10)/[tex.shape[1],tex.shape[0]]
        q=np.vstack((q,q[ids]))
        uv=np.vstack((uv,coords))
        w=np.vstack((w,w[ids]))
    return q,uv,w

def close_cuts(uv,f,r,zone,wi,q,w,mat,img):
    # Sew a pair of inset panels across each previously fused interface.
    # Reuse the exact boundary positions and weights on both sides of UV seams.
    edges={}
    for i,face in enumerate(f):
        for a,b in zip(face,np.roll(face,-1)):
            edges[wi[a],wi[b]]=(i,a,b)
    panels={}
    rgb=np.array(Image.open(io.BytesIO(img)).convert("RGB"))
    for (a,b),(i,u,v) in edges.items():
        other=edges.get((b,a))
        if other is None: continue
        j,t,k=other
        if zone[u]!=zone[k] or zone[v]!=zone[t]:
            panels.setdefault((r[i],r[j]),[]).append((v,u))
    xyz,tex,weights,faces,surfaces=[q],[uv],[w],[f],[mat]
    n=len(q)
    centers={}
    for (inside,outside),boundary in panels.items():
        # Keep thigh fabric on the leg, sleeve openings on the bare upper
        # arm, and the inner side of the camisole on the torso.
        side=np.sign(inside or outside)
        leg=abs(inside)==2
        pairs=np.array(boundary)
        ids=pairs.flatten()
        center=q[ids].mean(0)
        center[0]=side*(.009 if leg else (.173 if inside else .116))
        center[2]=.0
        target=1 if leg or not inside else 0
        color=np.array([48,80,113] if leg else ([211,155,133] if inside else [8,8,15]))
        candidates=np.flatnonzero(mat==target)
        sample=uv[f[candidates]].mean(1)
        px=(sample*[rgb.shape[1],rgb.shape[0]]).astype(int)
        distance=np.linalg.norm(rgb[px[:,1],px[:,0]]-color,axis=1)
        sample=sample[distance.argmin()]
        # Keep the patch under the garment, with a small planar UV footprint.
        tex.append(sample+(q[ids,1:]-center[1:])*.006)
        tex.append(sample[None,:])
        xyz.extend((q[ids],center[None,:]))
        avg=w[ids].mean(0)
        if inside:
            avg=w[ids[zone[ids]==inside]].mean(0)
        weights.extend((w[ids],avg[None,:]))
        faces.append(np.c_[np.arange(n,n+len(ids)).reshape(-1,2),np.full(len(pairs),n+len(ids))])
        surfaces.append(np.full(len(pairs),target))
        # Each cut ends in two shared vertices. Close the opening between
        # the two panels with a triangle at each end, preserving winding.
        c=n+len(ids)
        centers[inside,outside]=c
        if (outside,inside) in centers:
            opposite=centers[outside,inside]
            starts,ends=wi[pairs].T
            caps=[]
            for i,(a,b) in enumerate(zip(starts,ends)):
                if a not in ends:caps.append([n+2*i,c,opposite])
                if b not in starts:caps.append([c,n+2*i+1,opposite])
            assert len(caps)==2
            # Route both triangles through the apex of the cut. Connecting
            # the two panel centres directly would web the arms to the top.
            junction=c+1
            left,right=(next(k for k in cap if k not in (c,opposite)) for cap in caps)
            xyz.append(np.vstack(xyz)[[left,right]].mean(0,keepdims=True))
            weights.append(np.vstack(weights)[[left,right]].mean(0,keepdims=True))
            tex.append(sample[None,:])
            fill=[]
            for cap in caps:
                for a,b in zip(cap,cap[1:]+cap[:1]):
                    if a in (left,right) or b in (left,right):
                        fill.extend([a,b,junction])
            # Each triangle belongs to one side of the join.
            cap=np.array(fill).reshape(-1,3)
            xyz.append(np.vstack(xyz)[cap.flatten()])
            weights.append(np.vstack(weights)[cap.flatten()])
            here=np.any(cap==c,axis=1)
            other_uv=np.vstack(tex)[opposite]
            tex.append(np.repeat(np.where(here[:,None],sample,other_uv),3,axis=0))
            faces.append(np.arange(c+2,c+2+cap.size).reshape(-1,3))
            surfaces.append(np.where(here,target,1 if leg or not outside else 0))
            n+=cap.size+1
        n+=1+len(ids)
    return np.vstack(xyz),np.vstack(tex),np.vstack(faces),np.vstack(weights),np.concatenate(surfaces)

def relax(q,f,w):
    # Smooth the new joins in 3D, never across a nearby unconnected limb.
    weld,ids,inv=np.unique(q,axis=0,return_index=True,return_inverse=True)
    x,y,z=weld.T
    strength=np.maximum(ease(abs(x),.090,.125)*ease(abs(x),.23,.173)*
               ease(y,1.065,1.155)*ease(y,1.37,1.24),
               ease(abs(x),.067,.022)*ease(y,.568,.66)*ease(y,.893,.778))
    g=graph(weld,inv[f])
    g=g+g.T
    g.data[:]=1.
    g=g.multiply(1./np.maximum(1.,np.asarray(g.sum(1))))
    blend=strength[:,None]
    coords=weld
    skin=w[ids]
    for _ in range(6):
        coords=coords+.49*blend*(g@coords-coords)
        skin=skin+.36*blend*(g@skin-skin)
    return coords[inv],skin[inv]

def clean_seams(q,f,w,mat):
    # Find the continuous surface across UV islands. The scan also has
    # isolated double triangles and a stray single face in the waistband.
    def topology():
        points,ids=np.unique(q.astype('f4'),axis=0,return_inverse=True)
        t=ids[f]
        edges=np.sort(np.vstack([t[:,[0,1]],t[:,[1,2]],t[:,[2,0]]]),axis=1)
        edges,index,counts=np.unique(edges,axis=0,return_inverse=True,return_counts=True)
        return points,ids,edges,index,counts
    _,_,_,index,counts=topology()
    order=np.argsort(index)
    pairs=order[counts[index[order]]==2].reshape(-1,2)%len(f)
    neighbors=coo_matrix((np.ones(len(pairs)),pairs.T),shape=(len(f),len(f)))
    _,parts=connected_components(neighbors,directed=False)
    keep=parts==np.bincount(parts).argmax()
    assert keep.mean()>.995
    f,mat=f[keep],mat[keep]

    # Collapse the three remaining sub-3 mm folded edges in the jeans.
    # All coincident UV corners must follow identical bone influences.
    points,ids,edges,_,counts=topology()
    for a,b in edges[counts>2]:
        assert np.linalg.norm(points[a]-points[b])<.003
        fold=(ids==a)|(ids==b)
        q[fold]=q[fold].mean(0)
        w[fold]=w[fold].mean(0)
    _,ids=np.unique(q.astype('f4'),axis=0,return_inverse=True)
    keep=np.all(np.diff(np.sort(ids[f],axis=1),axis=1)>0,axis=1)
    f,mat=f[keep],mat[keep]
    assert np.all(topology()[-1]==2), 'Open or multiply used edges'
    return f,mat

def export(q,uv,f,w,mat,joints,img,metadata):
    buf=bytearray()
    views,acc=[],[]
    def view(data,target=0):
        buf.extend(bytes(-len(buf)%4))
        views.append(dict(buffer=0,byteOffset=len(buf),byteLength=len(data)))
        if target: views[-1]['target']=target
        buf.extend(data)
        return len(views)-1
    def pack(array,t,dtype='<f4',target=34962):
        a=array.astype(dtype)
        obj=dict(bufferView=view(a.tobytes(),target),count=len(a),componentType={'<u2':5123,'<f4':5126}[dtype],type=t)
        if t=='VEC3':
            obj.update(min=a.min(0).tolist(),max=a.max(0).tolist())
        acc.append(obj)
        return len(acc)-1

    # Weld only for normal accumulation. Preserve discontinuous atlas UVs.
    xyz,idx=np.unique(q.astype('f4'),axis=0,return_inverse=True)
    norm=normals(xyz.astype(float),idx[f])[idx]
    norm[np.linalg.norm(norm,axis=1)<.5]=[0,1,0]
    ji=np.argsort(-w,axis=1)[:,:4]
    wt=np.take_along_axis(w,ji,axis=1)
    wt/=wt.sum(1)[:,None]
    ji[wt==0]=0
    assert np.isfinite(wt).all() and np.isfinite(q).all()
    names=list(joints)
    nodes=[]
    bind=[]
    for name,(parent,pos) in joints.items():
        children=[i for i,(k,(par,_)) in enumerate(joints.items()) if par==name]
        node=dict(name='mixamorig_'+name,translation=(pos-joints[parent][1] if parent else pos).tolist())
        if children:node['children']=children
        nodes.append(node)
        m=np.eye(4)
        m[3,:3]=-pos
        bind.append(m)
    nodes.append(dict(name="Zoya",mesh=0,skin=0))
    materials=[]
    primitives=[]
    for i,name in enumerate(['ZoyaSkin','ZoyaOutfit','ZoyaHair','ZoyaSneakers']):
        ids,ind=np.unique(f[mat==i],return_inverse=True)
        assert 0<len(ids)<65536
        attr=dict(POSITION=pack(q[ids],'VEC3'),NORMAL=pack(norm[ids],'VEC3'),
                  TEXCOORD_0=pack(uv[ids],'VEC2'),JOINTS_0=pack(ji[ids],'VEC4','<u2'),
                  WEIGHTS_0=pack(wt[ids],'VEC4'))
        primitives.append(dict(attributes=attr,indices=pack(ind.flatten(),'SCALAR','<u2',34963),material=i))
        materials.append(dict(name=name,doubleSided=True,
            pbrMetallicRoughness=dict(baseColorTexture=dict(index=0),metallicFactor=0.,roughnessFactor=.83)))
    asset=dict(version="2.0",generator="Intropia / Pipeline/zoya.py",extras=metadata)
    asset['extras']['changes']='Simplified, restored neutral pose, repaired contact areas, split tint regions, added skeleton and skin weights.'
    doc=dict(asset=asset,scene=0,scenes=[dict(nodes=[0,len(names)])],nodes=nodes,
             meshes=[dict(name='Zoya',primitives=primitives)],materials=materials,
             skins=[dict(joints=list(range(len(names))),skeleton=0,
                         inverseBindMatrices=pack(np.array(bind),'MAT4',target=0))],
             textures=[dict(source=0)],images=[dict(bufferView=view(img),mimeType='image/png')],
             bufferViews=views,accessors=acc)
    buf.extend(bytes(-len(buf)%4))
    doc['buffers']=[dict(byteLength=len(buf))]
    js=json.dumps(doc,separators=(',',':')).encode()
    js+=b' '*(-len(js)%4)
    OUTPUT.write_bytes(struct.pack('<4sIII4s',b'glTF',2,28+len(js)+len(buf),len(js),b'JSON')+
                       js+struct.pack('<I4s',len(buf),b'BIN\0')+buf)
    print(OUTPUT,len(f),'triangles',len(joints),'bones',len(buf),'buffer bytes')

def build(data=None):
    p,uv,f=simplify() if data is None else data
    # Zero-area texture seam remnants can survive index simplification.
    _,weld=np.unique(p,axis=0,return_inverse=True)
    f=f[np.all(np.diff(np.sort(weld[f],axis=1),axis=1)>0,axis=1)]
    r=regions(p,f)
    p,uv,f,zone,wi=split(p,uv,f,r)
    joints=skeleton()
    q,w=repose(p,zone,joints)
    _,_,_,img,doc=load()
    mat=materials(p,uv,f,r,img)
    q,uv,f,w,mat=close_cuts(uv,f,r,zone,wi,q,w,mat,img)
    q,uv,w=repair_colours(p,uv,f[:len(r)],r,q,w,img)
    q,w=relax(q,f,w)
    f,mat=clean_seams(q,f,w,mat)
    export(q,uv,f,w,mat,joints,img,doc['asset']['extras'])

if __name__=='__main__':
    build()

