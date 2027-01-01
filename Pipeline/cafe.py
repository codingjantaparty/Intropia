"""Build Intropia's café, with its textures, shared chairs, seat and collision data.
Run python Pipeline/cafe.py on Windows with Pillow and numpy. Metres, Y up, +Z front.
"""
from collections import defaultdict
from math import cos, sin, pi, hypot, atan2, sqrt, exp
from pathlib import Path
from random import Random
import io
import json
import struct
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

OUT = Path(__file__).resolve().parents[1]/'Game/island/cafe'
FONTS = Path(os.getenv('WINDIR', 'C:/Windows'))/'Fonts'
rng = Random(781)
tau = 2*pi
F = .32                 # Interior finish above street
P = .035                # Patio finish
parts = defaultdict(lambda: defaultdict(lambda: [[], [], [], [], []]))
obstacles, seats, beds, lamps, instances, shadows = [], [], [], [], [], []
textures = {}
group = 'Shell'
palette = dict(
    milk='fff0d8', plaster='f7ebd8', bone='ebd5b9', sand='d1b597', linen='efe0c7',
    latte='d6aa84', leather='b47754', toast='c99569', oak='e8ac73', walnut='aa6a42',
    darkwood='76442b', edge='40302a', iron='312d2e', black='211e20', brass='d69c56',
    slate='53494a', steel='87858a', porcelain='fff8ef', tea='522a1d', soil='463526',
    brasslight='ffd998', light='ffdfaa', glow='fff2c8', glass='9acbce', clear='d9f2f5',
    fern='417539', pine='235235', olive='709437', lime='99b949', sage='689663',
    petal='f29e9e', rose='e2647a', iris='bd91da', honey='f8bc52', white='ffffff')
wood = ('toast','oak','walnut','darkwood')
emission = {'light':1.,'glow':1.,'brasslight':.8}
surface_map = {'Sign':'Sign','Menu':'Menu','Board':'Board','Paper':'Paper',
               'Oak':'Oak','Render':'Render','Limestone':'Limestone',
               'Inside':'Inside','Outside':'Outside','Pool':'Pool','Halo':'Halo'}

def surface(col):
    if col in wood:return 'Oak'
    if col in ('plaster','milk'):return 'Render'
    if col in emission:return 'Light'
    if col in ('glass','clear') or col in surface_map:return col
    return 'Solid'

def face(col, *points, uv=None, shade=1., vertical=False):
    a,b,c = points[:3]
    u,v = [[k-l for k,l in zip(q,a)] for q in (b,c)]
    n = [u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0]]
    mag = hypot(*n)
    assert mag > 1e-10,(group, points)
    n = [a/mag for a in n]
    axes = [(2,1),(0,2),(0,1)][max(range(3),key=lambda i:abs(n[i]))]
    if vertical:axes=axes[::-1]
    pos,nor,tex,colors,indices=parts[group][surface(col)]
    k=len(pos)//3
    for i in range(2,len(points)):indices.extend((k,k+i-1,k+i))
    hx=palette.get(col,'ffffff')
    rgb=[(int(hx[i:i+2],16)/255.)**2.2 for i in (0,2,4)]
    for i,p in enumerate(points):
        pos.extend(p)
        nor.extend(n)
        if uv is not None:tex.extend(uv[i])
        else:tex.extend((p[axes[0]]*.48,p[axes[1]]*1.4))
        factor=shade[i] if isinstance(shade,list) else shade
        colors.extend(max(0,min(255,round(c*factor*255))) for c in rgb)
        colors.append(255)

def block(x,z,w,d,top,a=0):
    obstacles.append([x,z,w,d,top,a])

def prism(col,poly,y,h,vertical=False):
    bot=[(x,y,z) for x,z in poly]
    top=[(x,y+h,z) for x,z in poly]
    face(col,*bot)
    face(col,*reversed(top))
    for i in range(len(poly)):
        face(col,bot[i-1],top[i-1],top[i],bot[i],vertical=vertical,
             shade=[.71,1,1,.71] if h>1. else 1.)

def box(col,x,z,w,d,y,h,solid=False,a=0,b=0):
    u,v=w/2,d/2
    assert min(u,v,h)>0
    b=min(b,u*.98,v*.98)
    p=[(-u,-v),(u,-v),(u,v),(-u,v)]
    if b:p=[(-u+b,-v),(u-b,-v),(u,-v+b),(u,v-b),(u-b,v),(-u+b,v),(-u,v-b),(-u,-v+b)]
    cs,sn=cos(a),sin(a)
    prism(col,[(x+cs*i-sn*j,z+cs*j+sn*i) for i,j in p],y,h,h>max(w,d))
    if solid:block(x,z,w,d,h+y,a)

def ring(x,z,y,r,n):
    return [(x+r*cos(i*tau/n),y,z+r*sin(i*tau/n)) for i in range(n)]

def lathe(col,x,z,profiles,n=16):
    prev=None
    for height,r in profiles:
        cur=ring(x,z,height,r,n)
        if prev:
            for i in range(n):face(col,prev[i-1],cur[i-1],cur[i],prev[i])
        else:face(col,*cur)
        prev=cur
    face(col,*reversed(prev))

def cyl(col,x,z,r,y,h,n=16):
    lathe(col,x,z,[(y,r),(y+h,r)],n)

