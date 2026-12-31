"""Bake Club Nova's editable metric blockout and matching walk-test data.
Run python Pipeline/club_nova.py from the project root. No third party modules.
Local +Z is the entrance, local X runs from the bar to the lounges, Y is up.
"""
from collections import defaultdict
from math import cos, sin, pi, radians, hypot, atan2, dist
from pathlib import Path
import json
import struct

OUT = Path(__file__).resolve().parents[1] / 'Game/island/club_nova'
DECK = 6.3
# Flat swatches distinguish volumes during review. No final texture dependencies.
palette = {
    'shell':'403955', 'basalt':'28273f', 'slate':'615d79', 'deck':'aaa1b6',
    'reveal':'19192f', 'stone':'ded5cc', 'champagne':'dda96d', 'tread':'d8ccd3',
    'floor':'817991', 'dance':'32304c', 'rail':'989aca', 'plum':'6a4683',
    'seat':'996aab', 'lavender':'b59bff', 'ice':'80e0eb', 'warm':'ffdeac',
    'glass':'ae94c1', 'hedge':'415865', 'runner':'9a3559', 'orchid':'ff69e7', 'screen':'4d3977',
}
glow = {'ice':.70, 'warm':.65, 'orchid':.65, 'lavender':.52, 'screen':.16}
parts = defaultdict(lambda:defaultdict(lambda:[[], [], [], []]))
blocks = []
seats = []
group = ''
def zone(name):
    global group
    group = name

def face(mat,*p):
    pos,nor,uv,idx = parts[group][mat]
    if group=='03 Entrance/Wordmark':
        p=[(x,y,z-x*x/26.36) for x,y,z in p]
    if group=='23 Service elevation/Rear signage' and p[0][2]>0:
        p=[(-x,y,-z) for x,y,z in p]
    p=[(x,y+.64,z) for x,y,z in p]
    a,b,c = p[:3]
    u,v = [[k-l for k,l in zip(q,a)] for q in (b,c)]
    n = [u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0]]
    size = hypot(*n)
    assert size > 1e-8, (group,p)
    n = [k/size for k in n]
    k = len(pos)//3
    for i in range(2,len(p)):
        idx.extend((k,k+i-1,k+i))
    axes = [(2,1),(0,2),(0,1)][max(range(3),key=lambda j:abs(n[j]))]
    for xyz in p:
        pos.extend(xyz)
        nor.extend(n)
        uv.extend(xyz[j] for j in axes)

def obstacle(x,z,w,d,y,h,angle=0):
    blocks.append([round(t,5) for t in (x,z,w,d,y,y+h,angle)])

def prism(mat,p,y,h):
    # p is a counter-clockwise convex XZ perimeter. Horizontal faces point out.
    lo = [(x,y,z) for x,z in p]
    hi = [(x,y+h,z) for x,z in p]
    face(mat,*lo)
    face(mat,*reversed(hi))
    for i in range(len(p)):
        face(mat,lo[i-1],hi[i-1],hi[i],lo[i])

def box(mat,x,z,w,d,y,h,solid=False,angle=0,bevel=0):
    assert min(w,d,h)>0
    a,b=w/2,d/2
    if bevel:
        e=min(bevel,a*.925,b*.925)
        p=[(-a+e,-b),(a-e,-b),(a,-b+e),(a,b-e),(a-e,b),(-a+e,b),(-a,b-e),(-a,-b+e)]
    else:
        p=[(-a,-b),(a,-b),(a,b),(-a,b)]
    cs,sn=cos(angle),sin(angle)
    prism(mat,[(x+cs*u-sn*v,z+cs*v+sn*u) for u,v in p],y,h)
    if solid:obstacle(x,z,w,d,y,h,angle)

def drum(mat,x,z,r,y,h,solid=False,n=24):
    prism(mat,[(x+r*cos(i*2*pi/n),z+r*sin(i*2*pi/n)) for i in range(n)],y,h)
    if solid:obstacle(x,z,1.9*r,1.9*r,y,h)

def beam(mat,a,b,w,h=None):
    # Rectangular beam with horizontal transverse axis. Supports sloping stairs.
    h=h or w
    dx,dy,dz=(b[i]-a[i] for i in range(3))
    lng=dist(a,b)
    flat=hypot(dx,dz)
    side=(-dz/flat,0,dx/flat)
    up=(-dy*dx/(lng*flat),flat/lng,-dy*dz/(lng*flat))
    def end(pt):
        return [tuple(pt[i]+u*w*.5*side[i]+v*h*.5*up[i] for i in range(3))
                for u,v in [(-1,-1),(1,-1),(1,1),(-1,1)]]
    left,right=end(a),end(b)
    face(mat,*left)
    face(mat,*reversed(right))
    for i in range(4):
        face(mat,left[i-1],right[i-1],right[i],left[i])

def arc(mat,x,z,r,width,y,h,start=0,extent=360,n=96,solid=False):
    # Annular strip with separate faces for the inner and outer radii.
    def section(i):
        a=radians(start+i*extent/n)
        return [(x+t*cos(a),v,z+t*sin(a)) for t,v in
                [(r-width*.5,y),(r+width*.5,y),(r+width*.5,y+h),(r-width*.5,y+h)]]
    p=section(0)
    if extent<360:face(mat,*reversed(p))
    for i in range(1,n+1):
        q=section(i)
        for j in range(4):face(mat,p[j-1],p[j],q[j],q[j-1])
        if solid:
            a=radians(start+(i-.5)*extent/n)
            obstacle(x+r*cos(a),z+r*sin(a),width,2*r*sin(radians(extent/n)*.5),y,h,a)
        p=q
    if extent<360:face(mat,*p)

