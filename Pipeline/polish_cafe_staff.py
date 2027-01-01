"""Refine the original cafe_staff.glb in metres, Y up, facing +Z.

Run python Pipeline/polish_cafe_staff.py from the project root with NumPy,
SciPy and Pillow. The result in Game/assets/Characters/Polished is an offline
asset. The script does not spawn an NPC or change the installed game.
Keep Pipeline/cafe_staff.py and its rough GLB together. The source part
indices let us recover the design rings from the flattened GLB corners.
"""
import io
import json
import struct
from math import cos, sin, pi, sqrt, exp

import numpy as np
from PIL import Image, ImageDraw
import cafe_staff as base

DEST = base.OUT_DIR / "Polished"
GLB = DEST / "cafe_staff_polished.glb"
V = np.array
SIDES = (-1, 1)


def load_glb(path):
    raw = path.read_bytes()
    tag, version, length, n, kind = struct.unpack_from("<4sIII4s", raw)
    assert tag == b"glTF" and version == 2 and length == len(raw) and kind == b"JSON"
    doc = json.loads(raw[20:20+n])
    data = raw[28+n:]

    def block(i):
        v = doc["bufferViews"][i]
        off = v.get("byteOffset", 0)
        return data[off:off+v["byteLength"]]

    def read(i):
        a = doc["accessors"][i]
        dtype = {5126: "<f4", 5123: "<u2", 5125: "<u4", 5121: "u1"}[a["componentType"]]
        return np.frombuffer(block(a["bufferView"]), dtype).reshape(a["count"], -1)

    primitive = doc["meshes"][0]["primitives"][0]
    attr = {name: read(i) for name, i in primitive["attributes"].items()}
    attr["indices"] = read(primitive["indices"]).reshape(-1, 3)
    attr["bind"] = read(doc["skins"][0]["inverseBindMatrices"]).reshape(-1, 4, 4)
    img = Image.open(io.BytesIO(block(doc["images"][0]["bufferView"]))).convert("RGB")
    return doc, attr, img


class Source:
    def __init__(self):
        self.doc, attr, self.atlas = load_glb(base.OUT_GLB)
        rough = base.build_character()
        ids = np.array([f[:3] for f in rough.faces])
        pos = attr["POSITION"][attr["indices"]]
        if pos.shape != ids.shape+(3,) or not np.allclose(pos, np.array(rough.verts)[ids], atol=1e-5):
            raise ValueError("The source GLB and its original part map must correspond")
        welded = np.empty((len(rough.verts), 3))
        welded[ids] = pos
        self.parts = {}
        for i in range(1, rough.part_id+1):
            mask = [f[-1] == i for f in rough.faces]
            self.parts[i] = welded[np.unique(ids[mask])]

    def rings(self, part, n):
        return self.parts[part][:-2].reshape(-1, n, 3)


