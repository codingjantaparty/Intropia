"""Offline conversion of two Dublin OBJ tiles to Intropia's flat street plane.
Run from the project root with Python, numpy, OpenCV and scipy. See Play/Dublin-credits.txt.
The generated files are included, so normal Godot builds require no external data.
"""
from pathlib import Path
import gzip, hashlib, struct
from collections import defaultdict
import numpy as np
import cv2
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

ROOT=Path(__file__).resolve().parent.parent
SOURCE=ROOT/'Temp/Dublin'
OUT=ROOT/'Game/stream'
HALF=384
SCALE=4
SIDE=2*HALF*SCALE
occupied=np.zeros((SIDE,SIDE),np.uint8)
ground=np.zeros_like(occupied)
heights=np.zeros_like(occupied)
chunks=defaultdict(list)
count=0

def px(points):
    return np.rint((np.asarray(points)+HALF)*SCALE).astype(np.int32)

def tile(tag):
    global count
    path=SOURCE/(tag+'.obj')
    assert hashlib.sha256(path.read_bytes()).hexdigest() in path.with_suffix('.ptr').read_text()
    lines=path.read_text().splitlines()
    vertices=np.array([l.split()[1:4] for l in lines if l.startswith('v ')],float)*1000
    faces=np.array([l.split()[1:4] for l in lines if l.startswith('f ')],np.int32)-1
    # Rejoin adjacent 1 km tiles, then rotate so the long boulevard runs along Z.
    vertices[:,0]+=500
    vertices[:,2]+=500+(1000 if tag=='D3' else 0)
    x,z=vertices[:,0]-488,vertices[:,2]-800
    co,si=np.cos(np.radians(16)),np.sin(np.radians(16))
    vertices[:,0]=co*x-si*z
    vertices[:,2]=si*x+co*z
    edges=faces[:,[0,1,1,2,2,0]].reshape(-1,2)
    _,group=connected_components(coo_matrix((np.ones(len(edges)),edges.T),shape=(len(vertices),)*2),directed=False)
    ids=group[faces[:,0]]
    for idx in np.unique(ids):
        ids_v=group==idx
        v=vertices[ids_v]
        if len(v)<6 or len(v)>8000:continue
        lo,hi=v.min(0),v.max(0)
        if np.any(lo[[0,2]]>HALF) or np.any(hi[[0,2]]<-HALF):continue
        tr=vertices[faces[ids==idx]].copy()
        normal=np.cross(tr[:,1]-tr[:,0],tr[:,2]-tr[:,0])
        wall=(np.abs(normal[:,1])<.0001)&(np.ptp(tr[:,:,1],axis=1)>1.8)
        if not wall.any():continue
        # Omit surveyed bridge decks, the terrain and the printing base.
        if lo[2]>121 and hi[2]<194:continue
        # The survey extrudes the elevated railway down to the river bed.
        # Render the viaduct separately so pedestrians can pass underneath.
        if lo[0]>270 and hi[0]-lo[0]>180:continue
        h=np.clip(np.median(np.ptp(tr[wall,:,1],axis=1)),3.8,64)
        roof=normal[:,1]>.0001
        if not roof.any():continue
        for tri in px(tr[roof][:,:,[0,2]]):
            cv2.fillConvexPoly(occupied,tri,255)
            cv2.fillConvexPoly(heights,tri,int(h))
        keep=wall|roof
        tr=tr[keep]
        # Preserve the measured building perimeter and elevations relative to the base.
        tr[:,:,1]=np.where(tr[:,:,1]>(lo[1]+hi[1])*.5,h,-.16)
        normal=normal[keep]
        normal/=np.linalg.norm(normal,axis=1)[:,None]
        # Per-face projected coordinates for the procedural masonry, trim and windows.
        dot=tr[:,:,0]*normal[:,2:3]-tr[:,:,2]*normal[:,0:1]
        style=(count*73+29)%211/211.
        arr=np.empty((len(tr),3,10),dtype='<f4')
        arr[:,:,:3]=tr
        arr[:,:,3:6]=normal[:,None,:]
        arr[:,:,6]=dot
        arr[:,:,7]=tr[:,:,1]
        arr[:,:,8]=h
        arr[:,:,9]=style
        # Reverse OBJ winding for the Godot clockwise front face.
        center=tuple(np.clip(np.floor(((lo+hi)*.5)[[0,2]]/32),-12,11).astype(int))
        for tri in arr:chunks[center].append(tri[[0,2,1]])
        count+=1