def rail(a,b,base,high=None,solid=True):
    """1.2 m balustrade. Endpoints are XZ and base elevation can change."""
    high=base if high is None else high
    x,z=a
    X,Z=b
    for mat,dy,w,h in [('basalt',.09,.15,.18),('rail',.625,.05,.92),
                       ('champagne',1.135,.13,.13),('lavender',1.049,.077,.036)]:
        beam(mat,(x,base+dy,z),(X,high+dy,Z),w,h)
    length=dist(a,b)
    count=max(1,round(length/2.15))
    for i in range(count+1):
        t=i/count
        box('shell',x+(X-x)*t,z+(Z-z)*t,.092,.092,base+(high-base)*t,1.09)
    if solid:
        obstacle((x+X)/2,(z+Z)/2,length,.135,min(base,high),abs(high-base)+1.22,atan2(Z-z,X-x))

def portal(x,z,y,w,h,band,depth,mat):
    # Splayed upper corners repeat at the entrance, proscenium and balcony.
    f=min(w*.16,h*.32)
    outline=[(-w*.5,0),(-w*.5,h-f),(-w*.5+f,h),(w*.5-f,h),(w*.5,h-f),(w*.5,0)]
    # Mitred joints keep the silhouette continuous at every scale.
    inner=[(-w*.5+band,0),(-w*.5+band,h-f-.414214*band),
           (-w*.5+f+.414214*band,h-band),(w*.5-f-.414214*band,h-band),
           (w*.5-band,h-f-.414214*band),(w*.5-band,0)]
    def strip(i):
        return [(x+u,y+v,z+t*depth/2) for (u,v),t in
                [(outline[i],-1),(inner[i],-1),(inner[i],1),(outline[i],1)]]
    p=strip(0)
    face(mat,*p)
    for i in range(1,6):
        q=strip(i)
        for j in range(4):face(mat,p[j-1],q[j-1],q[j],p[j])
        p=q
    face(mat,*reversed(p))

def cap(mat,c,r,half,y,h):
    # The short chord meets the wall and the convex edge faces the street.
    from math import asin
    a=asin(half/r)
    prism(mat,[(r*sin(a-2*a*i/40),c+r*cos(a-2*a*i/40)) for i in range(41)],y,h)