# A single texture for the entire uniform, skin, hair and accessories.
RECT = {**base.ATLAS, "leather": (512, 768, 704, 1024), "pocket": (704, 768, 1024, 1024)}
RECT.update(badge=(888, 512, 1024, 608), polo_plain=(768, 608, 1024, 768))
COLORS = {
    "umber": "#39261f", "edging": "#4a3126", "thread": "#987157",
    "tie": "#604333", "tie_edge": "#513527", "welt": "#77523b",
    "rubber": "#302823", "lace": "#38251b", "bone": "#f1e4c8",
    "button": "#d6bc9a", "seam": "#ac9171", "brass": "#cda06a",
    "iron": "#69635b", "ink": "#271f1c", "hairdark": "#261d19",
    "strand": "#46362e", "curl": "#392c26", "ear": "#af6849",
    "skinshade": "#b87554", "nail": "#e5ad89", "pantseam": "#302926",
}
for i, name in enumerate(COLORS):
    u, v = 768 + (i % 5)*24, 512 + (i//5)*19
    RECT[name] = (u, v, u+24, v+19)


def portrait():
    # Direct projection onto the front of the sculpt. Coordinates are in
    # millimetres relative to the vertical midline and the soles.
    y, x = np.mgrid[0:512, 0:512]
    x = abs((x-255.5)*214/496)
    y = 1615 - (y-255.5)*250/496
    color = np.full((512, 512, 3), [219, 150, 106], dtype=float)

    def wash(x0, y0, w, h, delta):
        color[:] += np.exp(-((x-x0)/w)**2-((y-y0)/h)**2)[..., None]*V(delta)

    wash(0, 1650, 78, 106, (9, 11, 9))
    wash(44, 1595, 30, 14, (5, -10, -5))
    wash(41, 1639, 27, 11, (-46, -48, -35))
    wash(38, 1622, 20, 7, (-17, -16, -12))
    wash(82, 1590, 18, 110, (-17, -11, -7))
    wash(40, 1708, 65, 8, (-29, -31, -22))
    wash(17, 1591, 6, 19, (-16, -14, -10))
    wash(0, 1574, 22, 5, (-35, -29, -23))
    wash(28, 1552, 10, 6, (-16, -17, -12))
    wash(0, 1536, 16, 5, (-47, -46, -37))
    wash(0, 1524, 15, 9, (7, 11, 8))
    wash(0, 1490, 70, 16, (-24, -25, -19))
    img = Image.fromarray(np.uint8(np.clip(color, 0, 255))).resize((1536, 1536))
    draw = ImageDraw.Draw(img)

    def xy(a, b):
        return (768 + a*1488/214, 768 + (1615-b)*1488/250)

    def poly(c, *points):
        draw.polygon([xy(*p) for p in points], c)

    def line(c, width, *points):
        draw.line([xy(*p) for p in points], c, width=round(width*6.7), joint="curve")

    def oval(c, u, v, w, h):
        draw.ellipse([xy(u-w, v+h), xy(u+w, v-h)], c)

    for s in SIDES:
        def mirror(*pts):
            return [(a*s, b) for a, b in pts]
        # Upper lid, warm sclera, limbal ring, iris and reflected light.
        poly("#814b37", *mirror((16,1623),(22,1635),(33,1639),(49,1638),(59,1632),
                                (64,1625),(58,1628),(39,1633),(25,1629)))
        poly("#522d22", *mirror((17,1622),(21,1629),(29,1634),(39,1636),
                                (50,1634),(61,1627),(57,1623),(48,1619),(34,1618),(25,1619)))
        poly("#f6ece0", *mirror((19,1622),(27,1629),(35,1632),(45,1631),
                                (52,1629),(57,1625),(49,1621),(40,1619.3),(29,1619.8)))
        oval("#38221c", s*38,1626,8.25,7.8)
        oval("#724327", s*38,1625,6.5,6.2)
        oval("#291b19", s*38,1626.5,4.8,5.7)
        oval("#fffbee", s*38-2.6,1629,1.85,1.65)
        oval("#ffd5a8", s*38+3,1623,.8,.8)
        line("#331f1b", 2.1, *mirror((19,1624),(27,1630),(36,1632.6),(46,1632),(53,1629.5),(59,1625)))
        line("#b47553", 1.25, *mirror((23,1619),(32,1616),(45,1616.3),(53,1619)))
        poly("#392720", *mirror((14,1640),(18,1650),(51,1654),(58,1653),(70,1639),
                                (56,1641),(46,1643),(28,1641)))
        line("#50372b", 1.4, *mirror((22,1648),(51,1652),(58,1650)))
        line("#2d201e", 1.4, *mirror((17,1640),(46,1643),(59,1641),(66,1640)))
        poly("#7c4535", *mirror((5,1574),(9,1578),(16,1578),(19,1576),(14,1574),(9,1573)))
        line("#99583e", 1.05, *mirror((19,1575),(22,1577),(21,1584),(18,1588)))
        oval("#804331", s*31,1554,2.1,1.6)
    poly("#b06b50", (-32,1554),(-17,1555),(-7,1557),(0,1555),(7,1557),
         (17,1555),(32,1554),(17,1550),(0,1549),(-17,1550))
    poly("#cd8566", (-27,1552),(0,1550),(27,1552),(9,1543),(-9,1543))
    line("#623329", 1.9, (-33,1556),(-29,1553.5),(-16,1552),(0,1551.5),(16,1552),(29,1553.5),(33,1556))
    line("#edac84", 1.45, (-9,1548),(1,1547.5),(8,1548.2))
    return img.resize((512,512), Image.Resampling.LANCZOS)


def fabric(src):
    # Retain the weave and tonal variation from the supplied embedded atlas.
    img = src.copy()
    img.paste(portrait(), (0, 0))
    canvas = src.crop((24, 624, 488, 739))
    img.paste(canvas.resize((512, 256)), (0,512))
    img.paste(canvas.resize((320, 256)), (704,768))
    img.paste(src.crop((518,775,630,945)).resize((192,256)), (512,768))
    img.paste(src.crop((852,775,1007,1018)).resize((136,96)), (888,512))
    img.paste(src.crop((542, 32, 626, 224)).resize((512, 256)), (512, 0))
    img.paste(src.crop((796,550,987,723)).resize((256,160)), (768,608))
    draw = ImageDraw.Draw(img)
    for key, c in COLORS.items():
        x,y,r,b = RECT[key]
        draw.rectangle((x,y,r-1,b-1), c)
    for x,y,w,h in [(0,512,512,256),(704,768,320,256)]:
        # Insets are inside the atlas gutter, scaled to the pattern piece.
        for y0 in [y+11, y+h-12]:
            for x0 in range(x+13, x+w-13, 10):
                draw.line((x0,y0,x0+5,y0), "#40291e", 1)
                draw.line((x0,y0+1,x0+5,y0+1), "#896650", 1)
        for x0 in [x+13,x+w-14]:
            for y0 in range(y+13, y+h-12, 6):
                draw.line((x0,y0,x0,y0+3), "#43291e", 2)
    return img


def unit(v):
    return v / np.linalg.norm(v)


def circle(cx, cy, cz, rx, rz, n=12, sq=1.):
    return V(base.ellipse_ring(cx, cy, cz, rx, rz, n, sq=sq))


def refit(ring, y, x, rx, z, rz):
    """Move and resize a source ring without losing its cross section."""
    mid = (ring.max(axis=0)+ring.min(axis=0))/2
    span = np.ptp(ring, axis=0)
    return (ring-mid)*[2*rx/span[0], 1, 2*rz/span[2]]+[x,y,z]


class Tailor(base.MeshBuilder):
    def __init__(self, source):
        super().__init__()
        self.source = source
        self.zone = "body"
        self.parts = {}
        self.vcolor = []
        self.elbow = None

    def tag(self, surface, tint):
        self.parts[self.part_id] = (surface, self.zone)
        self.vcolor.extend([[tint]*3 for _ in range(len(self.verts)-len(self.vcolor))])

    def loft(self, rings, surface, tint=1., vs=None, top=None, bottom=None):
        self.add_closed_loft(rings, surface, vs, top_region=top, bottom_region=bottom)
        self.tag(surface, tint)

    def panel(self, grid, delta, surface, tint=1.):
        self.add_closed_strip(grid, V(grid)+delta, surface)
        self.tag(surface, tint)

    def box(self, center, size, surface, tint=1., rot=None, front=None):
        self.add_box(center, size, surface, rot, front)
        self.tag(surface, tint)

    def sweep(self, path, widths, depths, surface, hint=(1,0,0), tint=1., sides=6, square=False):
        self.loft(self.sections(path, widths, depths, hint, sides, square), surface, tint)

    @staticmethod
    def sections(path, widths, depths, hint, sides, square=False):
        """Maintain a continuous width axis along the path, including bow turns."""
        path = V(path, float)
        rings = []
        axis = V(hint, float)
        for i, p in enumerate(path):
            t = unit(path[min(i+1,len(path)-1)]-path[max(i-1,0)])
            b = unit(np.cross(t, axis))
            a = unit(np.cross(b, t))
            if not square:
                axis = a
            a = a*(widths if np.isscalar(widths) else widths[i])
            b = b*(depths if np.isscalar(depths) else depths[i])
            if square:
                rings.append([p-a-b,p+a-b,p+a+b,p-a+b])
            else:
                rings.append([p+a*cos(2*pi*j/sides)+b*sin(2*pi*j/sides) for j in range(sides)])
        return rings


def sculpt(m):
    original = m.source.rings(4, 14)
    m.loft([refit(r,y,0,rx,z,rz) for r,(y,rx,z,rz) in zip(m.source.rings(3,10),
            [(1.368,.075,-.001,.081),(1.47,.061,-.013,.067),(1.561,.064,-.008,.077)])], "skin", .94)

    # Cross sections of the original cranium. Add local edge loops at the
    # lips, the alar wings, the orbital ridge and the jaw angle.
    sections = [
        # y, cheek width, face plane, back, bridge projection, bridge width
        (1.496,.024,.094,.056,0,1), (1.505,.044,.106,.022,0,1),
        (1.524,.064,.110,-.038,0,1), (1.537,.073,.106,-.064,0,1),
        (1.546,.076,.111,-.078,0,1), (1.552,.077,.113,-.085,0,1),
        (1.557,.078,.114,-.089,0,1), (1.568,.080,.110,-.095,.001,.011),
        (1.574,.081,.109,-.100,.008,.010), (1.580,.082,.108,-.103,.023,.014),
        (1.587,.084,.107,-.106,.025,.014), (1.598,.086,.106,-.109,.021,.013),
        (1.612,.088,.105,-.111,.015,.011), (1.626,.088,.103,-.113,.010,.011),
        (1.636,.087,.104,-.113,.007,.012), (1.648,.086,.110,-.113,.003,.014),
        (1.659,.085,.110,-.112,0,1), (1.686,.086,.106,-.109,0,1),
        (1.709,.083,.099,-.104,0,1), (1.729,.066,.078,-.086,0,1),
        (1.747,.032,.043,-.049,0,1)]
    # Support loops follow both eyelids around the orbital plane. Interpolate
    # the rest of the skull to avoid changing the head silhouette.
    levels = V(sections)
    for h in (1.549, 1.551, 1.554, 1.617, 1.619, 1.622, 1.630, 1.633, 1.635):
        sections.append((h, *(np.interp(h,levels[:,0],col) for col in levels.T[1:])))
    skull = []
    for y, w, z, rear, h, sigma in sorted(sections):
        # More samples across the central face, fewer on the covered occiput.
        j = np.argmin(abs(original[:,0,1]-y))
        back = refit(original[j],y,0,w,(rear+z)*.5,(z-rear)*.5)
        ring = [*back[:4]]
        for side in (1,-1):
            for f in ([1,.96,.88,.75,.67,.59,.52,.43,.36,.31,.235,.16,.09,0] if side==1 else
                      [.09,.16,.235,.31,.36,.43,.52,.59,.67,.75,.88,.96,1]):
                x = w*f
                arch = sqrt(max(0,1-f**2.67))
                mid = (z+rear)/2
                p = mid+(z-mid)*arch + h*exp(-(x/sigma)**2)
                p -= .004*exp(-((y-1.627)/.014)**2-((x-.039)/.026)**2)
                p += .003*exp(-((y-1.602)/.018)**2-((x-.052)/.021)**2)
                p += .009*exp(-((y-1.581)/.007)**2-((x-.016)/.006)**2)
                p -= .008*exp(-((y-1.555)/.018)**2-((x-.036)/.019)**2)
                # Shape the lid rims around a shallow convex eye. Wrap the
                # mouth crease upwards at each corner of the half-smile.
                g = exp(-((x-.038)/.019)**4)
                lid = y + .004*min(1., ((x-.038)/.023)**2)
                p += .0034*g*exp(-((y-1.626)/.007)**2)
                p += .0022*g*exp(-((lid-1.634)/.0018)**2)
                p -= .0014*g*exp(-((lid-1.636)/.0013)**2)
                p += .0016*g*exp(-((y-1.618)/.0017)**2)
                mouth = y - .002*min(1., (x/.030)**2)
                p += exp(-(x/.026)**4)*(.0019*exp(-((mouth-1.547)/.0036)**2)
                     -.0022*exp(-((mouth-1.5515)/.00145)**2)
                     +.0011*exp(-((mouth-1.556)/.0028)**2))
                ring.append([side*x,y,p])
        skull.append(ring+list(back[-3:]))
        for p in skull[-1]:
            if p[2]<-.025:
                p[2]+=.012*exp(-((y-1.575)/.046)**2)*min(1.,(-p[2]-.025)/.04)
    m.loft(skull,"face")
    for s in SIDES:
        # Inclined helix with a recessed concha. Axis points out and forward.
        center = V([s*.089,1.606,-.002])
        out = unit(V([s*.90,0,.435]))
        side = unit(np.cross([0,1,0],out))
        rings = []
        for k,w,h in [(-.016,.009,.02),(-.004,.022,.034),(.007,.022,.034),
                      (.012,.018,.030),(.0125,.013,.024),(.003,.010,.016)]:
            row = []
            for a in np.arange(12)*pi/6:
                row.append(center+out*k+side*cos(a)*w*(1+.16*sin(a))+
                           V([.006*s*sin(a),h*sin(a),-.007*sin(a)]))
            rings.append(row)
        m.loft(rings,"skin",.91,top="ear")
        m.sweep([center+out*.008+side*.008+[0,-.012,0],center+out*.012+side*.002,
                 center+out*.011-side*.006+[0,.011,0]],.003,.003,"skin",hint=(0,1,0),tint=.86)
    hair(m)


def hair(m):
    # Side part on the wearer's left. The lower edge steps around the ears,
    # above the temples and down into two short sideburns.
    n = 32
    levels = [1.547,1.549,1.548,1.558,1.570,1.595,1.627,1.638,1.638,1.605,
              1.604,1.666,1.683,1.698,1.699,1.698,1.695,1.698,1.700,1.696,
              1.683,1.666,1.604,1.605,1.638,1.638,1.627,1.595,1.570,1.558,1.548,1.549]
    rows = [[] for _ in range(7)]
    for i,y in enumerate(levels):
        a = 2*pi*i/n
        x,z = sin(a),-cos(a)
        shift = .007*max(0,z)
        for r,(rx,rz,yy) in enumerate([
            (.072,.089,y+.006),
            (.083+.010*(y>1.588), .095+.020*(y>1.568), y),
            (.098,.123,y*.43+1.705*.57),
            (.101,.127,1.692+shift),
            (.092,.114,1.727+shift-.004*x),
            (.069,.087,1.751+shift-.003*x),
            (.031,.049,1.771+.002*z)]):
            if r in [2,3] and z>.65:
                yy=max(yy, y+.003*(r-1))
                if r==3: yy+=.011
            if r==1 and z>.35:
                rz=.124
            if r==1 and i in (9,10,22,23):
                rx=.094
            if z<0:
                if r==1:
                    rx=.098 if y>1.58 else .089
                    rz=.118-.029*max(0,(1.597-y)/.05)
                if r==2:
                    rz=.126
                    yy-=.008*cos(8*a)
                if r==3:
                    yy+=.007*sin(7*a)
                if r==0:
                    rz=.056
            rows[r].append([rx*x-.008*max(0,r-4),yy,rz*z-.005])
    m.loft(rows,"hair",.94)
    # Tapered, swept locks. Overlap broad facets, avoid a spiked outline.
    for i in range(5):
        d=i*.016
        path = [(.054,1.699+d*.25,.098-d*.68),(.041-d*.14,1.716+d*.51,.111-d*.68),
                (.012-d*.23,1.728+d*.54,.116-d*.88),(-.025-d*.24,1.729+d*.50,.108-d*.92),
                (-.064-d*.1,1.714+d*.60,.087-d*.86),(-.088,1.684+d*.70,.051-d*.74)]
        m.sweep(path,[.004,.017,.021,.018,.011,.0015],[.004,.011,.013,.013,.009,.002],
                "strand" if i in (1,3) else "curl",hint=(0,.7,-.65),tint=[.82,1.,.89,1.,.9][i],sides=7)
    for s in SIDES:
        for i in range(3):
            y=1.692+.013*i
            m.sweep([(s*.047,y+.006,.094-.015*i),(s*.074,y+.012,.083-.015*i),
                     (s*.096,y-.005,.048-.015*i),(s*.098,y-.026,.016-.018*i),
                     (s*.085,y-.05,-.046-.015*i)],
                    [.003,.014,.016,.013,.002],[.004,.010,.009,.006,.001],
                    "curl",hint=(0,1,0),tint=[.93,1.13,.98][i])
        for i in range(3):
            k=i*.024
            # Follow the occipital curve, with pointed ends tucked into the cap.
            m.sweep([(s*.085,1.675+k,-.048),(s*.078,1.665+k,-.079),
                     (s*.056,1.649+k,-.108),(s*.029,1.63+k,-.122),
                     (s*.002,1.61+k,-.118)],
                    [.002,.009,.011,.009,.0008],[.002,.005,.006,.004,.001],"curl",
                    hint=(0,1,0),tint=[.82,1.,1.13][i])


def shirt(m):
    torso = m.source.rings(1,14)
    rows = []
    # Short untucked shirt tail, a gathered waist, then slope into the shoulder.
    for k,y,x,z,rz in [(0,.888,.180,-.007,.134),(0,.914,.178,-.008,.131),
                       (1,1.026,.163,-.004,.116),(1,1.043,.164,-.005,.117),
                       (2,1.079,.166,-.004,.122),(2,1.113,.166,-.002,.119),
                       (3,1.205,.180,-.004,.124),(4,1.307,.204,-.006,.132),
                       (4,1.374,.221,-.014,.124),(5,1.411,.205,-.015,.101),
                       (6,1.474,.085,-.016,.079)]:
        row = refit(torso[k], y,0,x,z,rz)
        for i,p in enumerate(row):
            if 1.05<y<1.13 or y==.888:
                p[1] += .012*cos(i*1.9+k*y*6)
                p[2] += .004*sin(i*3+y*42)
            if y>1.41:
                p[1] -= max(0,(p[2]-z)/rz)**3*(.066 if k==6 else .024)
        rows.append(row)
    m.loft(rows,"polo_plain",vs=np.linspace(.90,.05,len(rows)))
    # The open placket, two folded collar points and curved rolled collar back.
    m.panel([[(-.017,1.412,.093),(.017,1.412,.093)],
             [(-.016,1.382,.115),(.016,1.382,.115)],
             [(-.016,1.332,.131),(.016,1.332,.131)]],[0,0,-.009],"polo_plain",.95)
    m.panel([[(-.058,1.468,.033),(0,1.477,.047),(.058,1.468,.033)],
             [(-.031,1.44,.066),(0,1.44,.079),(.031,1.44,.066)],
             [(-.001,1.40,.110),(0,1.399,.111),(.001,1.40,.110)]],
            [0,0,-.026],"skin",.95)
    m.sweep([(0,1.373,.116),(0,1.373,.121),(0,1.373,.123)],
            [.006,.007,.006], [.006,.007,.006],"button",sides=10)
    for s in SIDES:
        fold=V([[(.003,1.401,.11),(.037,1.438,.084),(.063,1.471,.042)],
                [(.037,1.432,.114),(.069,1.431,.099),(.094,1.455,.040)],
                [(.073,1.399,.115),(.088,1.412,.104),(.104,1.431,.052)]])
        m.panel(fold*[s,1,1],[0,-.004,-.031],"polo_plain",1.06)
        m.sweep(fold[:,0]*[s,1,1],[.001,.002,.001],.0016,"seam",hint=(0,0,1))
    collar=[]
    for t in np.linspace(-1.98,1.98,17):
        collar.append([(.077*sin(t),1.482,-.009-.079*cos(t)),
                       (.094*sin(t),1.464,-.011-.097*cos(t)),
                       (.112*sin(t),1.434,-.013-.110*cos(t))])
    m.panel(collar,(-V(collar)+[0,1.42,-.01])*.09,"polo_plain",1.02)


def arms(m,s):
    m.zone = "arm"
    # Source sleeve sections, adjusted to the more relaxed reference pose.
    original = m.source.rings(8 if s<0 else 12,12)
    rings = []
    for k,x,y,z,w,d in [(0,.161,1.391,-.013,.045,.060),(1,.189,1.371,-.013,.063,.079),
                       (2,.216,1.312,-.009,.070,.079),(3,.242,1.246,-.003,.063,.070),
                       (4,.257,1.198,.002,.061,.068)]:
        ring = original[k]-original[k].mean(axis=0)
        a = ring[:,0]/abs(ring[:,0]).max()
        b = ring[:,2]/abs(ring[:,2]).max()
        rings.append(V([s*x+.935*a*w, y+s*.354*a*w, z+b*d]).T)
    m.loft(rings,"polo_plain")
    axis = V([s*.355,-.935,0])
    edge = rings[-1]
    ring = edge-edge.mean(axis=0)
    m.loft([edge+ring*.045-axis*.028,edge+ring*.057-axis*.024,edge+ring*.053+axis*.002,
            edge-ring*.067+axis*.002],"polo_plain",1.02,bottom="seam",top="seam")
    m.loft([edge+ring*.06-axis*t for t in [.027,.025]],"seam")
    m.elbow=V([.285,1.122,-.005])
    bare = m.sections([(s*x,y,z) for x,y,z in [(.244,1.24,.003),(.261,1.185,.001),(.276,1.148,-.003),
        (.285,1.122,-.005),(.301,1.085,.002),(.32,1.043,.017),(.344,.977,.042),
        (.358,.935,.059)]],
        [.052,.051,.047,.044,.047,.046,.035,.028],
        [.056,.055,.049,.045,.049,.048,.040,.033],
        hint=(s,.36,0),sides=12)
    if s<0:
        # Reversing X changes orientation. Keep the palm seam in the same
        # angular order as the wrist, starting at the lateral vertex.
        bare = [[r[0],*reversed(r[1:])] for r in bare]
    # Tilt the palms inwards so the thumb and four knuckles read in silhouette.
    def hand(x,y,z):
        return V([s*(.37+.90*x-.43*z),y,.072+.43*x+.90*z])
    palm = []
    for y,x,a,b in [(.907,-.005,.027,.032),(.888,-.002,.028,.038),(.864,.002,.032,.046),
                    (.833,.007,.026,.046),(.817,.007,.021,.043)]:
        palm.append([hand(x+a*cos(t), y+.005*sin(t), b*sin(t)) for t in np.arange(12)*pi/6])
    seam = .5*(V(bare[-1])+V(palm[0]))
    bare.append(seam)
    m.loft(bare+palm,"skin",vs=np.linspace(.22,.85,len(bare+palm)))
    m.zone = "hand"
    for i,(z,height) in enumerate([(.033,.075),(.011,.086),(-.011,.082),(-.032,.063)]):
        w=.0115-.00055*i
        pts = [hand(x+.001*i,.833-height*u,z+.002*(1-i)*u) for x,u in
               [(.006,0),(.007,.18),(.005,.49),(-.004,.79),(-.011,.95),(-.014,1.)]]
        m.sweep(pts,[w*1.34,w,w,w*.87,w*.74,w*.43],
                [w*.92,w*.95,w*.89,w*.83,w*.73,w*.44],"skin",sides=7,tint=.97)
    m.sweep([hand(*p) for p in [(-.008,.888,.023),(-.021,.866,.041),(-.032,.838,.048),
                               (-.038,.82,.049),(-.039,.812,.048)]],
            [.018,.018,.014,.012,.007], [.019,.017,.014,.012,.007],"skin",sides=8)
    m.zone = "body"


def trousers(m):
    m.zone = "hips"
    hips = m.source.rings(16,14)
    m.loft([refit(r,y,0,w,z,d) for r,(y,w,z,d) in zip(hips,
            [(.781,.16,-.004,.101),(.845,.179,-.01,.123),(.96,.157,-.001,.109)])],"trousers")
    m.zone="leg"
    for s in SIDES:
        leg = m.source.rings(17 if s<0 else 18,10)
        rows = []
        for j,(k,x,y,z,w,d,fold) in enumerate([
            (0,.133,.113,-.003,.065,.085,.004),(0,.132,.131,-.007,.065,.082,.006),
            (1,.13,.15,-.005,.070,.077,.013),(1,.128,.18,-.012,.061,.072,.007),
            (1,.126,.211,-.01,.063,.072,.003),(2,.123,.345,-.018,.073,.081,0),
            (2,.123,.409,-.012,.072,.078,.004),(3,.122,.448,-.004,.065,.075,.01),
            (3,.121,.475,.000,.073,.075,.008),(3,.119,.499,.004,.068,.076,.004),
            (4,.113,.581,.001,.079,.083,0),(4,.107,.681,-.005,.085,.093,0),
            (5,.094,.782,-.006,.092,.105,.003),(6,.088,.871,-.007,.09,.115,.005)]):
            row = refit(leg[k],y,s*x,w,z,d)
            for i,p in enumerate(row):
                p[1]+=fold*sin(i*1.65+j*2.3+s*.65)
                p[2]+=fold*.53*cos(i*1.52-j)
            rows.append(row)
        m.loft(rows,"trousers",vs=np.linspace(.87,.06,len(rows)))
        shoe(m,s)
    m.zone="body"


def shoe(m,s):
    # Toe spring, block heel, welt, leather upper and four laces.
    def pt(x,y,z):
        return V([s*(.132+x+.135*z),y,z-.135*x])
    outline=[(0,-.092),(.043,-.085),(.056,-.063),(.059,.006),(.066,.077),(.066,.132),
             (.057,.165),(.03,.185),(-.012,.19),(-.043,.181),(-.06,.158),(-.067,.113),
             (-.064,.072),(-.054,.016),(-.053,-.059),(-.043,-.084)]
    def sole(h,k):
        return [pt(x*k,h+max(0,z-.14)*.16+(.006 if -.04<z<.065 else 0),z*k)
                for x,z in outline]
    m.loft([sole(0,.986),sole(.004,1.01),sole(.023,1.01),sole(.026,.984)],"rubber")
    m.loft([sole(.024,1.005),sole(.03,1.01),sole(.033,.994)],"welt")
    upper = []
    for scale,rise in [(.98,.030),(.969,.05),(.892,.065),(.76,.074),(.6,.077)]:
        upper.append([pt(x*scale,rise+(rise-.03)*1.03*max(0,min(1,1.16-6*z)),
                         z*scale-.036*(1-scale)) for x,z in outline])
    m.loft(upper,"leather")
    def tongue(z):
        return .147-.61*z
    m.panel([[pt(x,tongue(z)-.010*(abs(x)/.033)**1.2,z) for x in (-.033,0,.033)]
             for z in [.012,.055,.086,.115]], [0,-.029,0],"leather",.93)
    for i in range(4):
        z=.048+.015*i
        y=tongue(z)+.003
        m.sweep([pt(-.029,y-.01,z),pt(0,y,z+.003),pt(.029,y-.011,z)],.0027,.0025,
                "lace",hint=(0,1,0),sides=5)
    m.sweep([pt(-.059,.047,.136),pt(-.05,.062,.119),pt(0,.08,.114),
             pt(.05,.062,.119),pt(.058,.047,.136)],.0016,.0016,"edging",hint=(0,1,0),sides=5)


def apron(m):
    m.zone = "apron"
    # Cut one uninterrupted bib and skirt from the two original patterns.
    bib = m.source.parts[22][:54].reshape(6,9,3)
    skirt = m.source.parts[21][:65].reshape(5,13,3)
    x0 = abs(bib[0,0,0])+.008
    waist = abs(bib[-1,0,0])+.004
    hem = np.max(skirt[-1,:,0])+.007
    grid, back = [], []
    for y,w,d,span,crease in [
            (1.342,x0,.146,.64,0),(1.331,x0+.001,.147,.65,0),
            (1.265,.139,.148,.72,.001),(1.198,.149,.147,.83,0),
            (1.129,.163,.141,1.08,.003),(1.081,.178,.146,1.44,.005),
            (1.06,.18,.139,1.62,.003),(1.041,waist,.137,1.76,.002),
            (1.012,.19,.146,1.85,.006),(.976,.196,.154,1.88,.003),
            (.882,.204,.161,1.92,.002),(.802,.209,.166,1.91,.002),
            (.722,.212,.168,1.88,.006),(.631,hem,.171,1.84,.005),(.608,hem+.002,.172,1.84,.005)]:
        row, lining = [], []
        for f in np.linspace(-1,1,21):
            a=span*f
            dx=sin(a)/sin(min(span,pi/2))
            dz=cos(a)
            offset=crease*(.62*sin(9*f+y*3)+.38*sin(16*f-y*16))
            p=V([dx*(w+offset),y+(.017*dx*dx if y<.78 else .001*dx*dx)+offset*1.45,
                 (d+offset)*dz])
            row.append(p)
            lining.append(-.005*V([sin(a),0,dz]))
        grid.append(row)
        back.append(lining)
    m.panel(grid,V(back),"apron")
    for row in (grid[0],grid[-1]):
        m.sweep(row,.0023,.002,"edging",hint=(0,1,0),sides=5)
    # Rounded pocket edge and a deep turned top lip.
    pocket = []
    for r,(y,w,d) in enumerate([(.982,.131,.167),(.974,.132,.169),(.909,.134,.171),
                                (.818,.134,.177),(.809,.132,.178),(.805,.124,.178)]):
        pocket.append([[u*w,y+.008*u*u,d-.041*u*u] for u in np.linspace(-1,1,11)])
    m.panel(pocket,[0,0,-.016],"pocket",1.05)
    m.sweep(pocket[0],.0028,.0028,"edging",hint=(0,1,0),sides=5)
    m.zone = "body"
    # The neck loop is one continuous band. Rotate the weave from vertical
    # at the bib to horizontal behind the collar without pinching the corners.
    neckband = [
        [( .096,1.333,.123),(.123,1.333,.114)],
        [( .096,1.366,.118),(.123,1.366,.108)],
        [( .093,1.408,.099),(.121,1.408,.089)],
        [( .093,1.46,.058),(.121,1.447,.054)],
        [( .095,1.476,.023),(.118,1.463,.021)],
        [( .098,1.477,-.025),(.118,1.463,-.025)],
        [( .092,1.47,-.072),(.114,1.45,-.074)],
        [( .073,1.462,-.100),(.081,1.441,-.11)],
        [( .036,1.457,-.116),(.039,1.437,-.126)]]
    loop = V(neckband+[[[0.,1.457,-.12],[0.,1.437,-.129]]]+
             (V(neckband[::-1])*[-1,1,1]).tolist())
    m.panel(loop,(V([0,1.39,0])-loop)*.042,"tie")
    for s in SIDES:
        m.sweep([(s*x,1.042,z) for x,z in [(.172,.014),(.170,-.042),(.146,-.081),
                 (.104,-.109),(.051,-.126),(0,-.129)]],.0125,.004,"tie",hint=(0,1,0),square=True)
        m.sweep([(s*x,y,z) for x,y,z in [(.006,1.041,-.137),(.041,1.026,-.147),
                 (.072,.99,-.151),(.074,.971,-.160),(.061,.953,-.166),
                 (.046,.967,-.167),(.027,1.,-.158),(.008,1.038,-.149)]],
                .004,.011,"tie",hint=(0,0,1),square=True)
        m.sweep([(s*.009,1.035,-.147),(s*.021,.986,-.16),(s*.029,.918,-.158),
                 (s*.040,.837+s*.008,-.153)],.012,.004,"tie",square=True)
    m.loft([circle(0,y,-.15,w,d,8,.65) for y,w,d in
            [(1.022,.012,.01),(1.035,.018,.016),(1.054,.019,.014),(1.058,.012,.011)]],"tie",1.10)
    angle=.27
    rot=V([[cos(angle),0,sin(angle)],[0,1,0],[-sin(angle),0,cos(angle)]])
    m.box((.074,1.29,.139),(.086,.048,.011),"iron",rot=rot,front="badge")
    m.box((.074,1.317,.143),(.009,.017,.011),"brass",rot=rot)


def weights(vertices, zones):
    def smooth(lo,hi,v):
        t=np.clip((v-lo)/(hi-lo),0,1)
        return t*t*(3-2*t)

    x,y,z = vertices.T
    w = np.zeros((len(x),9),np.float32)
    # Hand weights never leak onto legs where those parts share a height.
    for side,j in [(1,1),(-1,5)]:
        match = (x*side>0)
        arm = smooth(1.421,1.31,y)*match*(zones=="arm")
        elbow = smooth(1.165,1.068,y)
        w[:,j+2] = arm*(1.-elbow)
        w[:,j+3] = arm*elbow + match*(zones=="hand")
        leg = smooth(.901,.784,y)*match*(zones=="leg")
        knee = smooth(.549,.428,y)
        w[:,j] = leg*(1-knee)
        w[:,j+1] = leg*knee
        # Share the uncut hem between thighs, taper to the fixed waistband.
        w[:,j] += smooth(.971,.625,y)*smooth(-.104,.104,side*x)*(zones=="apron")
    w[:,0]=np.maximum(0,1.-w.sum(axis=1))
    joints=np.argsort(-w,axis=1)[:,:4].astype(np.uint16)
    vals=np.take_along_axis(w,joints,axis=1)
    return joints, vals/vals.sum(axis=1,keepdims=True)


def unpack(m):
    pos = V(m.verts)
    ids = V([f[:3] for f in m.faces])
    tri = pos[ids]
    normals = np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0])
    area = np.linalg.norm(normals,axis=1)
    normals /= area[:,None]
    adjacent = [[] for _ in pos]
    for i, face in enumerate(ids):
        for vi in face:
            adjacent[vi].append(i)
    zones = np.empty(len(pos),dtype="U6")
    colored = V(m.vcolor)
    # Mild baked contact shading at clothing overlaps and in the folds.
    vert_normal=np.zeros_like(pos)
    for j in range(3):
        np.add.at(vert_normal,ids[:,j],normals*np.sqrt(area[:,None]))
    vert_normal /= np.maximum(np.linalg.norm(vert_normal,axis=1)[:,None],1e-12)
    from scipy.spatial import cKDTree
    near=cKDTree(pos).query_ball_point(pos,.077)
    for i,neighbors in enumerate(near):
        delta=pos[neighbors]-pos[i]
        d=np.maximum(.0001,np.linalg.norm(delta,axis=1))
        blockers=np.maximum(0,delta@vert_normal[i]/d-.1)*(1-d/.077)**2
        colored[i]*=max(.65,1-.39*np.sqrt(np.sum(blockers**2)/max(1,len(d)/12)))

    records = {}
    index = []
    coords = []
    for i, face in enumerate(m.faces):
        surface, zone = m.parts[face[-1]]
        smooth, threshold = {
            "face":(.94,.38), "skin":(.75,.51), "polo_plain":(.42,.58),
            "trousers":(.35,.53), "apron":(.54,.5), "pocket":(.66,.56),
            "hair":(.28,.54),"leather":(.55,.63)
        }.get(surface,(.23,.67))
        for v,uv in zip(face[:3],face[3:6]):
            zones[v] = zone
            group = adjacent[v]
            ns=normals[group]
            alignment=ns@normals[i]
            avg=(ns*(np.sqrt(area[group])*(alignment>threshold))[:,None]).sum(axis=0)
            # Weld coplanar faces, soft features and near-flat bends.
            blend=1. if surface in ("face","skin") or alignment.min()>.94 else smooth
            n=unit(normals[i]*(1.-blend)+blend*unit(avg))
            if surface=="face":
                x,y,z=pos[v]
                # Continue the painted cheek around the jaw without projecting
                # the eyes or lips onto the hidden back of the skull.
                if tri[i,:,2].mean()<.015:
                    x=(1 if tri[i,:,0].mean()>=0 else -1)*max(.079,abs(x))
                uv=base.px_uv("face",.5+x/.214,.5+(1.615-y)/.25,8.)
            if surface in COLORS:
                # Uniform swatches need a single sample. Retain the badge face.
                if surface!="iron":
                    uv=base.px_uv(surface,.5,.5)
            key=v,*n.round(5),*uv
            if key not in records:
                records[key]=len(coords)
                coords.append([*pos[v],*n,*uv,*colored[v],v])
            index.append(records[key])
    arr=V(coords,np.float32)
    joints, skin=weights(arr[:,:3],zones[arr[:,11].astype(int)])
    return {"POSITION":arr[:,:3],"NORMAL":arr[:,3:6],"TEXCOORD_0":arr[:,6:8],
            "COLOR_0":np.uint8(np.round(np.clip(arr[:,8:11],0,1)**2.2*255)),
            "JOINTS_0":joints, "WEIGHTS_0":skin}, V(index,np.uint16)


