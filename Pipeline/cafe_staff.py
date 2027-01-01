"""Generate the Intropia Male Cafe Staff NPC (barista) as a clean, manifold,
flat-shaded low-poly glTF 2.0 (.glb) with a single 1024x1024 diffuse atlas
and an Intropia-compatible 9-bone skeleton (Y-up, +Z front, ~3,000-3,300 tris).

Usage:
    python Pipeline/cafe_staff.py
Outputs:
    Game/assets/Characters/cafe_staff.glb
    Game/assets/Characters/cafe_staff_atlas.png
"""
from __future__ import annotations
import io
import json
import math
import struct
from collections import Counter
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
OUT_DIR = ROOT / "Game/assets/Characters"
OUT_GLB = OUT_DIR / "cafe_staff.glb"
OUT_ATLAS = OUT_DIR / "cafe_staff_atlas.png"

# Atlas UV rectangles in pixels (x0, y0, x1, y1) inside 1024x1024 (top-left origin).
ATLAS = {
    "face":       (0,   0,   512, 512),
    "hair":       (512, 0,   1024, 256),
    "skin":       (512, 256, 1024, 512),
    "apron":      (0,   512, 512, 768),
    "polo":       (512, 512, 768, 768),   # front torso with placket & buttons
    "polo_plain": (768, 512, 1024, 768),  # plain cream knit for sleeves, collar & back
    "trousers":   (0,   768, 512, 1024),
    "shoes":      (512, 768, 832, 1024),
    "badge":      (832, 768, 1024, 1024),
}


def px_uv(region: str, u: float, v: float, pad: float = 4.0) -> tuple[float, float]:
    """Map local (u,v) in [0,1] into the 1024x1024 atlas with safe bleed padding."""
    x0, y0, x1, y1 = ATLAS[region]
    uu = (x0 + pad + np.clip(u, 0.0, 1.0) * (x1 - x0 - 2.0 * pad)) / 1024.0
    vv = (y0 + pad + np.clip(v, 0.0, 1.0) * (y1 - y0 - 2.0 * pad)) / 1024.0
    return (float(uu), float(vv))


def _noise(w: int, h: int, seed: int, scale: float = 1.0, blur: float = 1.0) -> np.ndarray:
    rng = np.random.default_rng(seed)
    n = rng.standard_normal((h, w)).astype(np.float32) * scale
    if blur > 0:
        im = Image.fromarray(np.clip(128 + n * 40, 0, 255).astype(np.uint8))
        im = im.filter(ImageFilter.GaussianBlur(blur))
        n = (np.asarray(im, dtype=np.float32) - 128.0) / 40.0
    return n