def facade():
    zone('03 Entrance/Drum and marquee')
    # The street elevation is a shallow cylindrical tower between glazed wings.
    box('basalt',0,22.26,16,.52,5.63,7.2,True)
    cap('shell',11.8,13.18,8.12,5.85,6.74)
    cap('basalt',11.8,13.32,8.24,12.58,.57)
    cap('lavender',11.8,13.36,8.26,12.66,.105)
    for side in [-1,1]:
        for offset,mat,width in [(6.93,'basalt',1.16),(6.7,'ice',.145),(7.16,'orchid',.16)]:
            box(mat,side*offset,23.27 if mat=='basalt' else 23.74,width,.92 if mat=='basalt' else .16,5.87,6.52,angle=-side*.49)
    cap('basalt',11.8,15.46,10.61,5.02,1.05)
    cap('orchid',11.8,15.52,10.73,5.86,.167)
    cap('warm',11.8,15.52,10.73,5.1,.106)
    cap('slate',11.8,15.23,10.48,4.95,.07)
    for j in range(-3,4):
        x=j*2
        drum('warm',x,25.85-.037*x*x,.16,4.926,.027,n=16)
    zone('03 Entrance/Wordmark')
    # Set the mesh lettering onto the same curved sign face.
    word('NOVA',25.18,7.08,2.37,2.88,'orchid')
    word('CLUB',25.12,10.16,1.08,1.51,'lavender')
    zone('03 Entrance/Glazed lobby')
    box('basalt',0,22.25,9,.5,3.5,.17,True)
    box('glass',0,22.28,9,.065,3.67,1.31)
    for side in [-1,1]:
        box('shell',side*6.42,22.34,3.86,.74,0,5.69,True)
        box('basalt',side*7.18,22.97,1.56,1.6,0,5.02,True,bevel=.22)
        box('lavender',side*7.12,23.78,.169,.08,0,5.02)
        box('glass',side*3.68,22.29,1.64,.075,0,3.5,True)
        for x in [2.86,4.47]:
            box('reveal',side*x,22.29,.145,.23,0,4.98,True)
        box('warm',side*5.37,22.78,.32,.16,1.34,1.46)
        # Open double leaves keep a clear passage into reception.
        box('glass',side*2.98,21, .079,2.49,0,3.48,True)
        for y in [.05,3.38]:box('basalt',side*2.98,21,.14,2.49,y,.105)
        box('champagne',side*2.98,19.78,.12,.14,0,3.5)
        box('warm',side*2.89,20.22,.066,.083,.88,.94)
    zone('18 Approach/Terrace and runner')
    box('slate',0,29,59.95,13,-.87,.228)
    box('basalt',0,25.96,16.98,6.92,-.64,.64,bevel=.21)
    box('runner',0,25.96,5.4,6.92,0,.017)
    for j in range(4):
        wid=10.2+.54*j
        z=29.73+.62*j
        box('slate',0,z,wid,.62,-.64,.64-.16*j)
        box('orchid',0,z+.315,wid-.09,.025,-.075-.16*j,.043)
        box('runner',0,z,5.4,.625,-.16*(j+1),.178)
    box('runner',0,33.61,5.4,3.42,-.64,.025)
    for side in [-1,1]:
        zone('18 Approach/Terrace and runner')
        box('champagne',side*2.69,25.96,.048,6.92,.017,.007)
        box('champagne',side*2.69,33.61,.048,3.42,-.615,.007)
        rail((side*5.1,29.3),(side*5.1,31.9),0,-.64)
        zone('18 Approach/Reflecting basins')
        x=side*15.84
        box('basalt',x,30.27,9.61,5.87,-.64,.42,True,bevel=.22)
        box('slate',x,30.27,9.48,5.75,-.22,.105,bevel=.22)
        box('screen',x,30.27,9.04,5.29,-.115,.022,bevel=.16)
        for j in [-1,0,1]:
            drum('lavender',x+j*2.04,30.27,.42 if j==0 else .23,-.093,.03)
        zone('18 Approach/Planter beds')
        for x,z,w,d in [(18.21,25.84,18.5,1.75),(24.89,30.81,1.6,8.25),
                        (17.14,34.28,13.84,1.28),(9.76,32.68,1.15,4.48),(7.62,28.1,4.08,2.16)]:
            box('shell',side*x,z,w,d,-.64,.87,True,bevel=.13)
            box('hedge',side*x,z,w-.18,d-.17,.23,.35,bevel=.12)
        for z in [30.1,34.53]:
            box('basalt',side*6.64,z,.42,.42,-.64,1.05,True,bevel=.048)
            box('warm',side*6.64,z,.38,.38,.41,.34,bevel=.04)
            box('basalt',side*6.64,z,.43,.43,.75,.041,bevel=.044)
        zone('22 Landscape study/Palm masses')
        for x,z,ht in [(7.87,28.1,3.52),(22.35,25.84,5.43)]:
            x*=side
            drum('basalt',x,z,.155,.58,ht-.59,True,12)
            for i in range(11):
                a=i*2.39996
                reach=ht*(.63-i*.028)
                spread=.38-i*.014
                lift=.39+i*.097
                def leaf(u,v,dy):
                    return (x+reach*u*cos(a)-spread*v*sin(a),ht+dy,z+reach*u*sin(a)+spread*v*cos(a))
                start=leaf(0,0,-.18)
                tip=leaf(1,0,-.69+i*.19)
                mid=leaf(.47,0,lift)
                for direction in [-1,1]:
                    edge=leaf(.46,direction,lift-.32)
                    for tri in [(start,mid,edge),(edge,mid,tip)]:
                        face('hedge',*tri)
                        face('hedge',*reversed(tri))
    for side,tag in [(-1,'Left'),(1,'Right')]:
        zone('19 Glazed wings/'+tag+' curtain wall')
        for y,h in [(0,5.83),(6.3,4.73)]:
            # A sliding opening at the outer end of each upper window bay.
            for i in range(5):
                x=side*(12.08+2.72*i)
                if y==0 or i!=3:box('glass',x,22.26,2.72,.072,y,h,True)
                box('basalt',x-side*1.36,22.25,.13,.24,y,h,True)
            box('basalt',side*24.31,22.25,.18,.27,y,h,True)
            box('basalt',side*17.51,22.29,13.61,.23,y+h*.73,.115)
            box('glass',side*29.73,16.24,.075,11.55,y,h,True)
            for j in range(4):
                box('basalt',side*29.72,10.54+3.74*j,.24,.16,y,h,True)
            box('basalt',side*29.73,16.21,.19,11.56,y+h*.73,.115)
        box('shell',side*27.16,22.23,5.68,.54,0,12.16,True)
        box('basalt',side*9.31,22.53,2.87,1.08,0,12.09,True,bevel=.17)
        for offset,mat in [(8.48,'ice'),(9.64,'lavender'),(9.99,'orchid')]:
            box(mat,side*offset,23.09,.149,.066,.16,11.77)
        box('plum',side*25.27,22.75,1.5,1.04,0,12,True,bevel=.14)
        box('lavender',side*25.29,23.31,.18,.1,.16,11.68)
        box('basalt',side*26.78,22.69,1.09,.55,0,11.68,True,bevel=.13)
        box('ice',side*26.78,22.98,.158,.04,0,11.54)
        box('warm',side*28.91,22.55,.31,.15,3.55,1.34)
        box('basalt',side*29.77,10.41,.73,.93,0,12.19,True)
        box('orchid',side*30.15,10.46,.044,.22,0,12.12)
        zone('20 Outer balconies/'+tag+' terrace')
        box('slate',side*17.43,23.7,14.37,2.4,5.88,.42)
        box('basalt',side*17.43,24.89,14.37,.24,5.74,.56)
        box('orchid',side*17.43,25.035,14.37,.056,5.88,.12)
        rail((side*10.34,24.78),(side*24.52,24.78),DECK)
        for x in [10.34,24.52]:
            rail((side*x,22.51),(side*x,24.78),DECK)
        box('basalt',side*29.84,16.14,.65,12.22,5.72,.59)
        box('lavender',side*30.18,16.14,.038,12.2,5.89,.11)
        zone('05 Roof/'+tag+' stepped parapet')
        box('shell',side*19,22,22.02,2.48,11.02,1.76,bevel=.25)
        box('basalt',side*19,22.55,22.47,1.74,11.34,.94,bevel=.26)
        box('ice',side*19,23.437,22,.065,11.42,.151)
        box('basalt',side*19,20.45,19,2.86,12.78,.77)
        box('orchid',side*19,21.91,18.84,.11,12.87,.122)
        box('basalt',side*29.84,16.17,.68,12.02,11.02,1.73)
        box('ice',side*30.2,16.17,.064,12.04,11.42,.15)
        zone('21 Perimeter/Side returns')
        for z in [-19.32,-11.75,-4.18,3.39]:
            box('basalt',side*30.12,z,.54,1.34,-.64,13.47,True,bevel=.085)
            box('lavender',side*30.4,z,.08,.23,-.17,12.39)
            box('ice',side*30.286,z+.94,.094,.14,-.17,12.39)
    zone('23 Service elevation/Closed double doors')
    box('basalt',0,-22.77,16.2,.54,-.64,13.79,True)
    box('slate',0,-23.19,4.68,.48,-.64,4.02,True)
    box('warm',0,-23.46,1.02,.16,3.58,.26)
    for sign in [-1,1]:
        box('reveal',sign*1.015,-23.46,2,.114,-.64,3.63)
        box('lavender',sign*2.11,-23.47,.093,.13,-.64,3.74)
        box('champagne',sign*.21,-23.56,.065,.14,.64,.57)
        for x,z in [(3.4,-23.13),(13.52,-22.64),(25.03,-22.64)]:
            box('basalt',sign*x,z,.56,.32,1.73,1.16)
            box('warm',sign*x,z-.18,.42,.115,1.98,.65)
    box('lavender',0,-23.47,4.32,.13,3.08,.09)
    zone('23 Service elevation/Rear signage')
    box('shell',0,-23.06,15.47,.19,5.42,7.41)
    word('CLUB',23.36,10.43,.98,1.25,'lavender')
    word('NOVA',23.36,7.06,2.26,2.49,'orchid')
    for y in [5.57,5.94]:box('orchid',0,-23.27,9.55,.14,y,.136)
    for side,tag in [(-1,'Left'),(1,'Right')]:
        zone('23 Service elevation/'+tag+' service bay')
        for x in (8.14,15.53,27.96):
            box('basalt',side*x,-22.79,1.41,.82,-.64,13.52,True,bevel=.096)
            for dx,mat in [(-.38,'lavender'),(.29,'ice')]:
                box(mat,side*(x+dx),-23.23,.164,.117,-.13,12.2)
        box('basalt',side*18.94,-22.79,21.73,.87,11.18,1.3)
        box('lavender',side*18.94,-23.25,21.67,.086,11.37,.14)
        box('slate',side*11.6,-22.58,3.91,.33,5.51,5.84)
        box('reveal',side*10.74,-22.65,2.82,.41,.74,3.98,True)
        for j in range(11):
            box('slate',side*10.74,-22.9,2.63,.15,.98+j*.329,.104)
        for j in range(3):
            x=side*(5.2+j*2.51)
            h=[1.51,1.24,1.98][j]
            box('shell',x,-24.31,2.14,1.21,-.64,h,True,bevel=.096)
            box('slate',x,-24.31,2.18,1.24,h-.64,.085,bevel=.096)
            box('reveal',x,-24.94,1.82,.08,-.38,h-.53)
            for k in range(4):
                box('slate',x,-24.998,1.72,.071,-.27+k*(h-.67)/4,.046)
        for x in [3.4,12.36,27.75]:
            box('basalt',side*x,-27.91,.37,.37,-.64,.88,True,bevel=.052)
            box('warm',side*x,-27.91,.34,.34,.24,.33,bevel=.04)
        box('basalt',side*21.28,-25.52,14.83,1.43,-.64,.52,True,bevel=.15)
        box('hedge',side*21.28,-25.52,14.65,1.25,-.12,.61,bevel=.13)
        zone('24 Rear loggias/'+tag+' windows')
        # The service elevation is solid behind the stage. The upper bays open
        # above the lounge and restroom wings, with a passage onto each return.
        for j in range(4):
            x=side*(17.875+j*3.09)
            if j!=1:box('glass',x,-22.25,3.09,.077,6.3,4.94,True)
            box('basalt',x-side*1.545,-22.26,.16,.31,6.3,4.94,True)
        box('basalt',side*22.51,-22.26,12.38,.31,9.94,.113)
        for j in range(5):
            z=-20.48+3.04*j
            box('glass',side*29.73,z,.083,3.04,6.3,4.73,True)
            box('basalt',side*29.74,z+1.52,.31,.143,6.3,4.73,True)
        box('basalt',side*29.73,-14.4,.25,15.2,9.94,.13)
        zone('24 Rear loggias/'+tag+' wraparound terrace')
        box('slate',side*24.29,-23.65,15.98,2.3,5.87,.43)
        box('slate',side*31.14,-14.13,2.28,16.74,5.87,.43)
        box('orchid',side*24.29,-24.83,15.98,.09,5.97,.131)
        box('orchid',side*32.31,-15.27,.09,18.96,5.97,.131)
        rail((side*16.4,-22.5),(side*16.4,-24.68),DECK)
        rail((side*16.4,-24.68),(side*32.16,-24.68),DECK)
        rail((side*32.16,-24.68),(side*32.16,-5.86),DECK)
        rail((side*32.16,-5.86),(side*29.9,-5.86),DECK)
        zone('05 Roof/'+tag+' loggia overhang')
        box('basalt',side*30.71,-14.21,2.42,17.65,11.02,.82)
        box('ice',side*31.947,-14.21,.085,17.65,11.27,.142)
        box('lavender',side*30.71,-23.075,2.42,.079,11.37,.14)
    zone('23 Service elevation/Rear paving')
    box('floor',0,-25.66,64.67,6.32,-.87,.224)