def export(m):
    # Preserve original joint names, hierarchy, material and texture sampler.
    doc=m.source.doc
    attr, idx=unpack(m)
    doc["asset"]["generator"]="Intropia / Pipeline/polish_cafe_staff.py"
    doc["asset"]["extras"].update(style="Tailored low-poly barista",pose="Relaxed A-pose, soles at Y=0")
    doc["meshes"][0]["name"]="CafeStaffPolished"
    data=bytearray()
    views, acc=[],[]
    doc["bufferViews"]=views
    doc["accessors"]=acc

    def view(raw,target=0):
        data.extend(bytes(-len(data)%4))
        views.append(dict(buffer=0,byteOffset=len(data),byteLength=len(raw)))
        if target:
            views[-1]["target"]=target
        data.extend(raw)
        return len(views)-1

    def pack(a,kind,target=0):
        obj=dict(bufferView=view(a.tobytes(),target),count=len(a),type=kind,
                 componentType={"uint16":5123,"uint8":5121,"float32":5126}[str(a.dtype)])
        if kind=="VEC3":
            obj.update(min=a.min(axis=0).tolist(),max=a.max(axis=0).tolist())
        if a.dtype==np.uint8:
            obj["normalized"]=True
        acc.append(obj)
        return len(acc)-1

    prim=doc["meshes"][0]["primitives"][0]
    # Four-byte colour stride is required for GPU vertex attributes.
    attr["COLOR_0"]=np.c_[attr["COLOR_0"],np.full(len(attr["POSITION"]),255,np.uint8)]
    assert len(attr["POSITION"])<65536
    prim["attributes"]={k:pack(a,"VEC"+str(a.shape[1]),34962) for k,a in attr.items()}
    prim["indices"]=pack(idx,"SCALAR",34963)
    inverse=np.tile(np.eye(4,dtype=np.float32),(9,1,1))
    for side,j in [(1,1),(-1,5)]:
        centers=V([[.093,.85,-.006],[.119,.495,.003],[.196,1.36,-.013],m.elbow])*[side,1,1]
        for k,c in enumerate(centers):
            doc["nodes"][j+k]["translation"]=(c-centers[k-1] if k%2 else c).tolist()
            inverse[j+k,3,:3]=-c
    doc["skins"][0]["inverseBindMatrices"]=pack(inverse,"MAT4")
    png=io.BytesIO()
    fabric(m.source.atlas).save(png,format="PNG")
    doc["images"][0]["bufferView"]=view(png.getvalue())
    data.extend(bytes(-len(data)%4))
    doc["buffers"]=[{"byteLength":len(data)}]
    header=json.dumps(doc,separators=(",",":")).encode()
    header+=b" "*(-len(header)%4)
    DEST.mkdir(parents=True,exist_ok=True)
    GLB.write_bytes(struct.pack("<4sIII4s",b"glTF",2,28+len(header)+len(data),len(header),b"JSON")+
                    header+struct.pack("<I4s",len(data),b"BIN\x00")+data)
    GLB.with_name(GLB.stem+"_atlas.png").write_bytes(png.getvalue())
    print(GLB,GLB.stat().st_size,"bytes")