def strut(col,p,q,w,d=None):
    dx,dy,dz=[b-a for a,b in zip(p,q)]
    lng=hypot(dx,dy,dz)
    flat=hypot(dx,dz)
    if flat<1e-6:
        box(col,p[0],p[2],w,d or w,min(p[1],q[1]),lng)
        return
    side=(-dz/flat,0,dx/flat)
    up=(-dy*dx/(lng*flat),flat/lng,-dy*dz/(lng*flat))
    def end(m):
        return [tuple(m[i]+u*w*.5*side[i]+v*(d or w)*.5*up[i] for i in range(3))
                for u,v in [(-1,-1),(1,-1),(1,1),(-1,1)]]
    left,right=end(p),end(q)
    face(col,*left)
    face(col,*reversed(right))
    for i in range(4):face(col,left[i-1],right[i-1],right[i],left[i])

def panel(key,x,z,y,w,h,a=0):
    dx,dz=cos(a)*w/2,sin(a)*w/2
    face(key,(x-dx,y,z-dz),(x+dx,y,z+dz),(x+dx,y+h,z+dz),(x-dx,y+h,z-dz),
         uv=[(0,1),(1,1),(1,0),(0,0)])

def pave(key,x0,x1,z0,z1,y,reps=None):
    u,v=((x1-x0)/reps,(z1-z0)/reps) if reps else (1,1)
    face(key,(x0,y,z0),(x0,y,z1),(x1,y,z1),(x1,y,z0),uv=[(0,0),(0,v),(u,v),(u,0)])

def contact(x,z,r,depth=.46,rz=None,inside=None):
    if inside is None:inside=abs(x)<12 and abs(z)<9
    shadows.append((inside,x,z,r,rz or r,depth))

def font(name,size):
    return ImageFont.truetype(str(FONTS/(name+'.ttf')),size)

def fit(draw,rect,text,name,col):
    x,y,w,h=rect
    f=font(name,160)
    l,t,r,b=draw.textbbox((0,0),text,font=f)
    f=font(name,int(160*min(w/(r-l),h/(b-t))))
    l,t,r,b=draw.textbbox((0,0),text,font=f)
    draw.text((x+(w-r-l)/2,y+(h-b-t)/2),text,font=f,fill=col)

def logo(d,x,y,s,ink):
    def stroke(points,width=6):
        d.line([(x+i*s,y+j*s) for i,j in points],fill=ink,width=max(1,int(width*s)),joint='curve')
    def arc(rect,start,end,width=6):
        a,b,c,e=rect
        d.arc((x+a*s,y+b*s,x+c*s,y+e*s),start,end,fill=ink,width=max(1,int(width*s)))
    arc((6,20,158,165),0,180)
    arc((9,81,155,102),0,360,5)
    arc((136,94,192,139),250,117)
    arc((-3,134,170,182),10,168,5)
    for i,h in [(47,30),(76,9),(104,24)]:
        stroke([(i+5*sin(6.5*j/40),h+(70-h)*j/40) for j in range(41)],5)

def bake_maps():
    noise=np.random.default_rng(276)
    def grain(w,h):
        x,y=np.meshgrid(np.linspace(0,1,w),np.linspace(0,1,h))
        t=160*y+1.25*np.sin(x*7+y*12)+.32*np.sin(x*19-y*26)
        return 228+9*np.sin(t)+6*np.sin(t*2.4)+5*np.sin(t*8.)+noise.normal(0,4,x.shape)
    def image(a):
        return Image.fromarray(np.clip(a,0,255).astype(np.uint8)).convert('RGB')
    textures['Oak']=image(grain(512,256))
    textures['Render']=image(noise.normal(245,5,(128,128)))
    u,v=np.meshgrid(np.linspace(-1,1,128),np.linspace(-1,1,128))
    textures['Halo']=image((np.maximum(0,1-u*u-v*v)**3)[:,:,None]*[255,157,65])
    # Warm reflected light on both sides of the wall fixtures.
    u,v=np.meshgrid(np.linspace(-1,1,128),np.linspace(-1,1,256))
    shape=np.exp(-5*(u/(.23+.92*abs(v)))**2)*(1-abs(v))**1.8
    textures['Pool']=image(shape[:,:,None]*[255,142,48])
    # Sign artwork and a matching emission map, including the amber spill on the timber.
    mask=Image.new('L',(2048,384))
    d=ImageDraw.Draw(mask)
    fit(d,(380,16,1030,350),'Caf\u00e9','BRUSHSCI',255)
    logo(d,1410,57,1.4,255)
    light=np.array(mask,dtype=float)
    halo=np.array(mask.filter(ImageFilter.GaussianBlur(11)),dtype=float)+.65*np.array(mask.filter(ImageFilter.GaussianBlur(38)),dtype=float)
    timber=grain(2048,384)
    timber[::48]*=.55
    timber[1::48]*=.73
    timber[2::48]*=1.18
    textures['Sign']=image(timber[:,:,None]*[.68,.396,.232]+light[:,:,None]*[.5,.5,.5])
    textures['Script']=image(light[:,:,None]*[1.,.89,.63]+halo[:,:,None]*[.92,.46,.105])
    menu=Image.new('RGB',(768,330),'#352b28')
    d=ImageDraw.Draw(menu)
    fit(d,(35,19,388,51),'Coffee','georgiai','#ffd6a4')
    for j,(drink,price) in enumerate([('Espresso','2.50'),('Cappuccino','3.20'),('Flat white','3.50'),('Caf\u00e9 latte','3.50'),('Cold brew','3.80')]):
        d.text((40,85+44*j),drink,font=font('georgia',28),fill='#fff2d7')
        d.text((361,85+44*j),price,font=font('georgia',27),fill='#ffdda5')
    logo(d,483,52,1.16,'#ffe6bd')
    textures['Menu']=menu
    board=Image.new('RGB',(384,548),'#313033')
    d=ImageDraw.Draw(board)
    for j,word in enumerate(['Good','Vibes','Only']):
        fit(d,(35,40+j*126,314,111),word,'segoesc','#fff5e1')
    d.line([(192,501),(148,458),(145,439),(163,427),(180,430),(192,443),(210,426),(229,427),(241,443),(237,460),(192,501)],fill='#ffd9be',width=6)
    textures['Board']=board
    art=Image.new('RGB',(256,344),'#f8eed8')
    d=ImageDraw.Draw(art)
    d.ellipse((86,52,215,181),fill='#ecd1aa')
    for i in range(4):
        y=220-i*38
        for s in [-1,1]:
            x=130+i*6
            d.polygon([(x,y+6),(x+s*42,y-3),(x+s*(95-7*i),y-54),(x+s*31,y-38)],fill=['#4f622f','#8c9547','#63773d'][i%3])
    d.line([(112,305),(132,193),(155,70)],fill='#4a6438',width=4)
    textures['Paper']=art
    for key,inside in [('Inside',True),('Outside',False),('Limestone',False)]:
        if key=='Limestone':
            w,h,n,m=256,256,4,5
            x0,x1,z0,z1=0,4,0,4
        elif inside:
            w,h,n,m=1024,768,24,18
            x0,x1,z0,z1=-12,12,-9,9
        else:
            w,h,n,m=1536,1280,32,32
            x0,x1,z0,z1=-20,20,-13,19
        x=np.arange(w)[None,:]/w
        z=np.arange(h)[:,None]/h
        tx=x*n+.5*(np.floor(z*m)%2) if not inside else x*n
        ty=z*m
        tile=noise.uniform(.916,1.025,(m,n))[np.floor(ty).astype(int),np.floor(tx).astype(int)%n]
        gap=np.minimum(abs(tx-np.round(tx)),abs(ty-np.round(ty)))
        field=tile*(1-.32*np.exp(-gap*gap*3300))+noise.normal(0,.012,(h,w))
        field+=.012*np.sin(60*x+20*z)*np.sin(86*z+39*x)
        if key!='Limestone':
            xx=x*(x1-x0)+x0
            zz=z*(z1-z0)+z0
            if inside:field*=1-.35*np.exp(-np.minimum(12-abs(xx),9-abs(zz))*1.65)
            else:field*=1-.42*np.exp(-np.maximum(0,np.maximum(abs(xx)-12,abs(zz)-9))*1.25)
            for indoor,cx,cz,rx,rz,dark in shadows:
                if indoor!=inside:continue
                xs=slice(max(0,int((cx-2*rx-x0)*w/(x1-x0))),max(0,int((cx+2*rx-x0)*w/(x1-x0))+1))
                zs=slice(max(0,int((cz-2*rz-z0)*h/(z1-z0))),max(0,int((cz+2*rz-z0)*h/(z1-z0))+1))
                field[zs,xs]*=1-dark*np.exp(-2*((xx[:,xs]-cx)/rx)**2-2*((zz[zs]-cz)/rz)**2)
        textures[key]=image(field[:,:,None]*([235,211,180] if inside else [212,200,185] if key=='Outside' else [190,183,171]))