def shell():
    zone('01 Foundations/Ground slab')
    box('floor',0,0,60,45,-.64,.64)
    zone('02 Envelope/Rear wall')
    box('shell',0,-22.25,60,.5,0,6.3,True)
    box('shell',0,-22.25,32.66,.5,6.3,6.17,True)
    box('shell',0,-22.25,60,.5,11.19,1.28)
    for sign in [-1,1]:box('shell',sign*29.34,-22.25,1.32,.5,6.3,4.89,True)
    for side in [-1,1]:
        s='Left' if side<0 else 'Right'
        zone('02 Envelope/'+s+' wall')
        box('shell',side*29.75,-5.78,.5,32.44,0,6.30,True)
        box('shell',side*29.75,1.82,.5,17.24,6.30,6.07,True)
        box('shell',side*29.75,-14.4,.5,15.2,11.02,1.35)
        # Structural bays at both levels, generously spaced for future finishes.
        for j in range(5):
            z=-19.5+j*6.5
            box('slate',side*29.38,z,.22,3.65,.3,5.35,bevel=.07)
            if z> -5:box('slate',side*29.38,z,.22,3.65,6.6,4.3,bevel=.07)
    facade()
    zone('04 Columns/Lower colonnade')
    for sign in [-1,1]:
        for x,z in [(12.95,9.25),(18.1,6.9),(18.1,-4.65),(14.44,-10.1),
                    (14.44,-18.75),(22.6,12.15),(7.7,18.35)]:
            x*=sign
            box('basalt',x,z,1,1,0,5.95,True,bevel=.19)
            box('slate',x,z,1.27,1.27,0,.34,bevel=.23)
            box('champagne',x,z,1.08,1.08,.34,.085,bevel=.17)
            box('plum',x,z,1.38,1.38,5.37,.59,bevel=.24)
            box('champagne',x,z,1.43,1.43,5.34,.07,bevel=.24)
    zone('05 Roof/Central ceiling')
    # Stepped roof plates around the tall clear span. Keep the drum below 15 m.
    box('basalt',0,-21.8,27,.93,12.47,1.38)
    box('basalt',0,-7.33,27,29.66,13.83,.23)
    # Close the clerestory along the three changes in ceiling height.
    for sign in [-1,1]:
        box('shell',sign*13.52,-7.33,.31,29.66,11.02,2.88)
    box('shell',0,7.46,27,.24,12.53,1.42)
    box('shell',0,21.74,27,.53,11.02,1.84)
    box('shell',0,10.26,27,5.52,12.53,.33)
    box('shell',0,17.25,27,8.50,11.02,1.84)
    box('shell',0,12.95,27,.29,11.02,1.67)
    for z in [-21,-14,-7,0,7]:
        box('reveal',0,z,27,.48,13.53,.30)
    zone('05 Roof/Stepped perimeter')
    for sign in [-1,1]:
        box('shell',sign*21.5,-.22,16,44.56,11.02,1.16)
        box('basalt',sign*21.82,-.32,16.5,43.84,12.18,.28)
        box('slate',sign*21.19,-.4,13.3,42.1,12.46,.26)
        box('shell',sign*21.19,-.4,12.1,40.9,12.72,.16)
        for offset in [15.38,26.99]:
            box('basalt',sign*offset,-.4,.38,40.9,12.88,.27)
        box('lavender',sign*27.87,-.4,.20,42.1,12.7,.086)
        box('ice',sign*29.64,-3.84,.22,35.2,12.46,.089)
        box('basalt',sign*29.75,-6.21,.52,32.15,11.3,.96)
        box('orchid',sign*29.93,-6.21,.21,32,11.42,.12)
        for z in [-20.58,19.81]:
            box('basalt',sign*21.19,z,11.96,.43,12.88,.27)
            box('orchid',sign*21.19,z+.23,11.91,.13,12.95,.14)
        box('basalt',sign*13.36,12,3.2,17.25,12.86,.51)
        box('lavender',sign*14.86,12,.17,17.27,13.37,.073)
        box('orchid',sign*13.45,20.64,3.07,.12,13.09,.144)
        box('slate',sign*13.43,-8.24,.42,27.52,13.86,.34)
        box('champagne',sign*13.12,-8.24,.11,27.52,14.06,.036)
    box('slate',0,-22,27.32,.46,13.86,.34)
    box('shell',0,4.14,26.44,6.81,14.06,.034)
    zone('05 Roof/Circular crown')
    drum('basalt',0,15.11,10.87,12.81,.89,n=96)
    drum('orchid',0,15.11,10.92,13.49,.13,n=96)
    drum('shell',0,15.11,10.51,13.7,.08,n=96)
    drum('basalt',0,15.11,8.17,13.78,.568,n=96)
    drum('lavender',0,15.11,8.22,14.11,.15,n=96)
    arc('plum',0,15.11,7.89,.22,14.345,.015,n=96)