def verify_export():
    doc, a, atlas = load_glb(GLB)
    assert atlas.size==(1024,1024)
    assert all(np.isfinite(v).all() for v in a.values())
    assert np.allclose(np.linalg.norm(a["NORMAL"],axis=1),1.,atol=1e-5)
    assert np.allclose(a["WEIGHTS_0"].sum(axis=1),1.)
    assert np.all(a["WEIGHTS_0"]>=0) and a["JOINTS_0"].max()<9
    assert len(a["POSITION"])<65536 and a["indices"].max()<len(a["POSITION"])
    assert 0. <= a["TEXCOORD_0"].min() <= a["TEXCOORD_0"].max() <= 1.
    pose=np.tile(np.eye(4),(9,1,1))
    for j,node in enumerate(doc["nodes"][:9]):
        pose[j,:3,3]+=node["translation"]
        assert np.allclose(pose[j]@a["bind"][j].T,np.eye(4),atol=1e-6)
        for child in node.get("children",[]):
            pose[child]=pose[j]
    p=a["POSITION"]
    for s,j in [(1,4),(-1,8)]:
        hand=(s*p[:,0]>.32)&(p[:,1]<.90)
        assert hand.any() and np.all(a["JOINTS_0"][hand,0]==j)
    print("Verified exported rig, hand weights, normals and UVs")


def main():
    model=Tailor(Source())
    # MeshBuilder maps pattern coordinates via its shared region table.
    before=base.ATLAS
    base.ATLAS=RECT
    try:
        sculpt(model)
        shirt(model)
        for side in SIDES:
            arms(model,side)
        trousers(model)
        apron(model)
        stats=base.verify_manifold(model)
        print(stats)
        assert not any(stats[k] for k in ("boundary_edges","non_manifold_edges","winding_conflicts"))
        export(model)
        verify_export()
    finally:
        base.ATLAS=before


if __name__ == "__main__":
    main()