def windows(x,z,w,n,a=0,door=False):
    def piece(col,u,width,depth,y,h):
        box(col,x+u*cos(a),z+u*sin(a),width,depth,y,h,a=a)
    low=F if door else F+.09
    high=3.55 if not door else 3.36
    if not door:piece('bone',0,w,.29,F,.09)
    piece('glass',0,w-.06,.016,low+.04,high-low-.08)
    for j in range(n+1):piece('iron',j*w/n-w/2,.074,.125,low,high-low)
    for y in [low,high-.075]:piece('iron',0,w,.148,y,.075)
    if not door:piece('iron',0,w,.11,2.97,.052)
    block(x,z,w,.14,high,a)

def sconce(x,z,a):
    box('iron',x,z,.21,.18,1.98,.68,a=a,b=.026)
    for y in [1.949,2.66]:
        box('light',x,z,.17,.16,y,.032,a=a)
    box('light',x-.091*sin(a),z+.091*cos(a),.079,.014,2.065,.51,a=a)
    panel('Pool',x-.104*sin(a),z+.104*cos(a),.83,1.69,2.99,a)

def shell():
    global group
    group='Stonework'
    pave('Outside',-20,20,-13,19,P)
    for s in [-1,1]:
        box('sand',s*19.95,3,.105,32,0,.055)
        box('bone',s*11.15,18.91,17.7,.16,0,.053)
    box('bone',0,-12.93,40,.14,0,.052)
    box('sand',0,0,24,18,0,F-.005)
    pave('Inside',-12,12,-9,9,F)
    # Broad shallow treads and a flanking side ramp to the same landing.
    box('bone',0,9.37,7.4,.74,P,F-P)
    box('milk',0,10.02,7.4,.56,P,.143)
    for z,y in [(9.74,.29),(10.3,.15)]:
        box('brasslight',0,z,7.25,.012,y,.017)
    face('bone',(3.7,F,9),(3.7,F,10.3),(7.25,P,10.3),(7.25,P,9))
    face('sand',(3.7,P,10.3),(7.25,P,10.3),(3.7,F,10.3))
    for i in range(1,9):
        box('sand',3.7+i*.37,9.65,.022,1.24,F-.285*i*.37/3.55,.003)
    group='Facade'
    for l,r in [(-12,-7),(-7,-6.5),(-4.36,-3.32),(3.32,4.36),(7.05,7.87),(11.62,12)]:
        box('plaster',(l+r)/2,8.81,r-l,.38,F,3.76,True)
    windows(-5.43,8.82,2.14,1)
    windows(5.705,8.82,2.69,2)
    windows(9.745,8.82,3.75,3)
    for s in [-1,1]:
        # Open inward to keep the accessible side landing clear.
        a=s*1.42
        x=s*3.29-s*1.47*cos(a)
        z=8.86-s*1.47*sin(a)
        windows(x,z,2.94,1,a,True)
        box('brass',x-s*1.17*cos(a)-s*.105,z-s*1.17*sin(a),.052,.065,1.19,.76,a=a)
        box('iron',s*3.32,8.78,.12,.26,F,3.23,True)
        sconce(s*3.85,9.08,0)
    box('iron',0,8.82,6.7,.21,3.37,.16)
    box('milk',0,8.80,24,.41,3.55,.53)
    for j in range(26):
        box(['toast','walnut','walnut','toast','walnut'][j%5],-11.9+j*.19,9.115,.123,.255,F,3.51,b=.018)
    sconce(-9.64,9.32,0)
    sconce(7.48,9.08,0)
    for s in [-1,1]:
        for l,r in [(-9,-5.7),(-.85,.85),(6.75,7.73),(8.62,9.)]:
            box('plaster',s*11.81,(l+r)/2,.38,r-l,F,3.76,True)
        box('milk',s*11.81,0,.38,18,3.55,.53)
        for l,r,n in [(-5.7,-.85,3),(.85,6.75,4),(7.73,8.62,1)]:
            windows(s*11.82,(l+r)/2,r-l,n,pi/2)
        for z in [-7.8,0,7.23]:sconce(s*12.08,z,-s*pi/2)
        for j in range(12):box(wood[j%3],s*12.06,-8.84+j*.18,.17,.115,F,3.53)
        for z in [-6.72,0,7.2]:
            box('walnut',s*11.57,z,.082,.88,1.52,1.18)
            panel('Paper',s*11.52,z,1.572,.78,1.08,s*pi/2)
        windows(s*8.64,-8.84,4.64,3)
        box('plaster',s*11.305,-8.82,.69,.36,F,3.76,True)
        box('plaster',s*6.02,-8.82,.6,.36,F,3.76,True)
        sconce(s*6.05,-9.08,pi)
    box('plaster',0,-8.81,11.44,.38,F,3.76,True)
    box('milk',0,-8.81,24,.38,3.55,.53)
    for j in range(18):box(wood[j%3],-5.41+j*.21,-9.09,.14,.2,F,3.54)
    box('iron',3.55,-9.03,1.5,.1,F,2.68)
    box('walnut',3.55,-9.10,1.38,.06,F,2.58)
    box('brass',3.01,-9.16,.04,.08,1.32,.44)
    sconce(2.25,-9.08,pi)
    sconce(-1.08,-9.08,pi)
    group='Roof'
    box('milk',0,0,26.6,20.6,3.89,.29,b=.16)
    box('iron',0,0,26.72,20.72,4.18,.18,b=.16)
    for s in [-1,1]:
        box('slate',13.24*s,0,.14,20.4,4.36,.14)
        box('slate',0,10.25*s,26.6,.13,4.36,.14)
    box('plaster',0,1.66,12.8,16.6,4.36,.72)
    box('slate',0,1.66,13.04,16.82,5.08,.12)
    box('slate',0,1.66,12.56,16.34,5.2,.008)
    for s in [-1,1]:
        box('iron',s*6.393,1.66,.166,16.67,5.2,.095)
        box('iron',0,1.66+s*8.318,12.96,.161,5.2,.096)
    for x in [-3.2,0,3.2]:box('iron',x,1.66,.031,16.29,5.208,.016)
    box('iron',0,.12,9.44,2.43,5.218,.068,b=.042)
    for j in range(7):box('steel',1.34*(j-3),.12,1.273,2.24,5.286,.019)
    box('walnut',0,0,19.8,14.6,3.814,.075)
    box('milk',0,0,18.65,13.45,3.79,.036)
    for s in [-1,1]:
        box('light',0,s*6.77,18.8,.075,3.785,.04)
        box('light',s*9.37,0,.075,13.47,3.785,.04)
    for x in range(-12,13,2):
        for z in [-9.72,9.68]:cyl('light',x,z,.081,3.872,.021,10)
    for x in [-12.63,12.63]:
        for z in range(-8,9,2):cyl('light',x,z,.079,3.872,.024,10)
    for x in [-8,-4,0,4,8]:
        for z in [-5.5,-1.75,1.75,5.5]:cyl('light',x,z,.068,3.771,.021,10)
    group='Marquee'
    box('darkwood',0,10.35,10.86,.54,3.42,1.74,b=.05)
    panel('Sign',0,10.629,3.45,10.79,1.675)
    for y in [3.428,5.109]:box('brass',0,10.63,10.83,.046,y,.043)
    for x in [-5.39,5.39]:box('brass',x,10.633,.045,.04,3.43,1.72)
    box('light',0,10.46,10.5,.054,3.397,.025)
    box('darkwood',0,10.333,10.849,.31,3.363,.057)
    for x in [-4.12,-2,0,2,4.12]:cyl('glow',x,10.334,.066,3.354,.018,10)
    # Paired chalkboard legs, a rear support, and a small brass hinge.
    for s in [-1,1]:
        strut('walnut',(4.72+s*.454,P,11.74),(4.72+s*.454,1.44,11.47),.065)
        strut('walnut',(4.72+s*.454,P,11.14),(4.72+s*.454,1.44,11.47),.065)
    box('walnut',4.72,11.545,.913,.093,.188,1.222,True)
    panel('Board',4.72,11.597,.248,.814,1.106)
    contact(4.72,11.55,.8,.48,.44)