def gallery():
    # 60*45 - 27.4*30 - 2*3.25*12 = 1,800 m² gross mezzanine.
    zone('06 Mezzanine/Rear gallery')
    box('deck',0,14.99,59.81,14.98,5.9,.4)
    box('basalt',0,7.46,27.4,.14,5.88,.42)
    box('champagne',0,7.37,27.4,.06,5.94,.09)
    rail((-13.7,7.56),(13.7,7.56),DECK)
    for sign,side in [(-1,'Left'),(1,'Right')]:
        zone('06 Mezzanine/'+side+' gallery')
        box('deck',sign*21.8,-13.46,16.2,17.92,5.9,.4)
        box('deck',sign*23.425,1.5,12.95,12,5.9,.4)
        box('basalt',sign*13.7,-13.25,.15,17.5,5.88,.42)
        box('champagne',sign*13.61,-13.25,.05,17.5,5.94,.09)
        rail((sign*13.78,-22),(sign*13.78,-4.5),DECK)
        rail((sign*17.04,-4.5),(sign*17.04,7.5),DECK)
        rail((sign*13.78,7.5),(sign*17.04,7.5),DECK)
        zone('07 Grand stairs/'+side+' stair')
        x=sign*15.325
        for flight in range(2):
            z0=7.5-flight*6.6
            y0=3.15*flight
            for j in range(18):
                top=y0+(j+1)*.175
                z=z0-.3*j-.15
                box('tread',x,z,3.24,.3,top-.175,.175)
                box('warm',x,z+.152,3.11,.012,top-.065,.035)
            for offset in [-1.23,1.23]:
                beam('basalt',(x+offset,y0-.18,z0),(x+offset,y0+2.97,z0-5.4),.22,.32)
            for offset in [-1.545,1.545]:
                rail((x+offset,z0),(x+offset,z0-5.4),y0,y0+3.15,False)
        box('tread',x,1.5,3.24,1.2,2.9,.25)
        for offset in [-1.545,1.545]:
            rail((x+offset,2.1),(x+offset,.9),3.15,solid=False)
            # Keep the opening to the flight clear on both landings.
            obstacle(x+offset,1.5,.13,12,0,7.5)
        # Half landing and a low plinth under the lower run.
        box('shell',x,1.5,2.88,1.12,0,2.9,True)
        box('basalt',x,5.93,2.88,3.08,0,.16)

