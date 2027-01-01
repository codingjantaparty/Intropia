"""Rebuild the barista review sheets and self-contained WebGL viewer.

Run python Pipeline/cafe_staff_review.py after polish_cafe_staff.py with
ModernGL, Pillow, NumPy and the Windows Segoe UI and Georgia fonts installed.
"""
import os
import base64
from pathlib import Path
import moderngl
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from polish_cafe_staff import base, GLB, load_glb

OUT = base.ROOT / "Play/Cafe/Staff"
FONTS = Path(os.getenv("WINDIR","C:/Windows")) / "Fonts"


class Studio:
    def __init__(self, path=GLB):
        doc,attr,img=load_glb(path)
        self.ctx=c=moderngl.create_standalone_context()
        self.prog=p=c.program(vertex_shader="""
            #version 330
            in vec3 pos, normal, tint;
            in vec2 tex;
            uniform mat3 turn;
            uniform vec3 center;
            uniform vec2 scale;
            out vec2 uv;
            out vec3 N, color;
            void main(){
                vec3 b = turn * (pos - center);
                gl_Position = vec4(b.xy * scale, -b.z, 1.);
                N = turn*normal;
                color=tint;
                uv=tex;
            }""",fragment_shader="""
            #version 330
            in vec2 uv;
            in vec3 N, color;
            out vec4 result;
            uniform sampler2D atlas;
            void main(){
                vec3 n=normalize(N);
                float diff=max(dot(normalize(vec3(-.48,.74,.72)),n),0.);
                float fill=max(dot(normalize(vec3(.94,.3,.38)),n),0.);
                float edge=max(dot(normalize(vec3(.53,.63,-.65)),n),0.);
                vec3 light=vec3(.38,.366,.373)+vec3(.85,.801,.74)*diff+.285*fill+
                          vec3(.9,.82,.69)*edge*edge;
                vec3 texel=texture(atlas, uv).rgb;
                vec3 rgb=texel*pow(light*color,vec3(1./2.2));
                result=vec4(rgb,1.);
            }""")
        tex = c.texture(img.size,3,img.tobytes())
        tex.build_mipmaps()
        tex.use(0)
        self.tex=tex
        shade=attr["COLOR_0"][:,:3]/255 if "COLOR_0" in attr else np.ones_like(attr["NORMAL"])
        data=np.c_[attr["POSITION"],attr["NORMAL"],shade,attr["TEXCOORD_0"]].astype("f4")
        self.vao=c.vertex_array(p,[(c.buffer(data.tobytes()),"3f 3f 3f 2f","pos","normal","tint","tex")],
                                c.buffer(attr["indices"].astype("u4").tobytes()))
        c.enable(moderngl.DEPTH_TEST | moderngl.CULL_FACE)

    def view(self,angle,size=(520,1050),height=1.88,center=(0,.889,0),ss=2):
        t=np.deg2rad(angle)
        a,b=np.cos(t),np.sin(t)
        self.prog["turn"].write(np.array([[a,0,b],[0,1,0],[-b,0,a]],"f4").tobytes())
        self.prog["center"].value=center
        self.prog["scale"].value=(2*size[1]/(height*size[0]),2/height)
        fb=self.ctx.simple_framebuffer((size[0]*ss,size[1]*ss),components=4)
        fb.use()
        fb.clear(0,0,0,0)
        self.vao.render()
        im=Image.frombytes("RGBA",fb.size,fb.read(components=4), "raw","RGBA",0,-1)
        fb.release()
        return im.resize(size,Image.Resampling.LANCZOS)


def sheet(views,title,sub,filename):
    w=sum(im.width for im,label in views)
    h=views[0][0].height
    page=Image.new("RGB",(w+96,h+224),"#f5f1e9")
    d=ImageDraw.Draw(page)

    def label(pos,s,size,font="segoeui",color="#4d3b32",anchor="la"):
        d.text(pos,s,fill=color,font=ImageFont.truetype(str(FONTS/(font+".ttf")),size),anchor=anchor)

    label((52,27),"INTROPIA     /     GARDEN CAFÉ",19,"segoeuib","#90634b")
    label((50,54),title,52,"georgia","#2c2925")
    label((w+44,87),sub,18,"segoeui","#725f50","rm")
    d.line((48,134,w+48,134),fill="#c9bfb1",width=2)
    x=48
    for im,name in views:
        if h>1000:
            mid=x+im.width/2
            y=142+h*(.5+.889/(1.91 if filename=='Comparison.png' else 1.88))
            d.ellipse((mid-143,y-6,mid+143,y+8),fill="#e3dcd1")
        page.paste(im,(x,142),im)
        label((x+im.width/2,h+173),name,20,"segoeuib",anchor="mm")
        x+=im.width
    page.save(OUT/filename)


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True,parents=True)
    template=Path(__file__).with_name("cafe_staff_viewer.html").read_text(encoding="utf8")
    payload=base64.b64encode(GLB.read_bytes()).decode("ascii")
    (OUT/"Review.html").write_bytes(template.replace("__GLB__",payload).encode("utf8"))
    studio=Studio()
    views=[(studio.view(a,(660,1320)),name) for a,name in
           [(0,"Front"),(36,"Three-quarter"),(-90,"Profile"),(180,"Back")]]
    sheet(views,"Café staff  /  Barista","Base mesh     •     Orthographic views","Turnaround.png")
    sheet([(studio.view(a,(680,800),.40,(0,1.598,0)),t)
          for a,t in [(0,"Front"),(36,"Three-quarter"),(-90,"Profile")]],
          "Character study","Face and hair     •     Orthographic views","Portrait.png")
    refined=studio.view(0,(640,1080),1.91)
    first=Studio(base.OUT_GLB)
    sheet([(first.view(0,(640,1080),1.91),"Original"),(refined,"Refined")],
          "Mesh comparison","Same camera and lighting","Comparison.png")