def plant(x,z,y,s,potted=True):
    if potted:
        lathe('linen',x,z,[(y,.226*s),(y+.12*s,.28*s),(y+.49*s,.326*s),(y+.57*s,.317*s)],12)
        cyl('soil',x,z,.28*s,y+.568*s,.015*s,12)
        if s>.61:
            block(x,z,.62*s,.62*s,y+.95*s)
            contact(x,z,.67*s)
        y+=.57*s
    for j in range(11):
        a=j*2.4+.4
        cs,sn=cos(a),sin(a)
        h=(.62+.77*j/11)*s*rng.uniform(.82,1.06)
        w=(.75-.041*j)*s
        col=rng.choice(['fern','sage','lime','olive'])
        def pt(t,d):
            r=w*(.05+t*t*.55+.4*t)
            return (x+r*cs-sn*d*s,y+h*(1.35*t-.35*t**4)-abs(d)*s*.24,z+r*sn+cs*d*s)
        p=pt(0,0)
        for t,width in [(.42,.095),(.77,.13),(1,.005)]:
            q=pt(t,0)
            for side in [-1,1]:
                e=pt(t,side*width)
                if t==.42:face(col,p,q,e,shade=[.32,.82,.7])
                else:face(col,p,q,e,old[side],shade=[.72,1.,.85,.67])
                if side<0:edge=e
            old={-1:edge,1:e}
            p=q