def word(text,z,y,h,spacing,mat):
    # Simple custom monoline lettering, actual mesh so it survives GLB export.
    strokes={
        'C':[[(.88,.85),(.72,1),(.21,1),(0,.79),(0,.21),(.21,0),(.72,0),(.88,.15)]],
        'L':[[(0,1),(0,0),(.88,0)]],
        'U':[[(0,1),(0,.2),(.2,0),(.68,0),(.88,.2),(.88,1)]],
        'B':[[(0,0),(0,1),(.69,1),(.85,.85),(.85,.66),(.68,.5),(0,.5)],[(.68,.5),(.88,.34),(.88,.16),(.7,0),(0,0)]],
        'N':[[(0,0),(0,1),(.88,0),(.88,1)]],
        'O':[[(.19,0),(0,.19),(0,.81),(.19,1),(.69,1),(.88,.81),(.88,.19),(.69,0),(.19,0)]],
        'V':[[(0,1),(.44,0),(.88,1)]],
        'A':[[(0,0),(.44,1),(.88,0)],[(.195,.39),(.685,.39)]],
    }
    for i,letter in enumerate(text):
        x0=(i-(len(text)-1)*.5)*spacing-h*.44
        for segment in strokes[letter]:
            for (a,b),(c,d) in zip(segment,segment[1:]):
                p,q=(x0+h*a,y+h*b,z),(x0+h*c,y+h*d,z)
                if a==c:
                    box(mat,p[0],z,.116*h,.12*h,min(p[1],q[1])-.037*h,abs(d-b)*h+.074*h)
                else:
                    r=.028/dist(p,q)*h
                    beam(mat,tuple(u+(u-v)*r for u,v in zip(p,q)),tuple(v+(v-u)*r for u,v in zip(p,q)),.12*h,.116*h)

def dance():
    zone('08 Dance floor/22 x 18')
    box('dance',0,-2.5,22,18,0,.037,bevel=1.1)
    for inset,mat in [(.24,'champagne'),(.44,'slate')]:
        for sign in [-1,1]:
            box(mat,sign*(11-inset),-2.5,.065,15.8,.037,.009)
            box(mat,0,-2.5+sign*(9-inset),19.8,.065,.037,.009)
            for sz in [-1,1]:
                beam(mat,(sign*(11-inset),.041,-2.5+sz*7.9),(sign*9.9,.041,-2.5+sz*(9-inset)),.065,.009)
    for rad,w,mat in [(8.1,.09,'slate'),(7.86,.14,'ice'),(7.34,.075,'plum'),
                      (5.95,.06,'slate'),(4.5,.135,'lavender'),(4.24,.05,'orchid'),(1.6,.055,'champagne')]:
        arc(mat,0,-2.5,rad,w,.037,.014,n=128)
    for j in range(32):
        t=2*pi*j/32
        box('slate',6.83*cos(t),-2.5+6.83*sin(t),.65 if j%4==0 else .3,.062,.037,.009,angle=t)
    zone('09 Stage/Platform and stairs')
    box('basalt',0,-18.3,18,7,0,1,bevel=.62)
    box('plum',0,-18.3,18.05,7.04,.63,.24,bevel=.62)
    box('warm',0,-18.3,18.08,7.06,.89,.042,bevel=.62)
    for j in range(6):
        box('slate',0,-12.7-(j+.5)*.35,11.8,.35,0,(j+1)/6)
        box('lavender',0,-12.7-j*.35,11.62,.025,(j+1)/6-.069,.032)
    zone('09 Stage/Screen and proscenium')
    box('reveal',0,-21.62,15.1,.56,1,8.71,True)
    box('screen',0,-21.28,14,.18,2,7.5,True)
    for w,h,z,band,mat in [(22.8,12.76,-21.07,.85,'plum'),(21,12.18,-20.85,.14,'orchid'),
                            (19.22,11.72,-20.45,.64,'basalt'),(17.03,11.04,-20.34,.19,'champagne')]:
        portal(0,z,1,w,h,band,.47,mat)
        for sign in [-1,1]:obstacle(sign*(w-band)/2,z,band,.47,0,4)
    for sign in [-1,1]:
        for j in range(3):
            x=sign*(10.25+j*.96)
            z=-18.9-j*.37
            y=9.8-1.35*j
            box('slate',x,z,.65,1.35,0,y,True,bevel=.11)
            box('lavender' if j%2 else 'ice',x,z+.69,.16,.045,.7,y-1.5)
        x=sign*7.57
        box('basalt',x,-17.42,1.54,1.25,1,4.8,True,bevel=.14)
        for j in range(3):
            box('reveal',x,-16.77,1.22,.075,1.22+j*1.5,1.32,bevel=.028)
        box('champagne',x,-17.42,1.55,1.26,5.8,.13,bevel=.15)
    zone('09 Stage/Wordmark')
    word('CLUB',-21.045,7.73,.63,1.27,'warm')
    word('NOVA',-21.01,4.44,2.25,2.68,'stone')
    zone('09 Stage/DJ block')
    box('basalt',0,-16.88,7.32,1.52,1,1.19,True,bevel=.48)
    box('lavender',0,-16.88,7.39,1.61,1.28,.11,bevel=.5)
    box('stone',0,-16.88,7.54,1.74,2.12,.14,bevel=.51)