def build_atlas() -> Image.Image:
    """Paint a crisp stylized 1024x1024 diffuse atlas matching Intropia's aesthetic."""
    img = Image.new("RGB", (1024, 1024), (186, 134, 98))
    draw = ImageDraw.Draw(img)

    # --- 1. FACE (0..512, 0..512): u=0..1 wraps right->back->left->front->right; v=0 top, 1 chin ---
    # We map face cylindrically: u=0.5 is dead front (+Z), u=0.25 right side, u=0.75 left side.
    x0, y0, x1, y1 = ATLAS["face"]
    fw, fh = x1 - x0, y1 - y0
    yy, xx = np.mgrid[0:fh, 0:fw].astype(np.float32)
    u = xx / fw
    v = yy / fh
    # Warm South Asian skin tone base with subtle vertical & cheek lighting
    base_skin = np.array([204.0, 146.0, 106.0], dtype=np.float32)
    n = _noise(fw, fh, 11, 0.9, 2.5)[..., None]
    skin = np.broadcast_to(base_skin, (fh, fw, 3)).copy() + n * 5.0
    # Warm forehead/cheek lift and subtle jaw/under-chin AO
    front_mask = np.exp(-((u - 0.5) / 0.24) ** 2)
    skin += front_mask[..., None] * np.exp(-((v - 0.44) / 0.20) ** 2)[..., None] * np.array([16, 10, 6])
    skin -= np.clip((v - 0.72) / 0.28, 0, 1)[..., None] * np.array([26, 22, 18])
    # Soft cheek warmth
    for cu in (0.405, 0.595):
        blush = np.exp(-((u - cu) / 0.055) ** 2 - ((v - 0.585) / 0.055) ** 2)
        skin += blush[..., None] * np.array([15, -5, -8])
    # Subtle under-brow and nose bridge side shadows
    nose_side = (np.exp(-((u - 0.468) / 0.015) ** 2) + np.exp(-((u - 0.532) / 0.015) ** 2)) * np.exp(-((v - 0.53) / 0.085) ** 2)
    skin -= nose_side[..., None] * np.array([18, 16, 14])
    face_im = Image.fromarray(np.clip(skin, 0, 255).astype(np.uint8))
    fd = ImageDraw.Draw(face_im)

    # Back/side hair nape blend (wraps u < 0.24 and u > 0.76, plus upper forehead v < 0.23)
    hair_dark = (42, 30, 24)
    hair_mid = (58, 43, 35)
    fd.rectangle([0, 0, fw, int(fh * 0.22)], fill=hair_dark)
    # Soft arched forehead hairline at front (centered u=0.5)
    fd.polygon([(0, int(fh * 0.20)), (int(fw * 0.24), int(fh * 0.20)), (int(fw * 0.30), int(fh * 0.30)),
                (int(fw * 0.36), int(fh * 0.22)), (int(fw * 0.50), int(fh * 0.21)),
                (int(fw * 0.64), int(fh * 0.22)), (int(fw * 0.70), int(fh * 0.30)),
                (int(fw * 0.76), int(fh * 0.20)), (fw, int(fh * 0.20)),
                (fw, 0), (0, 0)], fill=hair_dark)
    # Back of head hair reaching nape (v up to 0.78 on u near 0 and 1)
    fd.rectangle([0, 0, int(fw * 0.21), int(fh * 0.72)], fill=hair_dark)
    fd.rectangle([int(fw * 0.79), 0, fw, int(fh * 0.72)], fill=hair_dark)
    # Sideburns descending slightly at u~0.24 and u~0.76
    fd.polygon([(int(fw * 0.21), int(fh * 0.22)), (int(fw * 0.285), int(fh * 0.26)),
                (int(fw * 0.275), int(fh * 0.53)), (int(fw * 0.21), int(fh * 0.56))], fill=hair_mid)
    fd.polygon([(int(fw * 0.79), int(fh * 0.22)), (int(fw * 0.715), int(fh * 0.26)),
                (int(fw * 0.725), int(fh * 0.53)), (int(fw * 0.79), int(fh * 0.56))], fill=hair_mid)

    # Stylized eyebrows (friendly slightly arched South Asian brows)
    for side in (-1, 1):
        cx = fw * (0.5 + side * 0.082)
        pts = [
            (cx - side * 26, fh * 0.405),
            (cx - side * 6,  fh * 0.382),
            (cx + side * 26, fh * 0.398),
            (cx + side * 24, fh * 0.415),
            (cx - side * 4,  fh * 0.404),
            (cx - side * 26, fh * 0.421),
        ]
        fd.polygon(pts, fill=(38, 26, 21))

    # Eyes (crisp friendly stylized dark brown irises with subtle sclera & catchlights)
    for side in (-1, 1):
        ex = int(fw * (0.5 + side * 0.078))
        ey = int(fh * 0.468)
        # Upper lid crease
        fd.arc([ex - 24, ey - 17, ex + 24, ey + 15], 190, 350, fill=(92, 58, 42), width=3)
        # Sclera almond
        fd.polygon([(ex - 21, ey + 1), (ex - 9, ey - 9), (ex + 9, ey - 9),
                    (ex + 21, ey + 1), (ex + 10, ey + 8), (ex - 10, ey + 8)], fill=(238, 232, 224))
        # Upper lash line
        fd.line([(ex - 22, ey + 1), (ex - 10, ey - 10), (ex + 10, ey - 10), (ex + 22, ey + 1)], fill=(30, 20, 16), width=5)
        # Warm dark brown iris + pupil + highlight
        fd.ellipse([ex - 10, ey - 9, ex + 10, ey + 9], fill=(64, 38, 24))
        fd.ellipse([ex - 5, ey - 5, ex + 5, ey + 5], fill=(22, 14, 12))
        fd.ellipse([ex - 5, ey - 7, ex - 1, ey - 3], fill=(250, 248, 242))

    # Subtle nostrils + warm nose tip highlight
    fd.ellipse([int(fw * 0.480), int(fh * 0.602), int(fw * 0.495), int(fh * 0.614)], fill=(122, 76, 54))
    fd.ellipse([int(fw * 0.505), int(fh * 0.602), int(fw * 0.520), int(fh * 0.614)], fill=(122, 76, 54))
    fd.ellipse([int(fw * 0.485), int(fh * 0.562), int(fw * 0.515), int(fh * 0.592)], fill=(220, 164, 124))

    # Friendly neutral closed-mouth smile (clean-shaven)
    mx, my = int(fw * 0.50), int(fh * 0.708)
    fd.polygon([(mx - 31, my - 3), (mx - 12, my - 8), (mx, my - 6), (mx + 12, my - 8),
                (mx + 31, my - 3), (mx + 12, my + 12), (mx, my + 14), (mx - 12, my + 12)], fill=(168, 102, 82))
    fd.line([(mx - 31, my - 3), (mx - 12, my + 2), (mx, my + 3), (mx + 12, my + 2), (mx + 31, my - 3)],
            fill=(102, 54, 42), width=3)
    fd.ellipse([mx - 10, my + 6, mx + 10, my + 12], fill=(196, 128, 104))
    img.paste(face_im, (x0, y0))

    # --- 2. HAIR (512..1024, 0..256) ---
    x0, y0, x1, y1 = ATLAS["hair"]
    hw, hh = x1 - x0, y1 - y0
    yy, xx = np.mgrid[0:hh, 0:hw].astype(np.float32)
    u, v = xx / hw, yy / hh
    streaks = np.sin(u * 90.0 + _noise(hw, hh, 22, 0.8, 3.0) * 1.4) * 5.0
    hair = np.zeros((hh, hw, 3), dtype=np.float32)
    hair[..., 0] = 47.0 + streaks + (1.0 - v) * 12.0
    hair[..., 1] = 35.0 + streaks * 0.8 + (1.0 - v) * 9.0
    hair[..., 2] = 29.0 + streaks * 0.65 + (1.0 - v) * 7.0
    # Subtle side-part crown highlight band
    part = np.exp(-((v - 0.34) / 0.12) ** 2) * np.exp(-((u - 0.36) / 0.30) ** 2)
    hair += part[..., None] * np.array([18, 15, 13])
    # Clean part line
    hair_im = Image.fromarray(np.clip(hair, 0, 255).astype(np.uint8))
    hd = ImageDraw.Draw(hair_im)
    hd.line([(int(hw * 0.28), int(hh * 0.12)), (int(hw * 0.32), int(hh * 0.82))], fill=(30, 21, 17), width=5)
    img.paste(hair_im, (x0, y0))

    # --- 3. SKIN (512..1024, 256..512) — arms, hands, neck, ears ---
    x0, y0, x1, y1 = ATLAS["skin"]
    sw, sh = x1 - x0, y1 - y0
    yy, xx = np.mgrid[0:sh, 0:sw].astype(np.float32)
    u, v = xx / sw, yy / sh
    sn = _noise(sw, sh, 33, 0.8, 2.0)[..., None]
    sk = np.zeros((sh, sw, 3), dtype=np.float32)
    sk[..., 0] = 200.0 - 18.0 * v
    sk[..., 1] = 142.0 - 16.0 * v
    sk[..., 2] = 102.0 - 12.0 * v
    sk += sn * 4.5
    # Subtle knuckle/fingertip warmth along bottom strip
    sk -= np.exp(-((v - 0.88) / 0.08) ** 2)[..., None] * np.array([6, 12, 10])
    img.paste(Image.fromarray(np.clip(sk, 0, 255).astype(np.uint8)), (x0, y0))

    # --- 4. APRON CANVAS (0..512, 512..768) ---
    x0, y0, x1, y1 = ATLAS["apron"]
    aw, ah = x1 - x0, y1 - y0
    yy, xx = np.mgrid[0:ah, 0:aw].astype(np.float32)
    u, v = xx / aw, yy / ah
    weave = (np.sin(xx * 1.6) * 1.8 + np.sin(yy * 1.6) * 1.8)
    an = _noise(aw, ah, 44, 1.0, 2.2) * 5.0
    ap = np.zeros((ah, ah if False else aw, 3), dtype=np.float32)
    ap = np.zeros((ah, aw, 3), dtype=np.float32)
    # Rich dark coffee-brown canvas matching the turnaround sheet
    ap[..., 0] = 104.0 - 16.0 * v + weave + an
    ap[..., 1] = 74.0  - 13.0 * v + weave * 0.75 + an * 0.8
    ap[..., 2] = 56.0  - 10.0 * v + weave * 0.6 + an * 0.6
    # Subtle waist crease & vertical drape folds
    folds = np.sin(u * math.pi * 6.0) * 4.0 * np.clip((v - 0.35) / 0.65, 0, 1)
    ap += folds[..., None] * np.array([1.0, 0.8, 0.65])
    ap -= np.exp(-((v - 0.38) / 0.04) ** 2)[..., None] * np.array([12, 10, 8])
    ap_im = Image.fromarray(np.clip(ap, 0, 255).astype(np.uint8))
    ad = ImageDraw.Draw(ap_im)
    # Subtle light brown top-stitching along borders (pocket/hem detail)
    ad.line([(8, 12), (aw - 8, 12)], fill=(138, 104, 78), width=3)
    ad.line([(8, ah - 16), (aw - 8, ah - 16)], fill=(132, 99, 74), width=3)
    ad.line([(12, 8), (12, ah - 8)], fill=(128, 95, 70), width=2)
    ad.line([(aw - 12, 8), (aw - 12, ah - 8)], fill=(128, 95, 70), width=2)
    img.paste(ap_im, (x0, y0))

    # --- 5. CREAM POLO SHIRT (512..768 front placket, 768..1024 plain knit for sleeves/collar) ---
    x0, y0, x1, y1 = 512, 512, 1024, 768
    pw, ph = x1 - x0, y1 - y0
    yy, xx = np.mgrid[0:ph, 0:pw].astype(np.float32)
    u, v = xx / pw, yy / ph
    knit = (np.sin(xx * 2.1) * np.cos(yy * 2.1)) * 2.0
    pn = _noise(pw, ph, 55, 0.9, 2.0) * 3.5
    pl = np.zeros((ph, pw, 3), dtype=np.float32)
    pl[..., 0] = 228.0 - 16.0 * v + knit + pn
    pl[..., 1] = 213.0 - 16.0 * v + knit + pn * 0.95
    pl[..., 2] = 186.0 - 15.0 * v + knit + pn * 0.85
    # Under-collar soft ambient occlusion
    pl -= np.exp(-(v / 0.08) ** 2)[..., None] * np.array([14, 14, 12])
    polo_im = Image.fromarray(np.clip(pl, 0, 255).astype(np.uint8))
    pd = ImageDraw.Draw(polo_im)
    # Front placket & 2 neat buttons strictly inside the LEFT half (polo: x=512..768, center=128)
    cx = 128
    pd.rectangle([cx - 8, 6, cx + 8, int(ph * 0.44)], fill=(214, 198, 170), outline=(176, 158, 132), width=2)
    for by in (int(ph * 0.16), int(ph * 0.31)):
        pd.ellipse([cx - 4, by - 4, cx + 4, by + 4], fill=(116, 92, 70))
    # Sleeve / shirt bottom hem stitch across both halves
    pd.line([(6, ph - 14), (pw - 6, ph - 14)], fill=(192, 175, 148), width=3)
    img.paste(polo_im, (x0, y0))

    # --- 6. WORK TROUSERS (0..512, 768..1024) ---
    x0, y0, x1, y1 = ATLAS["trousers"]
    tw, th = x1 - x0, y1 - y0
    yy, xx = np.mgrid[0:th, 0:tw].astype(np.float32)
    u, v = xx / tw, yy / th
    twill = np.sin((xx + yy) * 1.4) * 1.6
    tn = _noise(tw, th, 66, 0.9, 2.0) * 4.0
    tr = np.zeros((th, tw, 3), dtype=np.float32)
    tr[..., 0] = 68.0 - 10.0 * v + twill + tn
    tr[..., 1] = 61.0 - 10.0 * v + twill + tn * 0.9
    tr[..., 2] = 55.0 - 8.0  * v + twill + tn * 0.85
    # Subtle knee highlight and cuff seam
    tr += np.exp(-((v - 0.52) / 0.10) ** 2)[..., None] * np.array([8, 7, 6])
    tr_im = Image.fromarray(np.clip(tr, 0, 255).astype(np.uint8))
    td = ImageDraw.Draw(tr_im)
    td.line([(0, th - 18), (tw, th - 18)], fill=(48, 42, 38), width=4)
    img.paste(tr_im, (x0, y0))

    # --- 7. WORK SHOES / LACE-UP BOOTS (512..832, 768..1024) ---
    x0, y0, x1, y1 = ATLAS["shoes"]
    bw, bh = x1 - x0, y1 - y0
    yy, xx = np.mgrid[0:bh, 0:bw].astype(np.float32)
    u, v = xx / bw, yy / bh
    bn = _noise(bw, bh, 77, 0.9, 1.8) * 4.5
    sh = np.zeros((bh, bw, 3), dtype=np.float32)
    sh[..., 0] = 92.0 - 14.0 * v + bn
    sh[..., 1] = 64.0 - 10.0 * v + bn * 0.8
    sh[..., 2] = 46.0 - 8.0  * v + bn * 0.65
    # Subtle toe polish highlight
    sh += np.exp(-((v - 0.45) / 0.20) ** 2)[..., None] * np.array([12, 8, 6])
    sh_im = Image.fromarray(np.clip(sh, 0, 255).astype(np.uint8))
    sd = ImageDraw.Draw(sh_im)
    # Dark rubber sole band along bottom edge (v > 0.78)
    sd.rectangle([0, int(bh * 0.78), bw, bh], fill=(44, 34, 29))
    sd.line([(0, int(bh * 0.78)), (bw, int(bh * 0.78))], fill=(120, 88, 64), width=3)
    # Painted laces near center vamp (u=0.5, v=0.22..0.52)
    lcx = int(bw * 0.5)
    for ly in range(int(bh * 0.24), int(bh * 0.54), 16):
        sd.line([(lcx - 26, ly), (lcx + 26, ly + 8)], fill=(48, 33, 25), width=4)
        sd.line([(lcx + 26, ly), (lcx - 26, ly + 8)], fill=(48, 33, 25), width=4)
    img.paste(sh_im, (x0, y0))

    # --- 8. STAFF NAME BADGE (832..1024, 768..1024) ---
    x0, y0, x1, y1 = ATLAS["badge"]
    nw, nh = x1 - x0, y1 - y0
    bd = Image.new("RGB", (nw, nh), (192, 198, 204))  # brushed silver bezel
    nd = ImageDraw.Draw(bd)
    nd.rectangle([10, 14, nw - 10, nh - 14], fill=(242, 244, 246), outline=(146, 154, 162), width=5)
    # Silver lanyard clip slot near top center
    nd.rounded_rectangle([nw // 2 - 22, 28, nw // 2 + 22, 48], radius=6, fill=(110, 118, 128))
    # Dark header strip + simulated staff name/title bars
    nd.rectangle([28, 86, nw - 28, 116], fill=(64, 52, 46))
    nd.rectangle([38, 140, nw - 54, 162], fill=(124, 118, 116))
    nd.rectangle([38, 180, nw - 84, 196], fill=(168, 164, 160))
    img.paste(bd, (x0, y0))

    return img


class MeshBuilder:
    """Builds clean, watertight, consistently wound manifold geometry."""

    def __init__(self) -> None:
        self.verts: list[np.ndarray] = []
        self.faces: list[tuple[int, int, int, tuple[float, float], tuple[float, float], tuple[float, float], int]] = []
        self.part_id = 0

    def add_v(self, p: tuple[float, float, float] | np.ndarray) -> int:
        self.verts.append(np.asarray(p, dtype=np.float64))
        return len(self.verts) - 1

    def add_tri(self, a: int, b: int, c: int, uva: tuple[float, float], uvb: tuple[float, float], uvc: tuple[float, float]) -> None:
        if a == b or b == c or c == a:
            return
        pa, pb, pc = self.verts[a], self.verts[b], self.verts[c]
        if np.linalg.norm(np.cross(pb - pa, pc - pa)) < 1e-10:
            return
        self.faces.append((a, b, c, uva, uvb, uvc, self.part_id))

    def _fix_winding_closed(self, start_face: int) -> None:
        """Ensure positive signed volume for the sub-shell added since start_face."""
        vol = 0.0
        for f in self.faces[start_face:]:
            pa, pb, pc = self.verts[f[0]], self.verts[f[1]], self.verts[f[2]]
            vol += float(np.dot(pa, np.cross(pb, pc))) / 6.0
        if vol < 0.0:
            for i in range(start_face, len(self.faces)):
                a, b, c, ua, ub, uc, pid = self.faces[i]
                self.faces[i] = (a, c, b, ua, uc, ub, pid)

    def add_closed_loft(
        self,
        rings: list[list[tuple[float, float, float]]],
        region: str,
        v_coords: list[float] | None = None,
        u_shift: float = 0.0,
        flip_uv_u: bool = False,
        cap_bottom: bool = True,
        cap_top: bool = True,
        bottom_region: str | None = None,
        top_region: str | None = None,
        u_front_half: bool = False,
    ) -> None:
        """Create a closed watertight tubular loft through rings of equal count N."""
        start_f = len(self.faces)
        self.part_id += 1
        m = len(rings)
        n = len(rings[0])
        if v_coords is None:
            v_coords = [i / max(1, m - 1) for i in range(m)]

        ids: list[list[int]] = []
        for r in rings:
            ids.append([self.add_v(p) for p in r])

        for ri in range(m - 1):
            v0, v1 = v_coords[ri], v_coords[ri + 1]
            for j in range(n):
                jn = (j + 1) % n
                u0 = (j / n + u_shift) % 1.0
                u1 = ((j + 1) / n + u_shift)
                if u1 > 1.0 and u0 < 1.0:
                    # Keep seam continuous across u=1
                    pass
                if u_front_half:
                    u0 = j / n
                    u1 = (j + 1) / n
                else:
                    u0 = j / n
                    u1 = (j + 1) / n
                if flip_uv_u:
                    u0, u1 = 1.0 - u0, 1.0 - u1
                a, b = ids[ri][j], ids[ri][jn]
                c, d = ids[ri + 1][jn], ids[ri + 1][j]
                ua = px_uv(region, u0, v0)
                ub = px_uv(region, u1, v0)
                uc = px_uv(region, u1, v1)
                ud = px_uv(region, u0, v1)
                self.add_tri(a, b, c, ua, ub, uc)
                self.add_tri(a, c, d, ua, uc, ud)

        if cap_bottom:
            breg = bottom_region or region
            center = np.mean(np.array(rings[0]), axis=0)
            cid = self.add_v(center)
            uvc = px_uv(breg, 0.5, 0.96)
            for j in range(n):
                jn = (j + 1) % n
                ua = px_uv(breg, j / n, 0.98)
                ub = px_uv(breg, (j + 1) / n, 0.98)
                self.add_tri(cid, ids[0][jn], ids[0][j], uvc, ub, ua)

        if cap_top:
            treg = top_region or region
            center = np.mean(np.array(rings[-1]), axis=0)
            cid = self.add_v(center)
            uvc = px_uv(treg, 0.5, 0.04)
            for j in range(n):
                jn = (j + 1) % n
                ua = px_uv(treg, j / n, 0.02)
                ub = px_uv(treg, (j + 1) / n, 0.02)
                self.add_tri(cid, ids[-1][j], ids[-1][jn], uvc, ua, ub)

        self._fix_winding_closed(start_f)

    def add_closed_strip(
        self,
        front_grid: list[list[np.ndarray]],
        back_grid: list[list[np.ndarray]],
        region: str,
        front_uv_region: str | None = None,
    ) -> None:
        """Create a closed thick manifold shell from matching R x C front/back grids."""
        start_f = len(self.faces)
        self.part_id += 1
        rows = len(front_grid)
        cols = len(front_grid[0])
        f_reg = front_uv_region or region
        fi = [[self.add_v(p) for p in row] for row in front_grid]
        bi = [[self.add_v(p) for p in row] for row in back_grid]

        # Front face (u left->right, v top->bottom)
        for r in range(rows - 1):
            v0, v1 = r / (rows - 1), (r + 1) / (rows - 1)
            for c in range(cols - 1):
                u0, u1 = c / (cols - 1), (c + 1) / (cols - 1)
                a, b, d, e = fi[r][c], fi[r][c + 1], fi[r + 1][c + 1], fi[r + 1][c]
                ua, ub, ud, ue = px_uv(f_reg, u0, v0), px_uv(f_reg, u1, v0), px_uv(f_reg, u1, v1), px_uv(f_reg, u0, v1)
                self.add_tri(a, e, d, ua, ue, ud)
                self.add_tri(a, d, b, ua, ud, ub)

        # Back face (reversed winding)
        for r in range(rows - 1):
            v0, v1 = r / (rows - 1), (r + 1) / (rows - 1)
            for c in range(cols - 1):
                u0, u1 = c / (cols - 1), (c + 1) / (cols - 1)
                a, b, d, e = bi[r][c], bi[r][c + 1], bi[r + 1][c + 1], bi[r + 1][c]
                ua, ub, ud, ue = px_uv(region, u0, v0), px_uv(region, u1, v0), px_uv(region, u1, v1), px_uv(region, u0, v1)
                self.add_tri(a, b, d, ua, ub, ud)
                self.add_tri(a, d, e, ua, ud, ue)

        # Perimeter border stitching (top, bottom, left, right)
        for c in range(cols - 1):
            u0, u1 = c / (cols - 1), (c + 1) / (cols - 1)
            # Top edge (r=0)
            self.add_tri(fi[0][c], fi[0][c + 1], bi[0][c + 1], px_uv(region, u0, 0.02), px_uv(region, u1, 0.02), px_uv(region, u1, 0.06))
            self.add_tri(fi[0][c], bi[0][c + 1], bi[0][c], px_uv(region, u0, 0.02), px_uv(region, u1, 0.06), px_uv(region, u0, 0.06))
            # Bottom edge (r=rows-1)
            rr = rows - 1
            self.add_tri(fi[rr][c + 1], fi[rr][c], bi[rr][c], px_uv(region, u1, 0.98), px_uv(region, u0, 0.98), px_uv(region, u0, 0.94))
            self.add_tri(fi[rr][c + 1], bi[rr][c], bi[rr][c + 1], px_uv(region, u1, 0.98), px_uv(region, u0, 0.94), px_uv(region, u1, 0.94))
        for r in range(rows - 1):
            v0, v1 = r / (rows - 1), (r + 1) / (rows - 1)
            # Left edge (c=0)
            self.add_tri(bi[r][0], bi[r + 1][0], fi[r + 1][0], px_uv(region, 0.02, v0), px_uv(region, 0.02, v1), px_uv(region, 0.06, v1))
            self.add_tri(bi[r][0], fi[r + 1][0], fi[r][0], px_uv(region, 0.02, v0), px_uv(region, 0.06, v1), px_uv(region, 0.06, v0))
            # Right edge (c=cols-1)
            cc = cols - 1
            self.add_tri(fi[r][cc], fi[r + 1][cc], bi[r + 1][cc], px_uv(region, 0.98, v0), px_uv(region, 0.98, v1), px_uv(region, 0.94, v1))
            self.add_tri(fi[r][cc], bi[r + 1][cc], bi[r][cc], px_uv(region, 0.98, v0), px_uv(region, 0.94, v1), px_uv(region, 0.94, v0))

        self._fix_winding_closed(start_f)

    def add_box(self, center: tuple[float, float, float], size: tuple[float, float, float], region: str, rot: np.ndarray | None = None, front_uv: str | None = None) -> None:
        hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
        c = np.asarray(center, dtype=np.float64)
        R = np.eye(3) if rot is None else rot
        pts = [
            c + R @ np.array([-hx, -hy,  hz]),
            c + R @ np.array([ hx, -hy,  hz]),
            c + R @ np.array([ hx,  hy,  hz]),
            c + R @ np.array([-hx,  hy,  hz]),
            c + R @ np.array([-hx, -hy, -hz]),
            c + R @ np.array([ hx, -hy, -hz]),
            c + R @ np.array([ hx,  hy, -hz]),
            c + R @ np.array([-hx,  hy, -hz]),
        ]
        start_f = len(self.faces)
        self.part_id += 1
        vid = [self.add_v(p) for p in pts]
        quads = [
            (0, 1, 2, 3, front_uv or region),  # +Z front
            (5, 4, 7, 6, region),              # -Z back
            (4, 0, 3, 7, region),              # -X right
            (1, 5, 6, 2, region),              # +X left
            (3, 2, 6, 7, region),              # +Y top
            (4, 5, 1, 0, region),              # -Y bottom
        ]
        for a, b, d, e, rg in quads:
            # Map v=0 top, v=1 bottom for front face so badge reads upright
            ua, ub, ud, ue = px_uv(rg, 0.02, 0.98), px_uv(rg, 0.98, 0.98), px_uv(rg, 0.98, 0.02), px_uv(rg, 0.02, 0.02)
            self.add_tri(vid[a], vid[b], vid[d], ua, ub, ud)
            self.add_tri(vid[a], vid[d], vid[e], ua, ud, ue)
        self._fix_winding_closed(start_f)

    def add_closed_ribbon(self, pts: list[np.ndarray], half_w: float, half_t: float, region: str, up_hint: np.ndarray | None = None) -> None:
        """Closed solid rectangular strap lofted along a 3D polyline."""
        n = len(pts)
        rings = []
        hint = np.array([0.0, 1.0, 0.0]) if up_hint is None else up_hint / np.linalg.norm(up_hint)
        for i in range(n):
            if i == 0:
                t = pts[1] - pts[0]
            elif i == n - 1:
                t = pts[-1] - pts[-2]
            else:
                t = pts[i + 1] - pts[i - 1]
            t = t / max(1e-8, np.linalg.norm(t))
            # Side & thickness axes orthonormal to tangent
            h = hint if abs(np.dot(t, hint)) < 0.92 else np.array([0.0, 0.0, 1.0])
            side = np.cross(t, h)
            side = side / max(1e-8, np.linalg.norm(side))
            thick = np.cross(side, t)
            thick = thick / max(1e-8, np.linalg.norm(thick))
            p = pts[i]
            rings.append([
                tuple(p - side * half_w - thick * half_t),
                tuple(p + side * half_w - thick * half_t),
                tuple(p + side * half_w + thick * half_t),
                tuple(p - side * half_w + thick * half_t),
            ])
        self.add_closed_loft(rings, region, cap_bottom=True, cap_top=True)


def ellipse_ring(cx: float, cy: float, cz: float, rx: float, rz: float, n: int, start_angle: float = -math.pi * 0.5, z_bias_front: float = 0.0, z_bias_back: float = 0.0, sq: float = 1.0) -> list[tuple[float, float, float]]:
    """Build an N-point horizontal cross section starting at -Z (u=0 back, u=0.5 front +Z)."""
    ring = []
    for j in range(n):
        ang = start_angle + j * 2.0 * math.pi / n
        ca, sa = math.cos(ang), math.sin(ang)
        # Optional super-ellipse squaring for shoulders, hips, boots
        sx = math.copysign(abs(ca) ** sq, ca)
        sz = math.copysign(abs(sa) ** sq, sa)
        z_off = sz * rz
        if z_off > 0:
            z_off += z_bias_front * (z_off / max(rz, 1e-6))
        else:
            z_off -= z_bias_back * (-z_off / max(rz, 1e-6))
        ring.append((cx + sx * rx, cy, cz + z_off))
    return ring


def rot_z(angle: float) -> np.ndarray:
    c, s = math.cos(angle), math.sin(angle)
    return np.array([[c, -s, 0.0], [s, c, 0.0], [0.0, 0.0, 1.0]])


def build_character() -> MeshBuilder:
    mb = MeshBuilder()

    # =========================================================================
    # 1. TORSO — Cream short-sleeved collared polo shirt (y = 0.85 .. 1.44)
    # =========================================================================
    torso_stations = [
        # (y, cz, rx, rz, front_b, back_b, sq)
        (0.84, -0.005, 0.168, 0.112, 0.000, 0.010, 0.90),  # hip overlap
        (0.92, -0.005, 0.158, 0.106, 0.004, 0.004, 0.90),  # waist under apron tie
        (1.04, -0.006, 0.164, 0.112, 0.008, 0.006, 0.92),  # lower ribcage
        (1.18, -0.008, 0.186, 0.120, 0.012, 0.010, 0.88),  # mid chest
        (1.31, -0.010, 0.212, 0.122, 0.008, 0.012, 0.84),  # broad shoulders / deltoid blend
        (1.385,-0.012, 0.194, 0.104, 0.002, 0.008, 0.82),  # trapezius slope
        (1.440,-0.010, 0.088, 0.076, 0.000, 0.002, 0.95),  # collar base
    ]
    torso_rings = [ellipse_ring(0.0, y, cz, rx, rz, 14, z_bias_front=fb, z_bias_back=bb, sq=sq)
                   for (y, cz, rx, rz, fb, bb, sq) in torso_stations]
    torso_vs = [1.0 - (s[0] - 0.84) / (1.440 - 0.84) for s in torso_stations]
    mb.add_closed_loft(torso_rings, "polo", v_coords=torso_vs)

    # Turned-down polo collar (uses plain knit — clean V-dip at front!)
    c_in_b, c_in_t, c_out_b, c_out_t = [], [], [], []
    cn = 14
    for j in range(cn):
        ang = -math.pi * 0.5 + j * 2.0 * math.pi / cn
        ca, sa = math.cos(ang), math.sin(ang)
        front_dip = 0.046 * max(0.0, sa) ** 3
        c_in_t.append(np.array([ca * 0.068, 1.472 - front_dip, -0.008 + sa * 0.066]))
        c_in_b.append(np.array([ca * 0.076, 1.420 - front_dip * 0.65, -0.008 + sa * 0.074]))
        c_out_t.append(np.array([ca * 0.098, 1.460 - front_dip, -0.008 + sa * 0.094]))
        c_out_b.append(np.array([ca * 0.122, 1.412 - front_dip * 0.75, -0.008 + sa * 0.114]))
    collar_rings = [
        [tuple(p) for p in c_in_b],
        [tuple(p) for p in c_out_b],
        [tuple(p) for p in c_out_t],
        [tuple(p) for p in c_in_t],
    ]
    mb.add_closed_loft(collar_rings, "polo_plain", v_coords=[0.85, 0.72, 0.15, 0.25])

    # =========================================================================
    # 2. NECK, HEAD, EARS & PARTED SHORT HAIR (y = 1.43 .. 1.76)
    # =========================================================================
    neck_rings = [
        ellipse_ring(0.0, 1.420, -0.010, 0.064, 0.062, 10),
        ellipse_ring(0.0, 1.485, -0.006, 0.056, 0.056, 10),
        ellipse_ring(0.0, 1.535,  0.000, 0.054, 0.055, 10),
    ]
    mb.add_closed_loft(neck_rings, "skin", v_coords=[0.8, 0.5, 0.2])

    # Sculpted South Asian male head (14-seg, jaw -> cheeks -> eyes -> brow -> crown)
    head_stations = [
        # (y, cz, rx, rz, front_b, back_b)
        (1.515,  0.010, 0.046, 0.056, 0.022, -0.010),  # chin
        (1.545,  0.008, 0.068, 0.078, 0.024,  0.000),  # jaw / lower cheek
        (1.585,  0.004, 0.082, 0.092, 0.020,  0.006),  # mouth / cheeks
        (1.622,  0.000, 0.086, 0.098, 0.016,  0.012),  # nose / mid-face
        (1.658, -0.002, 0.086, 0.100, 0.014,  0.014),  # eyes / brow ridge
        (1.700, -0.004, 0.084, 0.098, 0.008,  0.012),  # forehead
        (1.732, -0.006, 0.066, 0.080, 0.000,  0.004),  # upper cranium
        (1.748, -0.006, 0.032, 0.040, 0.000,  0.000),  # crown cap
    ]
    head_rings = [ellipse_ring(0.0, y, cz, rx, rz, 14, z_bias_front=fb, z_bias_back=bb, sq=0.92)
                  for (y, cz, rx, rz, fb, bb) in head_stations]
    # Keep front vertex of nose station subtly extruded for crisp stylized profile!
    for j in range(14):
        ang = -math.pi * 0.5 + j * 2.0 * math.pi / 14
        if math.sin(ang) > 0.94:
            x, y, z = head_rings[3][j]
            head_rings[3][j] = (x, y - 0.003, z + 0.018)  # nose tip
            x, y, z = head_rings[4][j]
            head_rings[4][j] = (x, y, z + 0.008)          # nose bridge
    head_vs = [1.0 - (s[0] - 1.515) / (1.748 - 1.515) for s in head_stations]
    mb.add_closed_loft(head_rings, "face", v_coords=head_vs, top_region="hair", bottom_region="skin")

    # Sculpted ears (both sides)
    for side in (-1.0, 1.0):
        mb.add_box((side * 0.089, 1.622, -0.004), (0.022, 0.056, 0.030), "skin",
                   rot=rot_z(side * -0.10))

    # Neat parted low-poly hair shell sitting sleek over cranium & tapered nape
    hair_stations = [
        (1.566, -0.032, 0.080, 0.066, -0.018, 0.006, 0.0),  # neat tapered nape
        (1.610, -0.016, 0.089, 0.089, -0.006, 0.010, 0.0),  # lower back/sides
        (1.662, -0.008, 0.094, 0.102,  0.008, 0.012, 0.0),  # mid hair
        (1.706, -0.002, 0.093, 0.106,  0.020, 0.012, 0.0),  # swept quiff front
        (1.744, -0.004, 0.078, 0.094,  0.014, 0.008, 0.0),  # upper crown
        (1.766, -0.004, 0.042, 0.056,  0.006, 0.004, 0.0),  # hair peak
    ]
    hair_rings = []
    for (y, cz, rx, rz, fb, bb, _) in hair_stations:
        r = ellipse_ring(0.0, y, cz, rx, rz, 14, z_bias_front=fb, z_bias_back=bb, sq=0.90)
        # Keep the hair front open over the face on the bottom 2 rings (pull front points back into skull)
        if y < 1.675:
            new_r = []
            for (x, yy, z) in r:
                if z > 0.025 and y < 1.64:
                    new_r.append((x * 0.90, yy + 0.05, 0.018))
                elif z > 0.055:
                    new_r.append((x * 0.94, yy + 0.028, 0.042))
                else:
                    new_r.append((x, yy, z))
            r = new_r
        # Subtle left-to-right side-part volume asymmetry matching reference
        r = [(x, yy + (0.012 if x > 0.01 and y >= 1.695 and z > 0.01 else 0.0), z) for (x, yy, z) in r]
        hair_rings.append(r)
    mb.add_closed_loft(hair_rings, "hair", v_coords=[0.95, 0.78, 0.56, 0.34, 0.14, 0.02])

    # =========================================================================
    # 3. ARMS (30-degree A-pose from vertical, palms facing inward) & HANDS
    # =========================================================================
    for side in (-1.0, 1.0):  # +1 = character's left arm, -1 = right arm
        sh_piv = np.array([side * 0.184, 1.326, -0.012])
        # 30 degrees outward from vertical (-Y), exact A-pose per prompt
        ang = math.radians(30.0)
        axis = np.array([side * math.sin(ang), -math.cos(ang), 0.0])
        out_n = np.array([side * math.cos(ang), math.sin(ang), 0.0])
        fwd = np.array([0.0, 0.0, 1.0])

        def arm_ring(dist: float, r_out: float, r_z: float, n: int = 10, z_shift: float = 0.0, o_shift: float = 0.0):
            ctr = sh_piv + axis * dist + fwd * z_shift + out_n * o_shift
            pts = []
            for j in range(n):
                a = -math.pi * 0.5 + j * 2.0 * math.pi / n
                pts.append(tuple(ctr + out_n * (math.cos(a) * r_out) + fwd * (math.sin(a) * r_z)))
            return pts

        # Short polo sleeve tapering smoothly inside shoulder deltoid (plain cream knit!)
        sleeve_rings = [
            arm_ring(-0.045, 0.046, 0.056, 12),
            arm_ring( 0.015, 0.068, 0.074, 12),
            arm_ring( 0.090, 0.068, 0.072, 12),
            arm_ring( 0.175, 0.065, 0.068, 12),
            arm_ring( 0.228, 0.062, 0.064, 12),
        ]
        mb.add_closed_loft(sleeve_rings, "polo_plain", v_coords=[0.12, 0.25, 0.48, 0.78, 0.94])

        # Bare arm from inside sleeve -> elbow -> forearm -> wrist
        bare_rings = [
            arm_ring(0.200, 0.048, 0.050, 10),
            arm_ring(0.295, 0.046, 0.048, 10),  # elbow
            arm_ring(0.375, 0.045, 0.046, 10),  # upper forearm
            arm_ring(0.468, 0.036, 0.039, 10),  # lower forearm
            arm_ring(0.550, 0.027, 0.033, 10),  # wrist
        ]
        mb.add_closed_loft(bare_rings, "skin", v_coords=[0.22, 0.42, 0.56, 0.72, 0.84])

        # Hand: palm facing inward (-side*X), thumb angled forward (+Z)
        hand_rings = [
            arm_ring(0.538, 0.024, 0.035, 10),
            arm_ring(0.595, 0.021, 0.044, 10, z_shift=0.004),
            arm_ring(0.648, 0.017, 0.040, 10, z_shift=0.006),
            arm_ring(0.695, 0.012, 0.028, 10, z_shift=0.006),
            arm_ring(0.716, 0.007, 0.014, 10, z_shift=0.006),
        ]
        mb.add_closed_loft(hand_rings, "skin", v_coords=[0.84, 0.89, 0.93, 0.96, 0.98])

        # Sculpted opposable thumb angled slightly forward & downward
        t0 = sh_piv + axis * 0.575 + fwd * 0.036 - out_n * 0.008
        t1 = t0 + axis * 0.045 + fwd * 0.030 - out_n * 0.010
        t2 = t1 + axis * 0.036 + fwd * 0.014 - out_n * 0.006
        mb.add_closed_ribbon([t0, t1, t2], 0.011, 0.011, "skin", up_hint=out_n)

    # =========================================================================
    # 4. TROUSERS — Dark charcoal-brown straight-fit pants (y = 0.08 .. 0.90)
    # =========================================================================
    pelvis_stations = [
        (0.76, -0.008, 0.168, 0.114, 0.002, 0.018, 0.85),
        (0.84, -0.006, 0.172, 0.116, 0.004, 0.016, 0.86),
        (0.91, -0.006, 0.164, 0.110, 0.004, 0.006, 0.88),
    ]
    pelvis_rings = [ellipse_ring(0.0, y, cz, rx, rz, 14, z_bias_front=fb, z_bias_back=bb, sq=sq)
                    for (y, cz, rx, rz, fb, bb, sq) in pelvis_stations]
    mb.add_closed_loft(pelvis_rings, "trousers", v_coords=[0.28, 0.16, 0.04])

    for side in (-1.0, 1.0):
        lx = side * 0.100
        leg_stations = [
            # (y, x_off, cz, rx, rz)
            (0.080, side * 0.004, -0.006, 0.068, 0.072),  # ankle cuff
            (0.200, side * 0.004, -0.008, 0.070, 0.075),  # lower shin
            (0.350, side * 0.003, -0.012, 0.075, 0.080),  # calf
            (0.495, side * 0.002, -0.004, 0.074, 0.078),  # knee
            (0.640, side * 0.000, -0.006, 0.086, 0.090),  # mid thigh
            (0.790, -side * 0.008, -0.006, 0.094, 0.102), # upper thigh meeting pelvis
            (0.840, -side * 0.012, -0.006, 0.090, 0.098), # tucked into pelvis
        ]
        leg_rings = [ellipse_ring(lx + xo, y, cz, rx, rz, 10, sq=0.92) for (y, xo, cz, rx, rz) in leg_stations]
        leg_vs = [1.0 - (s[0] - 0.08) / (0.84 - 0.08) for s in leg_stations]
        mb.add_closed_loft(leg_rings, "trousers", v_coords=leg_vs)

    # =========================================================================
    # 5. SHOES / LACE-UP WORK BOOTS (feet flat at y = 0.00)
    # =========================================================================
    for side in (-1.0, 1.0):
        sx = side * 0.104
        # Build vertical-to-horizontal boot loft front->heel along Z (flat sole at y=0)
        z_stations = [
            # (z, half_w, y_bot, y_top, x_shift)
            (-0.082, 0.044, 0.000, 0.112, 0.0),         # heel back
            (-0.032, 0.050, 0.000, 0.116, 0.0),         # ankle collar
            ( 0.030, 0.050, 0.000, 0.104, 0.0),         # instep / laces
            ( 0.090, 0.054, 0.000, 0.072, side * 0.002),# ball / vamp
            ( 0.145, 0.048, 0.000, 0.052, side * 0.002),# toe box
            ( 0.178, 0.030, 0.002, 0.034, side * 0.001),# toe tip rounded
        ]
        shoe_rings = []
        sn = 10
        for (zz, hw, yb, yt, xo) in z_stations:
            ym = (yb + yt) * 0.5
            hy = (yt - yb) * 0.5
            pts = []
            for j in range(sn):
                a = -math.pi * 0.5 + j * 2.0 * math.pi / sn
                px = sx + xo + math.cos(a) * hw
                py = ym + math.sin(a) * hy
                # Flatten sole cleanly to y=0.00
                if py < yb + 0.012:
                    py = yb
                pts.append((px, py, zz))
            shoe_rings.append(pts)
        # V coordinate maps upper -> sole bottom for dark rubber band at v>0.78
        shoe_vs = [0.22, 0.28, 0.36, 0.52, 0.68, 0.80]
        mb.add_closed_loft(shoe_rings, "shoes", v_coords=shoe_vs, bottom_region="shoes", top_region="shoes")

    # =========================================================================
    # 6. BARISTA APRON — Bib + wrapped skirt + pouch + neck strap + waist bow
    # =========================================================================
    # Wrapped canvas skirt (y = 0.55 just above knees .. 0.91 waist) + front bib up to y = 1.335
    skirt_rows = 5
    skirt_cols = 13
    s_front: list[list[np.ndarray]] = []
    s_back: list[list[np.ndarray]] = []
    thick = 0.010
    for r in range(skirt_rows):
        t = r / (skirt_rows - 1)  # 0 = waist top (0.915), 1 = knee hem (0.555)
        y = 0.915 - t * 0.360
        rx = 0.178 + t * 0.024
        rz = 0.128 + t * 0.020
        span = math.radians(122.0 + t * 8.0)  # wraps ~244-260 deg around front/sides, open at back!
        row_f, row_b = [], []
        for c in range(skirt_cols):
            u = c / (skirt_cols - 1)
            ang = math.pi * 0.5 + (u - 0.5) * 2.0 * span  # centered at +Z front
            nx, nz = math.cos(ang), math.sin(ang)
            p_in = np.array([nx * rx, y, -0.005 + nz * rz])
            p_out = np.array([nx * (rx + thick), y, -0.005 + nz * (rz + thick)])
            row_f.append(p_out)
            row_b.append(p_in)
        s_front.append(row_f)
        s_back.append(row_b)
    mb.add_closed_strip(s_front, s_back, "apron")

    # Chest Bib (y = 0.910 .. 1.345), sitting cleanly proud over polo chest (zero clip!)
    bib_rows = 6
    bib_cols = 9
    b_front, b_back = [], []
    for r in range(bib_rows):
        t = r / (bib_rows - 1)  # 0 = top chest (1.345), 1 = waist (0.910)
        y = 1.345 - t * 0.435
        half_w = 0.122 + t * 0.058
        z_curve = 0.142 + 0.014 * math.sin(t * math.pi) - 0.014 * (t ** 2)
        row_f, row_b = [], []
        for c in range(bib_cols):
            u = (c / (bib_cols - 1)) * 2.0 - 1.0  # -1..1
            x = u * half_w
            z_drop = (u * u) * (0.024 + t * 0.058)
            row_f.append(np.array([x, y, z_curve - z_drop + thick]))
            row_b.append(np.array([x, y, z_curve - z_drop]))
        b_front.append(row_f)
        b_back.append(row_b)
    mb.add_closed_strip(b_front, b_back, "apron")

    # Front Pouch Pocket (solid beveled box centered on apron skirt)
    p_front, p_back = [], []
    for r in range(3):
        t = r / 2.0
        y = 0.855 - t * 0.190
        rf, rb = [], []
        for c in range(5):
            u = (c / 4.0) * 2.0 - 1.0
            x = u * 0.105
            z_base = 0.146 + t * 0.008 - (u * u) * 0.022
            rf.append(np.array([x, y, z_base + 0.014]))
            rb.append(np.array([x, y, z_base - 0.004]))
        p_front.append(rf)
        p_back.append(rb)
    mb.add_closed_strip(p_front, p_back, "apron")

    # Apron Neck Strap (anchored firmly inside bib top corners, arching behind collar)
    neck_pts = [
        np.array([-0.114, 1.320,  0.126]),
        np.array([-0.110, 1.385,  0.078]),
        np.array([-0.100, 1.438,  0.012]),
        np.array([-0.088, 1.454, -0.068]),
        np.array([ 0.000, 1.444, -0.098]),
        np.array([ 0.088, 1.454, -0.068]),
        np.array([ 0.100, 1.438,  0.012]),
        np.array([ 0.110, 1.385,  0.078]),
        np.array([ 0.114, 1.320,  0.126]),
    ]
    mb.add_closed_ribbon(neck_pts, 0.011, 0.0045, "apron")

    # Apron Waist Tie Band wrapping neatly from skirt back edges to center back knot
    for side in (-1.0, 1.0):
        tie_pts = [
            np.array([side * 0.155, 0.908, -0.062]),
            np.array([side * 0.132, 0.908, -0.104]),
            np.array([side * 0.075, 0.908, -0.124]),
            np.array([0.0,          0.908, -0.132]),
        ]
        mb.add_closed_ribbon(tie_pts, 0.010, 0.0045, "apron")

    # Center lower-back knot + 2 bow loops + 2 hanging ribbon tails (exact back & side views!)
    mb.add_box((0.0, 0.908, -0.136), (0.032, 0.028, 0.020), "apron")
    for side in (-1.0, 1.0):
        loop_pts = [
            np.array([side * 0.010, 0.906, -0.138]),
            np.array([side * 0.048, 0.922, -0.152]),
            np.array([side * 0.074, 0.902, -0.156]),
            np.array([side * 0.044, 0.884, -0.148]),
            np.array([side * 0.010, 0.896, -0.138]),
        ]
        mb.add_closed_ribbon(loop_pts, 0.009, 0.0038, "apron", up_hint=np.array([0.0, 0.0, 1.0]))
        tail_pts = [
            np.array([side * 0.012, 0.896, -0.140]),
            np.array([side * 0.036, 0.828, -0.150]),
            np.array([side * 0.056, 0.742, -0.142]),
        ]
        mb.add_closed_ribbon(tail_pts, 0.010, 0.0035, "apron", up_hint=np.array([0.0, 0.0, 1.0]))

    # =========================================================================
    # 7. STAFF NAME BADGE — Character's upper-left chest (+X, viewer's right)
    # =========================================================================
    mb.add_box((0.076, 1.246, 0.156), (0.064, 0.034, 0.010), "badge",
               rot=rot_z(0.0), front_uv="badge")

    return mb


def verify_manifold(mb: MeshBuilder) -> dict:
    """Verify watertight manifold topology on the welded triangle graph."""
    edge_counts: Counter[tuple[int, int]] = Counter()
    dir_edges: Counter[tuple[int, int]] = Counter()
    for f in mb.faces:
        a, b, c = f[0], f[1], f[2]
        for u, v in ((a, b), (b, c), (c, a)):
            edge_counts[(min(u, v), max(u, v))] += 1
            dir_edges[(u, v)] += 1
    boundary = sum(1 for k, cnt in edge_counts.items() if cnt == 1)
    non_manifold = sum(1 for k, cnt in edge_counts.items() if cnt > 2)
    winding_conflicts = sum(1 for (u, v), cnt in dir_edges.items() if cnt > 1)
    return {
        "triangles": len(mb.faces),
        "vertices_welded": len(mb.verts),
        "edges": len(edge_counts),
        "boundary_edges": boundary,
        "non_manifold_edges": non_manifold,
        "winding_conflicts": winding_conflicts,
    }


def compute_skinning(verts: np.ndarray) -> tuple[np.ndarray, np.ndarray, list[dict], np.ndarray]:
    """Build Intropia's 9-bone skeleton (Root, Left/Right UpLeg/Leg/Arm/ForeArm) and smooth weights."""
    def smooth(x):
        x = np.clip(x, 0.0, 1.0)
        return x * x * (3.0 - 2.0 * x)

    piv = [np.array([0.0, 0.0, 0.0])]
    names = ["Root"]
    parents = [-1]
    ang = math.radians(30.0)
    for side_name, s in (("Left", 1.0), ("Right", -1.0)):
        sh = np.array([s * 0.184, 1.326, -0.012])
        el = sh + np.array([s * math.sin(ang), -math.cos(ang), 0.0]) * 0.295
        pts = [
            np.array([s * 0.100, 0.850, -0.006]),  # UpLeg
            np.array([s * 0.100, 0.495, -0.004]),  # Leg
            sh,                                     # Arm
            el,                                     # ForeArm
        ]
        for label, p in zip(("UpLeg", "Leg", "Arm", "ForeArm"), pts):
            idx = len(piv)
            names.append(side_name + label)
            parents.append(0 if idx % 2 else idx - 1)
            piv.append(p)

    nodes = []
    inv = []
    for j, pos in enumerate(piv):
        trans = pos if j == 0 else pos - piv[parents[j]]
        node = {"name": names[j], "translation": [float(v) for v in trans]}
        kids = [i for i, pr in enumerate(parents) if pr == j]
        if kids:
            node["children"] = kids
        nodes.append(node)
        mat = np.eye(4, dtype=np.float32)
        mat[:3, 3] = -pos.astype(np.float32)
        inv.append(mat.T)

    # Smooth anatomical skin weights for vertices
    x, y = verts[:, 0], verts[:, 1]
    ax = np.abs(x)
    w = np.zeros((len(verts), 9), dtype=np.float32)
    for s, j in ((1.0, 1), (-1.0, 5)):
        side_mask = (s * x > 0.0).astype(np.float32)
        # Only assign leg weights below apron bottom hem or cleanly split trousers/shoes;
        # keep apron torso skirt blending slightly so knees never tear.
        leg = smooth((0.83 - y) / 0.14) * side_mask
        knee = smooth((0.52 - y) / 0.12)
        sh_x = 0.205
        el_dist = (ax - sh_x) * math.sin(ang) + (1.355 - y) * math.cos(ang)
        arm = smooth((ax - 0.19) / 0.05) * smooth((y - 0.65) / 0.20) * smooth((1.44 - y) / 0.06) * side_mask
        elbow = smooth((el_dist - 0.24) / 0.08)
        w[:, j + 0] = leg * (1.0 - knee)
        w[:, j + 1] = leg * knee
        w[:, j + 2] = arm * (1.0 - elbow)
        w[:, j + 3] = arm * elbow
    w[:, 0] = np.clip(1.0 - w.sum(axis=1), 0.0, 1.0)
    # Normalize rows and extract top 4 joints per vertex
    w /= np.maximum(1e-6, w.sum(axis=1, keepdims=True))
    joints = np.argsort(-w, axis=1)[:, :4].astype(np.uint16)
    weights = np.take_along_axis(w, joints, axis=1).astype(np.float32)
    weights /= np.maximum(1e-6, weights.sum(axis=1, keepdims=True))
    return joints, weights, nodes, np.array(inv, dtype=np.float32)


def export_glb(mb: MeshBuilder, atlas: Image.Image, out_glb: Path, out_atlas: Path) -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    atlas.save(out_atlas, format="PNG")

    # Emit crisp flat-shaded triangles (face normal per triangle, exact UV per corner).
    pos_list = []
    nrm_list = []
    uv_list = []
    w_src_verts = []
    for (a, b, c, ua, ub, uc, _pid) in mb.faces:
        pa, pb, pc = mb.verts[a], mb.verts[b], mb.verts[c]
        fn = np.cross(pb - pa, pc - pa)
        mag = np.linalg.norm(fn)
        fn = fn / max(mag, 1e-12)
        for p, uv in ((pa, ua), (pb, ub), (pc, uc)):
            pos_list.append(p)
            nrm_list.append(fn)
            uv_list.append(uv)
            w_src_verts.append(p)

    pos = np.asarray(pos_list, dtype=np.float32)
    nrm = np.asarray(nrm_list, dtype=np.float32)
    uv = np.asarray(uv_list, dtype=np.float32)
    idx = np.arange(len(pos), dtype=np.uint32)
    joints, weights, bone_nodes, ibm = compute_skinning(pos)

    buf = bytearray()
    buffer_views = []
    accessors = []

    def add_bv(raw: bytes, target: int | None = None) -> int:
        pad = (-len(buf)) % 4
        if pad:
            buf.extend(b"\x00" * pad)
        off = len(buf)
        buf.extend(raw)
        bv = {"buffer": 0, "byteOffset": off, "byteLength": len(raw)}
        if target is not None:
            bv["target"] = target
        buffer_views.append(bv)
        return len(buffer_views) - 1

    def add_acc(arr: np.ndarray, acc_type: str, comp_type: int, target: int | None = None) -> int:
        bv_i = add_bv(np.ascontiguousarray(arr).tobytes(), target)
        a = {
            "bufferView": bv_i,
            "componentType": comp_type,
            "count": int(arr.shape[0]),
            "type": acc_type,
        }
        if acc_type == "VEC3":
            a["min"] = [float(v) for v in arr.min(axis=0)]
            a["max"] = [float(v) for v in arr.max(axis=0)]
        accessors.append(a)
        return len(accessors) - 1

    pos_acc = add_acc(pos, "VEC3", 5126, 34962)
    nrm_acc = add_acc(nrm, "VEC3", 5126, 34962)
    uv_acc = add_acc(uv, "VEC2", 5126, 34962)
    jnt_acc = add_acc(joints, "VEC4", 5123, 34962)
    wgt_acc = add_acc(weights, "VEC4", 5126, 34962)
    idx_acc = add_acc(idx, "SCALAR", 5125, 34963)
    ibm_acc = add_acc(ibm, "MAT4", 5126)

    png_buf = io.BytesIO()
    atlas.save(png_buf, format="PNG")
    img_bv = add_bv(png_buf.getvalue())

    nodes = bone_nodes + [{"name": "CafeStaff", "mesh": 0, "skin": 0}]
    gltf = {
        "asset": {
            "version": "2.0",
            "generator": "Intropia Pipeline/cafe_staff.py",
            "extras": {
                "title": "Intropia Male Cafe Staff NPC (Barista)",
                "style": "Low-poly flat-shaded stylized manifold character",
                "pose": "Neutral A-pose (arms 30 deg, palms inward, feet hip-width)",
            },
        },
        "scene": 0,
        "scenes": [{"nodes": [0, 9]}],
        "nodes": nodes,
        "skins": [{"joints": list(range(9)), "skeleton": 0, "inverseBindMatrices": ibm_acc}],
        "meshes": [{
            "name": "CafeStaffMesh",
            "primitives": [{
                "attributes": {
                    "POSITION": pos_acc,
                    "NORMAL": nrm_acc,
                    "TEXCOORD_0": uv_acc,
                    "JOINTS_0": jnt_acc,
                    "WEIGHTS_0": wgt_acc,
                },
                "indices": idx_acc,
                "material": 0,
            }],
        }],
        "materials": [{
            "name": "CafeStaffAtlas",
            "doubleSided": False,
            "pbrMetallicRoughness": {
                "baseColorTexture": {"index": 0},
                "metallicFactor": 0.0,
                "roughnessFactor": 0.88,
            },
        }],
        "textures": [{"source": 0, "sampler": 0}],
        "samplers": [{"magFilter": 9729, "minFilter": 9987, "wrapS": 33071, "wrapT": 33071}],
        "images": [{"bufferView": img_bv, "mimeType": "image/png"}],
        "bufferViews": buffer_views,
        "accessors": accessors,
    }
    bpad = (-len(buf)) % 4
    if bpad:
        buf.extend(b"\x00" * bpad)
    gltf["buffers"] = [{"byteLength": len(buf)}]

    jbytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    jpad = (-len(jbytes)) % 4
    if jpad:
        jbytes += b" " * jpad

    total_len = 12 + 8 + len(jbytes) + 8 + len(buf)
    header = struct.pack("<4sIII4s", b"glTF", 2, total_len, len(jbytes), b"JSON")
    bin_hdr = struct.pack("<I4s", len(buf), b"BIN\x00")
    out_glb.write_bytes(header + jbytes + bin_hdr + bytes(buf))


def main() -> None:
    atlas = build_atlas()
    mb = build_character()
    stats = verify_manifold(mb)
    print("TOPOLOGY_STATS:", json.dumps(stats))
    assert stats["boundary_edges"] == 0, f"Found {stats['boundary_edges']} boundary edges!"
    assert stats["non_manifold_edges"] == 0, f"Found {stats['non_manifold_edges']} non-manifold edges!"
    assert stats["winding_conflicts"] == 0, f"Found {stats['winding_conflicts']} winding conflicts!"
    assert 2500 <= stats["triangles"] <= 3500, f"Triangle count {stats['triangles']} outside 2500-3500!"
    export_glb(mb, atlas, OUT_GLB, OUT_ATLAS)
    print(f"WROTE {OUT_GLB} ({OUT_GLB.stat().st_size / 1024:.1f} KB)")
    print(f"WROTE {OUT_ATLAS} ({OUT_ATLAS.stat().st_size / 1024:.1f} KB)")


if __name__ == "__main__":
    main()