def vines(x,z,width,y):
    for j in range(int(width*6.5)):
        xx=x+rng.uniform(-width*.5,width*.5)
        h=rng.choice([.48,.72,.98,1.22])*rng.uniform(.75,1.18)
        for i in range(int(h/.093)):
            a=xx+.12*sin(i*.47+j)
            b=y-.089*i
            c=z+rng.uniform(.0,.115)
            side=1 if i%2 else -1
            col=rng.choice(['sage','olive','fern','pine','lime'])
            w=rng.uniform(.07,.126)
            face(col,(a,b,c),(a+side*w*1.47,b-.012,c+.025),(a+side*w,b-.235,c+.047),(a-side*w*.35,b-.111,c+.03),shade=[.6,1.,.77,.82])

def pendant(x,z,y):
    cyl('iron',x,z,.016,y+.36,3.86-y-.36,8)
    cyl('brass',x,z,.065,y+.34,.117,10)
    lathe('iron',x,z,[(y,.36),(y+.128,.34),(y+.28,.245),(y+.364,.091)],18)
    cyl('brass',x,z,.362,y-.018,.019,18)
    cyl('light',x,z,.33,y-.029,.014,18)
    cyl('glow',x,z,.079,y-.083,.066,12)

def counter():
    global group
    group='Bar'
    box('darkwood',0,-4.99,11.44,1.28,F,1.04,True,b=.11)
    contact(0,-4.99,7,.62,1.65)
    for j in range(102):box(['walnut','walnut','toast','walnut'][j%4],-5.55+j*.11,-4.332,.078,.08,F+.094,.84)
    box('brasslight',0,-4.29,11.3,.047,F+.91,.041)
    box('linen',0,-4.96,11.68,1.53,F+.98,.117,b=.088)
    box('walnut',0,-8.14,11.27,.885,F,.963,True)
    box('bone',0,-8.14,11.41,.94,F+.963,.066)
    for i in range(11):
        box('toast',i-5,-7.666,.965,.044,F+.09,.811)
        box('brass',i-5,-7.627,.2,.03,F+.78,.036)
    for i in [-5.61,-3.26,-1.81,1.81,3.26,5.61]:
        box('walnut',i,-8.36,.085,.44,1.41,2.034)
    for y in [1.86,2.59,3.345]:
        box('oak',0,-8.31,11.33,.56,y,.066)
        box('brasslight',0,-8.12,11.21,.07,y-.032,.034)
    box('darkwood',0,-7.91,3.67,.11,1.82,1.68,b=.038)
    panel('Menu',0,-7.846,1.887,3.53,1.544)
    # Lit curved-front bakery cabinet with two levels of buns and cakes.
    box('walnut',-1.3,-4.87,3.52,1.14,1.423,.1,b=.036)
    box('clear',-1.3,-4.86,3.46,1.085,1.52,1.03)
    for i in [-3.04,.44]:
        for z in [-5.4,-4.32]:box('iron',i,z,.042,.041,1.49,1.11)
    for y in [1.524,2.024,2.54]:
        box('iron',-1.3,-4.865,3.51,1.13,y,.042)
        box('light',-1.3,-4.292,3.45,.02,y,.025)
    group='Bar details'
    for row in range(2):
        for k in range(8):
            x=-2.78+k*.42
            y=1.577+row*.5
            cyl('milk',x,-4.66,.19,y,.022,10)
            lathe(['toast','honey','darkwood'][k%3],x,-4.66,[(y+.023,.13),(y+.126,.161),(y+.187,.107)],10)
            cyl('rose' if k%2 else 'linen',x,-4.66,.067,y+.19,.04,9)
    # Espresso machine, steam wands, grinder and a stack of saucers.
    box('iron',2.59,-4.95,1.88,.84,1.422,.18,b=.045)
    box('steel',2.59,-5.21,1.83,.3,1.54,.78,b=.036)
    box('iron',2.59,-4.95,1.91,.81,2.04,.32,b=.085)
    for x in [1.87,2.59,3.31]:
        cyl('brass',x,-4.756,.108,1.935,.114,12)
        box('iron',x+.082,-4.61,.08,.292,1.927,.066)
        box('light',x,-4.54,.109,.016,2.186,.038)
        cyl('milk',x,-4.735,.097,1.61,.16,10)
    for x in [3.98,4.49]:
        cyl('iron',x,-5.02,.17,1.42,.57,12)
        lathe('tea',x,-5.02,[(1.99,.081),(2.26,.195),(2.36,.195)],12)
        cyl('brass',x,-5.02,.2,2.36,.036,12)
    for k in range(6):cyl('linen',1.07,-4.7,.18,1.42+.038*k,.028,14)
    for s in [-1,1]:
        for y in [1.415,1.927,2.657]:
            for j in range(9):
                x=s*(2.12+j*.39)
                if j==3:continue
                if j==5 or (j==0 and y>2):plant(x,-8.245,y,.31)
                else:
                    h=rng.uniform(.17,.346)
                    cyl(rng.choice(['porcelain','tea','bone','leather']),x,-8.23,.118,y,h,10)
                    cyl('brass',x,-8.23,.121,y+h,.024,10)
        plant(s*5.11,-4.95,1.42,.42)
        pendant(s*3.87,-4.4,2.69)
    for x in [-8.01,8.01]:plant(x,-7.92,F,1.31)