def crown():
    zone('10 Ceiling study/Suspended rings')
    for i,(r,y,mat) in enumerate([(9.1,12.69,'lavender'),(6.95,11.87,'ice'),(4.8,11.06,'orchid')]):
        arc('basalt',0,-2.5,r,.72,y,.47,n=112)
        arc(mat,0,-2.5,r,.52,y-.085,.085,n=112)
        arc('champagne',0,-2.5,r+.37,.055,y+.08,.16,n=112)
        for j in range(8):
            a=pi*j/4+i*.22
            box('slate',r*cos(a),-2.5+r*sin(a),.07,.07,y+.47,13.86-y-.47)
    zone('10 Ceiling study/Pendant volume')
    drum('basalt',0,-2.5,.24,10.62,3.24)
    for j in range(3):
        r=2.59-j*.81
        y=10.51-j*.72
        drum('champagne',0,-2.5,r,y,.18,n=40)
        drum('warm',0,-2.5,r*.91,y-.68,.68,n=24)
        for i in range(24):
            a=i*pi/12
            box('stone',r*.946*cos(a),-2.5+r*.946*sin(a),.14,.12,y-.74,.74,angle=a)
def pod(x,z,y,angle,r=2.08):
    """Loose planning blocks for booth, back and table, facing toward the aisle."""
    # Leave space to stand behind the upper lounge tables. Together with
    # the eleven stools these booths retain all 63 club seat IDs.
    for offset in ([-36,36] if y==DECK else [-50,0,50]):
        a=radians(angle+offset)
        seats.append(['Booth',x+(r-.17)*cos(a),z+(r-.17)*sin(a),
                      DECK if y>=DECK else 0,.47+(y-DECK if y>=DECK else 0),pi/2-a])
    arc('plum',x,z,r,.92,y,.47,angle-74,148,16,True)
    arc('seat',x,z,r+.31,.29,y+.47,.62,angle-74,148,16)
    drum('basalt',x,z,.53,y,.44,True,n=16)
    drum('stone',x,z,.89,y+.44,.11,True,n=20)

def program():
    zone('11 Reception/Check in')
    for side in [-1,1]:
        box('plum',side*5.26,15,3.74,1.44,0,1.03,True,bevel=.4)
        box('stone',side*5.26,15,3.92,1.56,1.03,.11,bevel=.43)
        box('champagne',side*5.26,15,3.8,1.5,.22,.072,bevel=.41)
        box('champagne',side*3.17,15.14,.078,13.58,0,.013)
    zone('12 Amenities/Cloakroom')
    box('plum',-23.83,11.25,9.77,1.28,0,1.03,True,bevel=.25)
    box('stone',-23.83,11.25,9.92,1.43,1.03,.09,bevel=.28)
    pod(-23,17.6,0,90,2.1)
    zone('05 Roof/Window bay coves')
    for side in [-1,1]:
        for base in (0,DECK):
            for x in [12.2,22.68]:
                arc('warm',x*side,17.48,2.41,.14,base+(5.66 if not base else 4.51),.094,n=52)
    zone('12 Amenities/Restroom screening')
    box('slate',-17.5,-18.01,.24,8,0,5.9,True)
    box('slate',-23.46,-18.87,.18,6.25,0,5.9,True)
    for side in [-1,1]:
        x=-23.46+side*3
        box('slate',x+side*.98,-14.05,4,.22,0,5.9,True)
        box('plum',x-side*.93,-16.37,3.96,.21,0,3.4,True)
        box('champagne',x+side*.98,-13.925,3.67,.04,2.7,.1)
    zone('13 Bar/Curved counter')
    arc('basalt',-35,-3.75,12.12,1.08,0,1.08,-40,80,32,True)
    arc('champagne',-35,-3.75,12.12,1.11,.23,.11,-40,80,32)
    arc('stone',-35,-3.75,12.12,1.29,1.08,.115,-40,80,32)
    box('plum',-28.68,-3.75,1.46,15.75,0,4.55,True,bevel=.29)
    for i in range(4):
        box('warm',-27.87,-3.75,.16,15.02,1.04+.9*i,.082)
    zone('14 Ground lounge/Bar seating blocks')
    for j in range(11):
        a=radians(-34+j*6.8)
        x,z=-35+13.73*cos(a),-3.75+13.73*sin(a)
        seats.append(['Bar stool',x,z,0,.76,pi/2-a])
        drum('basalt',x,z,.19,0,.6,True,n=12)
        drum('seat',x,z,.38,.6,.16,True,n=16)
    zone('14 Ground lounge/Right lounge')
    for z in [-.74,6.78,15.24]:
        pod(25.66,z,0,0,2.32)
    pod(10.57,18.56,0,75,1.88)
    pod(-10.57,18.56,0,105,1.88)
    zone('15 VIP/Screen and service')
    for x,w in [(18.03,4.32),(26.4,6.12)]:
        box('rail',x,-8.94,w,.09,0,2.5,True)
        box('champagne',x,-8.94,w,.14,2.5,.08)
    box('plum',26.68,-11.52,4.59,1.28,0,1.08,True,bevel=.21)
    box('stone',26.68,-11.52,4.68,1.43,1.08,.1,bevel=.27)
    zone('15 VIP/Booth blocks')
    for x in [18.97,25.55]:pod(x,-17.81,0,270,2.29)
    for i,x in enumerate([-12.3,-4.1,4.1,12.3]):
        zone('16 Suites/Suite '+str(i+1))
        box('slate',x,18.55,8,6,DECK,.025)
        box('plum',x,21.09,7.91,.4,DECK,1.12,True)
        box('champagne',x,20.86,7.7,.07,DECK+.95,.095)
        for s in [-1,1]:
            box('rail',x+s*3.94,18.42,.09,5.78,DECK,2.72,True)
            box('champagne',x+s*3.94,18.42,.12,5.78,DECK+2.72,.08)
        pod(x,17.63,DECK+.025,90,2.14)
    zone('17 Upper lounge/Side seating')
    for side in [-1,1]:
        for z in [-16.33,-7.14,2.95,13.83]:
            pod(side*24.66,z,DECK,180 if side<0 else 0,2.4)
        for z in [-11.75,-2.04,8.42,18.42]:
            box('basalt',side*23.75,z,1,1,DECK,4.72,True,bevel=.18)
            box('champagne',side*23.75,z,1.13,1.13,DECK+3.96,.14,bevel=.19)