for tag in ('D2','D3'):tile(tag)
# Paths surveyed from the same model in the local street frame. Widths and
# bridge approaches are simplified for cars, including the tram crossing.
roads=[
 (22,[(0,-410),(0,211)]),(13,[(-1,199),(-19,248),(-38,310),(-66,410)]),
 (14,[(9,201),(32,248),(64,308),(88,356),(108,390)]),
 (11,[(-396,7),(-264,17),(-130,23),(-25,35),(323,35),(395,28)]),
 (8,[(-396,-126),(-230,-128),(0,-127),(393,-128)]),
 (6,[(-215,-381),(-169,-185),(-148,-127),(-140,21)]),
 (6,[(-272,-360),(-228,-210),(-198,-126)]),
 (7,[(-344,57),(-268,53),(-256,-123)]),
 (6,[(-358,105),(-258,93),(-165,82),(-42,69)]),
 (6,[(-306,-18),(-286,70),(-266,144)]),
 (5,[(-54,32),(-45,68),(-48,132)]),
 (6,[(-129,-188),(-10,-193),(124,-193)]),
 (6,[(-124,-59),(121,-48)]),
 (6,[(150,-376),(147,-129),(143,111)]),
 (6,[(89,-300),(86,-125),(82,-29)]),
 (6,[(15,-18),(137,-16)]),(6,[(48,85),(142,78),(300,83)]),
 (9,[(-363,269),(-185,286),(-60,302),(63,321)]),
 (7,[(-275,229),(-261,350)]),(6,[(-128,221),(-139,383)]),
 (8,[(78,221),(174,244),(319,302),(384,332)]),
 (8,[(116,192),(122,135),(137,91)]),
 (6,[(296,195),(300,282)]),
]
north=[(-400,168),(-260,155),(-116,146),(0,135),(132,124),(234,125),(400,126)]
south=[(-400,224),(-260,216),(-116,201),(0,192),(132,182),(234,184),(400,189)]
for bank,shift in [(north,-10),(south,10)]:
    roads.append((10,[(x,y+shift) for x,y in bank]))
for width,line in roads:
    cv2.polylines(ground,[px(line)],False,90,width*SCALE)
river=np.zeros_like(ground)
cv2.fillPoly(river,[px(north+south[::-1])],255)
for x,w in [(0,44),(-263,5),(125,15)]:
    line=px([(x,109 if x!=-263 else 145),(x,232)])
    cv2.polylines(river,[line],False,0,w*SCALE)
    if x!=-263:cv2.polylines(ground,[line],False,90,(w-5)*SCALE)
ground[river>0]=200
# Mark long street edges and the Liffey independently of visible stream cells.
road=(ground==90).astype('uint8')
curb=cv2.morphologyEx(road,cv2.MORPH_GRADIENT,np.ones((2,2),np.uint8))
ground[(curb!=0)&(ground!=200)]=45
ground[occupied>0]=250
occupied[river>0]=255
# Keep the main bridge's pedestrian edges clear of stray survey triangles.
cv2.rectangle(occupied,tuple(px([-20,121])),tuple(px([20,202])),0,-1)
outside=cv2.distanceTransform(255-occupied,cv2.DIST_L2,5)
inside=cv2.distanceTransform(occupied,cv2.DIST_L2,5)
distance=np.clip(128+np.rint((outside-inside)*4),0,255).astype('uint8')
for name,img in [('distance',distance),('ground',ground)]:
    (OUT/('dublin_'+name+'.bin')).write_bytes(gzip.compress(img.tobytes(),compresslevel=7,mtime=0))
# Simplified collision contours keep the navigation bake and bat queries small.
merged=cv2.morphologyEx(occupied,cv2.MORPH_CLOSE,np.ones((5,5),np.uint8))
contours,_=cv2.findContours(merged,cv2.RETR_EXTERNAL,cv2.CHAIN_APPROX_SIMPLE)
outlines=[]
for cnt in contours:
    poly=cv2.approxPolyDP(cnt,1.75,True).reshape(-1,2)
    if len(poly)>=3 and abs(cv2.contourArea(poly))>12:outlines.append(poly/SCALE-HALF)
with (ROOT/'Pipeline/dublin.dat').open('wb') as file:
    file.write(struct.pack('<III',count,len(outlines),len(chunks)))
    for poly in outlines:
        file.write(struct.pack('<I',len(poly)))
        file.write(poly.astype('<f4').tobytes())
    for (x,z),tris in chunks.items():
        mesh=np.array(tris,dtype='<f4').reshape(-1,10)
        file.write(struct.pack('<iiI',x,z,len(mesh)))
        for sl in (slice(0,3),slice(3,6),slice(6,8),slice(8,10)):
            file.write(mesh[:,sl].copy().tobytes())
    # Small inset silhouettes keep the far end of each street visible.
    lod=heights.reshape(96,32,96,32).min(axis=(1,3))
    file.write(lod.tobytes())
print(count,'buildings',len(outlines),'contours',sum(map(len,outlines)),'edges',len(chunks),'cells',sum(map(len,chunks.values())),'triangles')
for z in [-250,-200,-125,-80,0,31,85,125,165,201,237,272,310]:
    print(z, [int(distance[(HALF+z)*SCALE,(HALF+x)*SCALE])-128 for x in [-16,-9,-4,0,4,9,16,125]])