def chair_mesh():
    global group
    group='Armchair'
    # Reused by all movable chairs. The sitter looks along local -Z.
    for i in [-1,1]:
        for j in [-1,1]:
            strut('edge',(i*.275,0,j*.26),(i*.21,.42,j*.205),.046)
        strut('leather',(i*.29,.43,-.174),(i*.302,.674,-.164),.032)
        strut('leather',(i*.302,.67,-.18),(i*.3,.66,.21),.047)
    box('leather',0,0,.615,.57,.343,.075,b=.117)
    box('linen',0,0,.606,.55,.414,.085,b=.097)
    box('latte',0,0,.602,.549,.447,.009,b=.103)
    for i in range(11):
        a=-1.12+2.24*i/10
        cs,sn=cos(a),sin(a)
        def edge(r,y):return (r*sn,y,r*cs-.071)
        section=[edge(.365,.56),edge(.407,.895),edge(.388,.936),edge(.312,.936),edge(.292,.895),edge(.28,.57)]
        if i:
            for j in range(6):
                face('leather' if j==0 else 'linen',prev[j-1],section[j-1],section[j],prev[j])
        if i in (0,10):face('linen',*section)
        prev=section
    for s in [-1,1]:
        strut('leather',(s*.235,.389,.206),(s*.25,.656,.215),.049)

def chair(x,z,y,yaw,edge,depth):
    name='Chair%02d'%len(seats)
    seats.append(['Chair',x,z,y,yaw,.5,name,edge,depth,0])
    instances.append((name,x,z,y,yaw))
    block(x,z,.618,.64,y+.937,-yaw)
    contact(x,z,.66,.51)

def shade(x,z,y):
    # Segmented canvas with a drooped stitched edge and radial timber ribs.
    cyl('darkwood',x,z,.036,y+.79,1.96,10)
    cyl('brass',x,z,.078,y+2.777,.09,10)
    for j in range(10):
        a=j*tau/10
        def tip(t,r,h):return (x+r*cos(t),y+h,z+r*sin(t))
        a1,a2=a+tau/20,a+tau/10
        c='milk' if j%2 else 'linen'
        for u,v,h1,h2 in [(a,a1,2.19,2.148),(a1,a2,2.148,2.19)]:
            face(c,tip(u,.058,2.79),tip(v,.058,2.79),tip(v,1.896,h2),tip(u,1.896,h1))
            face(c,tip(u,1.896,h1),tip(v,1.896,h2),tip(v,1.896,h2-.062),tip(u,1.896,h1-.062))
        strut('walnut',tip(a,.031,2.742),tip(a,1.884,2.165),.026)
        strut('toast',tip(a,.031,2.104),tip(a,.836,2.485),.03)
    contact(x,z,2.13,.28)

def table(x,z,y,count=2,a=0,square=False,umbrella=False,lit=False):
    r=.724 if count==4 else .564
    if square:box('linen',x,z,r*2,r*2,y+.713,.072,a=a,b=.064)
    else:
        lathe('oak',x,z,[(y+.707,r-.026),(y+.721,r),(y+.777,r),(y+.785,r-.01)],24)
    cyl('edge',x,z,.071,y+.04,.68,12)
    cyl('iron',x,z,.351,y,.04)
    cyl('brass',x,z,.077,y+.523,.12,10)
    block(x,z,r*1.91,r*1.91,y+.79,a)
    contact(x,z,r*1.8,.49)
    if umbrella:shade(x,z,y)
    if lit:pendant(x,z,2.386)
    plant(x+.18,z,y+.788,.157)
    cyl('brass',x-.187,z,.075,y+.788,.036,10)
    cyl('light',x-.187,z,.062,y+.824,.119,10)
    for i in range(count):
        angle=a+tau*i/count
        offset=r+.51
        chair(x+cos(angle)*offset,z+sin(angle)*offset,y,pi/2-angle,.51,2*r)

def bench(x,z,w,y,side,slots):
    # side +1 is the outside edge on the right, looking left.
    box('walnut',x,z,.81,w,y+.123,.254,True,b=.068)
    box('linen',x,z,.791,w,y+.377,.118,b=.06)
    box('latte',x+side*.311,z,.195,w,y+.44,.617,True,b=.059)
    for i,off in enumerate(slots):
        box('linen',x+side*.232,z+off,.104,.771,y+.547,.406,b=.036)
        seats.append(['Bench',x-side*.096,z+off,y,side*pi/2,.495,'',0,0,off if len(slots)==3 else 0])
    contact(x,z,.964,.48,w*.72)