def export():
    # One mesh per editable component, one indexed primitive per material.
    data=bytearray()
    nodes=[{'name':'Club Nova','children':[]}]
    doc={'asset':{'version':'2.0','generator':'Intropia / Club Nova blockout'},
         'scene':0,'scenes':[{'nodes':[0]}],'nodes':nodes,'meshes':[],
         'bufferViews':[],'accessors':[],'materials':[]}
    for name,hx in palette.items():
        rgb=[round((int(hx[i:i+2],16)/255.)**2.2,5) for i in (0,2,4)]
        mat={'name':name,'pbrMetallicRoughness':{'baseColorFactor':rgb+[.42 if name=='glass' else (.20 if name=='rail' else 1.)],
             'metallicFactor':.32 if name=='champagne' else 0.,'roughnessFactor':.68}}
        if name in ('glass','rail'):mat.update(alphaMode='BLEND',doubleSided=True)
        if name in glow:mat['emissiveFactor']=[v*glow[name] for v in rgb]
        doc['materials'].append(mat)

    def accessor(nums,typ,bounds=False):
        n={'VEC2':2,'VEC3':3,'SCALAR':1}[typ]
        assert len(nums)%n==0
        if n==1:assert max(nums)<65536
        raw=struct.pack('<'+str(len(nums))+('H' if n==1 else 'f'),*nums)
        view={'buffer':0,'byteOffset':len(data),'byteLength':len(raw),'target':34963 if n==1 else 34962}
        record={'bufferView':len(doc['bufferViews']),'componentType':5123 if n==1 else 5126,
                'count':len(nums)//n,'type':typ}
        doc['bufferViews'].append(view)
        data.extend(raw)
        data.extend(bytes(-len(data)%4))
        if bounds:
            vals=struct.unpack('<'+str(len(nums))+'f',raw)
            for key,op in [('min',min),('max',max)]:
                record[key]=[op(vals[i::n]) for i in range(n)]
        doc['accessors'].append(record)
        return len(doc['accessors'])-1

    parents={}
    tri=0
    for path,group_data in sorted(parts.items()):
        label,part=path.split('/')
        if label not in parents:
            parents[label]=len(nodes)
            nodes[0]['children'].append(len(nodes))
            nodes.append({'name':label,'children':[]})
        nodes[parents[label]]['children'].append(len(nodes))
        nodes.append({'name':part,'mesh':len(doc['meshes'])})
        mesh={'name':part,'primitives':[]}
        for mat,(pos,nor,uv,idx) in group_data.items():
            assert len(pos)==len(nor) and len(idx)%3==0 and max(idx)<len(pos)//3
            tri+=len(idx)//3
            mesh['primitives'].append({'material':list(palette).index(mat),
               'attributes':{'POSITION':accessor(pos,'VEC3',True),'NORMAL':accessor(nor,'VEC3'),
               'TEXCOORD_0':accessor(uv,'VEC2')},'indices':accessor(idx,'SCALAR')})
        doc['meshes'].append(mesh)
    doc['buffers']=[{'byteLength':len(data)}]
    meta=json.dumps(doc,separators=(',',':')).encode()
    meta+=b' '*(-len(meta)%4)
    binary=struct.pack('<4sIII4s',b'glTF',2,28+len(meta)+len(data),len(meta),b'JSON')+meta
    binary+=struct.pack('<I4s',len(data),b'BIN\0')+data
    # Keep stools before booths so the first slot is always at the bar.
    seats.sort(key=lambda row:row[0])
    assert len(seats)==63
    rows=[[name,*(round(t,5) for t in values)] for name,*values in seats]
    (OUT/'seats.json').write_text('[\n'+',\n'.join(json.dumps(row) for row in rows)+'\n]\n',encoding='utf8')
    (OUT/'ClubNova.glb').write_bytes(binary)
    (OUT/'blockout.json').write_text('[\n'+',\n'.join(json.dumps(row) for row in blocks)+'\n]\n',encoding='utf8')
    print(len(parents),'groups,',len(parts),'meshes,',tri,'triangles,',len(blocks),'obstacles,',len(binary),'bytes')

if __name__=='__main__':
    OUT.mkdir(parents=True,exist_ok=True)
    shell()
    gallery()
    dance()
    crown()
    program()
    export()