def furniture():
    global group
    chair_mesh()
    group='Dining'
    # Four group tables and eight two-tops, including two along the banquette.
    for x,z,a in [(-4.82,4.779,.25),(4.48,5.11,-.17),(-4.95,-.585,-.059),(5.11,-.77,.201)]:
        table(x,z,F,4,a,lit=True)
    for x,z,a in [(-9.03,5.543,1.26),(-8.84,1.578,.28),(-8.12,-2.014,1.31),
                  (8.85,5.43,1.7),(9.26,-6.027,1.31),(-8.73,-5.978,.79)]:
        table(x,z,F,2,a)
    bench(11.09,-.212,6.922,F,1,[-1.81,.2,2.17])
    for z in [-2.022,1.958]:
        x=9.828
        cyl('iron',x,z,.069,F,.744,12)
        cyl('iron',x,z,.32,F,.043)
        cyl('oak',x,z,.583,F+.716,.069,20)
        block(x,z,1.13,1.13,F+.785)
        chair(x-1.101,z,F,-pi/2,.518,1.166)
        plant(x,z,F+.788,.16)
        contact(x,z,1.1)
        pendant(x,z,2.42)
    bench(-11.041,-2.663,3.12,F,-1,[-.896,0,.896])
    for x,z in [(-10.82,7.793),(10.95,7.799),(-10.897,.3),(10.84,-4.661),(-3.905,7.74),(3.905,7.74)]:
        plant(x,z,F,1.056)
    group='Terrace'
    for x,z,n,a,rain in [(-10.11,13.34,4,.19,True),(-5.025,15.466,2,-.24,True),
                         (9.129,13.958,4,.17,True),(14.455,13.794,2,.89,False),
                         (16.25,6.07,2,1.04,False)]:
        table(x,z,P,n,a,umbrella=rain)
    table(15.885,1.267,P,2,1.52,True)
    table(16.1,-3.783,P,2,1.724,True)
    bench(18.375,9.375,3.224,P,1,[-.883,0,.883])
    bench(-17.279,11.983,3.224,P,-1,[-.883,0,.883])

def garden():
    global group
    group='Planters'
    # Groundcover and rocks use the same baked source meshes as Nature Park.
    # Each record supplies the scatter envelope and the soil height.
    for x,z,w,d in [(-12.628,.024,1.226,18.8),(12.63,.024,1.23,18.8),(0,-9.625,24.156,1.21),
                    (-8.715,9.733,7.33,1.328),(10.962,9.729,3.756,1.344),
                    (-18.652,1.55,2.48,25.7),(18.72,-2.52,2.35,18.94),
                    (-18.836,16.336,2.073,3.503),(18.412,15.646,2.704,4.628),
                    (-10.22,18.064,14.52,1.48),(10.244,18.064,14.453,1.48)]:
        box('sand',x,z,w,d,P,.142,True,b=.153)
        box('soil',x,z,w-.158,d-.158,.177,.036,b=.104)
        beds.append([x,z,w-.287,d-.287])
        contact(x,z,w*.77,.36,d*.77,False)
    group='Botanicals'
    for x,z in [(-4.48,10.07),(8.457,9.803)]:plant(x,z,P,1.255)
    for x,z in [(-11.,9.625),(-6.434,9.588),(9.87,9.671),(11.45,9.58),
                (-12.628,-7.01),(-12.599,-.15),(-12.628,6.),(12.64,6.81),(12.611,0),(12.599,-7.1),
                (-6.,-9.67),(6.,-9.67)]:
        plant(x,z,.214,.964,False)
    for x,z,w,y in [(-4.105,10.72,2.96,5.252),(8.87,10.47,4.85,4.507),(-10.033,10.44,4.569,4.52)]:
        vines(x,z,w,y)
    for x,z,w,d in beds:
        for i in range(int(max(w,d)*1.26)):
            xx=x+rng.uniform(-.45,.45)*w
            zz=z+rng.uniform(-.45,.45)*d
            color=rng.choice(['honey','white','rose','petal','iris'])
            for j in range(4):
                cx=xx+rng.uniform(-.17,.17)
                cz=zz+rng.uniform(-.17,.17)
                y=rng.uniform(.536,.75)
                strut('fern',(xx,.21,zz),(cx,y,cz),.017)
                for k in range(5):
                    a=k*tau/5
                    u,v=cos(a)*.067,sin(a)*.067
                    face(color,(cx,y,cz),(cx+u-v*.5,y+.049,cz+v+u*.5),(cx+u*1.23,y+.066,cz+v*1.23),(cx+u+v*.5,y+.049,cz+v-u*.5))
                cyl('honey',cx,cz,.024,y+.012,.03,5)
    group='Path lights'
    for x,z in [(-6.524,17.24),(6.524,17.24),(13.845,17.215),(-13.848,17.218),(-15.515,-7.3),(16.913,-7.66)]:
        lathe('iron',x,z,[(P,.179),(.28,.128),(.51,.085),(2.66,.043),(2.732,.189)],10)
        lathe('light',x,z,[(2.732,.122),(3.08,.188)],8)
        lathe('iron',x,z,[(3.08,.233),(3.242,.067),(3.334,.036)],8)
        block(x,z,.29,.29,3.334)
        contact(x,z,.474)
        pave('Halo',x-2.85,x+2.85,z-2.85,min(z+2.85,18.99),P+.006)
    for x,z in [(-13.172,-7.),(-13.172,1.),(-13.172,7.),(13.172,-7.),(13.172,1.),(13.172,7.),(-8,-10.56),(8,-10.56)]:
        cyl('iron',x,z,.081,P,.546,8)
        cyl('light',x,z,.083,.582,.122,8)
        cyl('iron',x,z,.092,.703,.036,8)
        block(x,z,.17,.17,.744)
        pave('Halo',x-1.33,x+1.33,z-1.33,z+1.33,P+.006)
    for x,z in [(-10.11,13.34),(-5.025,15.466),(9.129,13.958),(14.455,13.794),(0.,11.03)]:
        pave('Halo',x-3.22,x+3.22,z-3.22,z+3.22,P+.006)
    for x,z in [(-8.,3.4),(8.,3.4),(-4.,-4.),(4.,-4.),(0.,6.)]:
        pave('Halo',x-3.6,x+3.6,z-3.6,min(8.85,z+3.6),F+.006)
        lamps.append([x,3.34,z,1.19,7.6])
    for x,z in [(-8.22,10.678),(8.2,10.678),(0.,11.13),(-12.46,-.11),(12.46,-.11),(0,-9.611)]:
        lamps.append([x,2.91,z,.91,5.636])
    for s in [-1,1]:
        for x in [6.52,13.84]:lamps.append([s*x,2.65,17.24,.677,5.658])

def export():
    data=bytearray()
    nodes=[dict(name='Garden Cafe',children=[])]
    doc=dict(asset=dict(version='2.0',generator='Intropia / cafe.py'),scene=0,
             scenes=[dict(nodes=[0])],nodes=nodes,meshes=[],bufferViews=[],accessors=[],
             materials=[],images=[],textures=[])
    def write(raw, target=None):
        idx=len(doc['bufferViews'])
        view=dict(buffer=0,byteOffset=len(data),byteLength=len(raw))
        if target:view['target']=target
        doc['bufferViews'].append(view)
        data.extend(raw)
        data.extend(bytes(-len(data)%4))
        return idx
    def accessor(vals,kind,colors=False,position=False):
        n={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[kind]
        arr=np.asarray(vals, dtype='u1' if colors else ('<u4' if n==1 else '<f4')).reshape(-1,n)
        row=dict(bufferView=write(arr.tobytes(),34963 if n==1 else 34962),
                 componentType=5121 if colors else (5125 if n==1 else 5126),count=len(arr),type=kind)
        if colors:row['normalized']=True
        if position:row.update(min=arr.min(axis=0).tolist(),max=arr.max(axis=0).tolist())
        doc['accessors'].append(row)
        return len(doc['accessors'])-1
    maps={}
    for name,img in textures.items():
        buf=io.BytesIO()
        img.save(buf,'PNG')
        maps[name]=dict(index=len(doc['textures']))
        doc['textures'].append(dict(source=len(doc['images'])))
        doc['images'].append(dict(name='Cafe'+name,bufferView=write(buf.getvalue()),mimeType='image/png'))
    mats={}
    for name in sorted({key for g in parts.values() for key in g}):
        pbr=dict(metallicFactor=0.,roughnessFactor=.69)
        material=dict(name=name,pbrMetallicRoughness=pbr,doubleSided=True)
        if name in maps:pbr['baseColorTexture']=maps[name]
        if name in ['glass','clear']:
            pbr.update(baseColorFactor=[1,1,1,.119 if name=='glass' else .095],roughnessFactor=.18)
            material.update(alphaMode='BLEND',doubleSided=False)
        if name in ('Pool','Halo'):
            material.update(alphaMode='BLEND',doubleSided=False,emissiveFactor=[1.,1.,1.],emissiveTexture=maps[name])
            # Let ordinary GLB viewers show the warm glow without a black backdrop.
            pbr.update(baseColorFactor=[1.,1.,1.,.24 if name=='Pool' else .04])
        if name=='Light':material.update(emissiveFactor=[1.,.728,.38])
        if name=='Sign':material.update(emissiveFactor=[1.,1.,1.],emissiveTexture=maps['Script'])
        mats[name]=len(doc['materials'])
        doc['materials'].append(material)
    triangles=0
    def node(**kwargs):
        nodes[0]['children'].append(len(nodes))
        nodes.append(kwargs)
    for name,prims in parts.items():
        mesh=dict(name=name,primitives=[])
        count=0
        for mat,(pos,nor,uv,col,idx) in prims.items():
            count+=len(idx)//3
            at=dict(POSITION=accessor(pos,'VEC3',position=True),NORMAL=accessor(nor,'VEC3'),
                    TEXCOORD_0=accessor(uv,'VEC2'),COLOR_0=accessor(col,'VEC4',colors=True))
            mesh['primitives'].append(dict(attributes=at,material=mats[mat],indices=accessor(idx,'SCALAR')))
        ix=len(doc['meshes'])
        if name=='Armchair':
            for label,x,z,level,yaw in instances:
                node(name=label,mesh=ix,translation=[x,level,z],rotation=[0,sin(yaw/2),0,cos(yaw/2)])
            count*=len(instances)
        else:node(name=name,mesh=ix)
        triangles+=count
        print(name,count)
        doc['meshes'].append(mesh)
    doc['buffers']=[dict(byteLength=len(data))]
    meta=json.dumps(doc,separators=(',',':')).encode()
    meta+=b' '*(-len(meta)%4)
    binary=struct.pack('<4sIII4s',b'glTF',2,28+len(meta)+len(data),len(meta),b'JSON')+meta
    binary+=struct.pack('<I4s',len(data),b'BIN\0')+data
    (OUT/'GardenCafe.glb').write_bytes(binary)
    def rounded(rows):
        return [[round(t,5) if isinstance(t,float) else t for t in row] for row in rows]
    fields=dict(obstacles=obstacles,seats=seats,beds=beds,lamps=lamps)
    (OUT/'layout.json').write_text('{\n'+',\n'.join('"'+k+'":[\n'+',\n'.join(json.dumps(row) for row in rounded(v))+'\n]' for k,v in fields.items())+'\n}\n',encoding='utf8')
    print(triangles,'triangles,',len(obstacles),'obstacles,',len(seats),'places,',len(binary),'bytes')

if __name__=='__main__':
    OUT.mkdir(parents=True,exist_ok=True)
    shell()
    counter()
    furniture()
    garden()
    bake_maps()
    export()
