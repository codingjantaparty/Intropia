"""Generate male_cafestaff.glb from Game/assets/NPCs/man_in_suit2.glb.

Keeps man_in_suit2.glb's exact head, hair, eyebrows, eyes, lips, hands, and
dark brown leather work shoes/soles (converted from cm -> m, Y-up, facing +Z,
ground disc dropped) while replacing his suit jacket, tie, buttons, belt, and
dress shirt with the Intropia Male Cafe Staff / Barista attire:
  - Cream short-sleeved collared polo shirt with folded collar, V-placket & buttons
  - Realistic bare male forearms bridging short sleeves to original hands
  - Straight-fit dark charcoal-brown work trousers down to the shoes
  - Dark brown canvas barista apron (bib, neck strap, knee-length skirt,
    stitched front pouch pocket, silver-and-white name badge on upper-left
    chest, waist ties knotted neatly in a bow with dangling tails at lower back)

Output: Game/assets/NPCs/Cafe/male_cafestaff.glb
"""
from pathlib import Path
import io
import json
import math
import struct
import numpy as np
from PIL import Image, ImageDraw
from scipy.sparse import csr_matrix
from scipy.sparse.csgraph import connected_components

ROOT = Path(r"c:\Users\yash7\Desktop\Intropia")
SRC_GLB = ROOT / "Game/assets/NPCs/man_in_suit2.glb"
OUT_GLB = ROOT / "Game/assets/NPCs/Cafe/male_cafestaff.glb"


# -----------------------------------------------------------------------------
# GLB reader & geometry helpers
# -----------------------------------------------------------------------------
def read_glb(path: Path):
    raw = path.read_bytes()
    magic, ver, _ = struct.unpack_from("<III", raw, 0)
    assert magic == 0x46546C67 and ver == 2
    jlen, jtype = struct.unpack_from("<II", raw, 12)
    assert jtype == 0x4E4F534A
    g = json.loads(raw[20 : 20 + jlen].decode("utf-8"))
    boff = 20 + jlen
    blen, btype = struct.unpack_from("<II", raw, boff)
    assert btype == 0x004E4942
    return g, raw[boff + 8 : boff + 8 + blen]


def read_accessor(g, blob, idx):
    a = g["accessors"][idx]
    bv = g["bufferViews"][a["bufferView"]]
    off = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    cnt = a["count"]
    tmap = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
    cmap = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
    dt = cmap[a["componentType"]]
    k = tmap[a["type"]]
    isz = np.dtype(dt).itemsize * k
    st = bv.get("byteStride", isz)
    if st == isz:
        arr = np.frombuffer(blob, dtype=dt, count=cnt * k, offset=off).reshape(cnt, k).copy()
    else:
        buf = np.frombuffer(blob, dtype=np.uint8, count=st * cnt, offset=off).reshape(cnt, st)
        arr = np.frombuffer(buf[:, :isz].tobytes(), dtype=dt).reshape(cnt, k).copy()
    return arr[:, 0] if k == 1 else arr


def compute_normals(pos, tri):
    n = np.zeros_like(pos, dtype=np.float64)
    p0 = pos[tri[:, 0]].astype(np.float64)
    p1 = pos[tri[:, 1]].astype(np.float64)
    p2 = pos[tri[:, 2]].astype(np.float64)
    fn = np.cross(p1 - p0, p2 - p0)
    np.add.at(n, tri[:, 0], fn)
    np.add.at(n, tri[:, 1], fn)
    np.add.at(n, tri[:, 2], fn)
    ln = np.linalg.norm(n, axis=1, keepdims=True)
    return np.divide(n, np.maximum(ln, 1e-9)).astype(np.float32)


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def filter_tris_by_y(part, min_y=None, max_y=None):
    cy = part["pos"][part["tri"], 1].mean(axis=1)
    mask = np.ones(len(part["tri"]), dtype=bool)
    if min_y is not None:
        mask &= cy >= min_y
    if max_y is not None:
        mask &= cy <= max_y
    kt = part["tri"][mask]
    used, new_idx = np.unique(kt.reshape(-1), return_inverse=True)
    out = {
        "pos": part["pos"][used].astype(np.float32),
        "nrm": part["nrm"][used].astype(np.float32),
        "tri": new_idx.reshape(-1, 3).astype(np.uint32),
    }
    if "uv" in part and part["uv"] is not None:
        out["uv"] = part["uv"][used].astype(np.float32)
    return out


def make_closed_tube(rings, u_vals=None, v_vals=None, cap_start=False, cap_end=False):
    R = len(rings)
    M = rings[0].shape[0]
    if u_vals is None:
        u_vals = np.linspace(0.0, 1.0, M + 1)
    if v_vals is None:
        v_vals = np.linspace(0.0, 1.0, R)
    pos_list, uv_list = [], []
    for r in range(R):
        rg = rings[r]
        for c in range(M + 1):
            pos_list.append(rg[c % M])
            uv_list.append([u_vals[c], v_vals[r]])
    pos = np.array(pos_list, dtype=np.float32)
    uv = np.array(uv_list, dtype=np.float32)
    stride = M + 1
    tris = []
    for r in range(R - 1):
        for c in range(M):
            a = r * stride + c
            b = a + 1
            d = (r + 1) * stride + c
            e = d + 1
            tris.append([a, b, d])
            tris.append([b, e, d])
    tri = np.array(tris, dtype=np.uint32)
    tn = compute_normals(pos, tri)
    rc = np.repeat(np.array([rg.mean(0) for rg in rings]), stride, axis=0)
    if np.median(np.sum(tn * (pos - rc), axis=1)) < 0:
        tri = tri[:, [0, 2, 1]]
    if cap_start:
        c0 = rings[0].mean(0)
        ci = len(pos)
        pos = np.vstack([pos, c0[None]])
        uv = np.vstack([uv, [[0.5, 0.0]]])
        ct = np.array([[ci, c + 1, c] for c in range(M)], dtype=np.uint32)
        cn = compute_normals(pos, ct)
        if np.dot(cn[ci], rings[1].mean(0) - c0) > 0:
            ct = ct[:, [0, 2, 1]]
        tri = np.vstack([tri, ct])
    if cap_end:
        c1 = rings[-1].mean(0)
        ci = len(pos)
        base = (R - 1) * stride
        pos = np.vstack([pos, c1[None]])
        uv = np.vstack([uv, [[0.5, 1.0]]])
        ct = np.array([[ci, base + c, base + c + 1] for c in range(M)], dtype=np.uint32)
        cn = compute_normals(pos, ct)
        if np.dot(cn[ci], c1 - rings[-2].mean(0)) < 0:
            ct = ct[:, [0, 2, 1]]
        tri = np.vstack([tri, ct])
    return {"pos": pos.astype(np.float32), "nrm": compute_normals(pos, tri), "uv": uv.astype(np.float32), "tri": tri}


def make_grid_slab(grid, u_grid, v_grid, thickness=0.0045, ref_normal=None):
    R, C, _ = grid.shape
    fn = np.zeros_like(grid, dtype=np.float64)
    for r in range(R):
        for c in range(C):
            du = grid[r, min(c + 1, C - 1)] - grid[r, max(c - 1, 0)]
            dv = grid[min(r + 1, R - 1), c] - grid[max(r - 1, 0), c]
            n = np.cross(du, dv)
            ln = np.linalg.norm(n)
            fn[r, c] = n / ln if ln > 1e-9 else np.array([0, 0, 1])
    if ref_normal is not None and np.mean(np.sum(fn * ref_normal, axis=-1)) < 0:
        fn = -fn
    front = (grid + 0.5 * thickness * fn).astype(np.float32)
    back = (grid - 0.5 * thickness * fn).astype(np.float32)
    pos = np.concatenate([front.reshape(-1, 3), back.reshape(-1, 3)], axis=0)
    uv = np.concatenate(
        [
            np.stack([u_grid, v_grid], axis=-1).reshape(-1, 2),
            np.stack([u_grid, v_grid], axis=-1).reshape(-1, 2),
        ],
        axis=0,
    ).astype(np.float32)
    off = R * C
    tris = []
    for r in range(R - 1):
        for c in range(C - 1):
            a = r * C + c
            b = a + 1
            d = (r + 1) * C + c
            e = d + 1
            tris.append([a, b, e])
            tris.append([a, e, d])
    for r in range(R - 1):
        for c in range(C - 1):
            a = off + r * C + c
            b = a + 1
            d = off + (r + 1) * C + c
            e = d + 1
            tris.append([a, e, b])
            tris.append([a, d, e])
    t_f = np.array(tris[: 2 * (R - 1) * (C - 1)], dtype=np.uint32)
    if np.mean(np.sum(compute_normals(pos, t_f)[:off] * fn.reshape(-1, 3), axis=1)) < 0:
        tris = [[t[0], t[2], t[1]] for t in tris]
    gc = grid.mean((0, 1))

    def add_quad(f0, f1, b0, b1):
        pm = 0.25 * (pos[f0] + pos[f1] + pos[b0] + pos[b1])
        nq = np.cross(pos[f1] - pos[f0], pos[b1] - pos[f0])
        if np.dot(nq, pm - gc) < 0:
            tris.append([f0, b1, f1])
            tris.append([f0, b0, b1])
        else:
            tris.append([f0, f1, b1])
            tris.append([f0, b1, b0])

    for c in range(C - 1):
        add_quad(c, c + 1, off + c, off + c + 1)
    for c in range(C - 1):
        f0 = (R - 1) * C + c
        add_quad(f0 + 1, f0, off + f0 + 1, off + f0)
    for r in range(R - 1):
        f0 = r * C
        add_quad(f0 + C, f0, off + f0 + C, off + f0)
    for r in range(R - 1):
        f0 = r * C + (C - 1)
        add_quad(f0, f0 + C, off + f0, off + f0 + C)
    tri = np.array(tris, dtype=np.uint32)
    return {"pos": pos, "nrm": compute_normals(pos, tri), "uv": uv, "tri": tri}


def make_ribbon(pts, width, normal_fn, thick=0.0045):
    N = len(pts)
    grid = np.zeros((N, 2, 3), dtype=np.float64)
    for i in range(N):
        t = pts[min(i + 1, N - 1)] - pts[max(i - 1, 0)]
        t /= max(np.linalg.norm(t), 1e-9)
        n = np.asarray(normal_fn(i, pts[i], t), dtype=np.float64)
        n = n - np.dot(n, t) * t
        n /= max(np.linalg.norm(n), 1e-9)
        b = np.cross(n, t)
        b /= max(np.linalg.norm(b), 1e-9)
        hw = 0.5 * width
        grid[i, 0] = pts[i] - hw * b
        grid[i, 1] = pts[i] + hw * b
    u_grid = np.tile(np.array([[0.64, 0.90]]), (N, 1))
    v_grid = np.tile(np.linspace(0.46, 0.94, N)[:, None], (1, 2))
    return make_grid_slab(grid, u_grid, v_grid, thickness=thick)


def merge_parts(parts):
    off = 0
    P, N, U, T = [], [], [], []
    for pt in parts:
        P.append(pt["pos"])
        N.append(pt["nrm"])
        U.append(pt["uv"] if "uv" in pt and pt["uv"] is not None else np.zeros((len(pt["pos"]), 2), dtype=np.float32))
        T.append(pt["tri"] + off)
        off += len(pt["pos"])
    return {
        "pos": np.concatenate(P, 0).astype(np.float32),
        "nrm": np.concatenate(N, 0).astype(np.float32),
        "uv": np.concatenate(U, 0).astype(np.float32),
        "tri": np.concatenate(T, 0).astype(np.uint32),
    }


# -----------------------------------------------------------------------------
# Male torso profile fitted tightly to man_in_suit2.glb (Y-up, m, facing +Z)
# -----------------------------------------------------------------------------
def male_torso_profile(y):
    # (y, rx, rzf, rzb, cz, power)
    keys = np.array([
        [0.92, 0.125, 0.098, 0.088, 0.012, 2.3],
        [0.97, 0.132, 0.106, 0.094, 0.010, 2.3],
        [1.04, 0.140, 0.114, 0.098, 0.008, 2.3],
        [1.12, 0.144, 0.118, 0.102, 0.006, 2.3],
        [1.20, 0.150, 0.116, 0.104, 0.002, 2.35],
        [1.28, 0.158, 0.114, 0.106, -0.004, 2.4],
        [1.36, 0.174, 0.108, 0.104, -0.008, 2.45],
        [1.43, 0.176, 0.090, 0.092, -0.012, 2.4],
        [1.48, 0.132, 0.072, 0.074, -0.004, 2.25],
        [1.515, 0.098, 0.062, 0.062, 0.012, 2.1],
        [1.535, 0.066, 0.060, 0.060, 0.024, 2.0],
    ])
    return [float(np.interp(y, keys[:, 0], keys[:, i])) for i in range(1, keys.shape[1])]


def torso_front_pt(y, x, extra=0.0):
    rx, rzf, rzb, cz, pwr = male_torso_profile(y)
    nx = np.clip(x / max(rx, 1e-4), -0.96, 0.96)
    ang = math.acos(nx)
    sa = math.sin(ang)
    sz = math.copysign(abs(sa) ** (2.0 / pwr), sa)
    return np.array([x, y, cz + rzf * sz + extra], dtype=np.float64)


def torso_radius_pt(y, ang, extra=0.0):
    rx, rzf, rzb, cz, pwr = male_torso_profile(y)
    sa = math.sin(ang)
    ca = math.cos(ang)
    sx = math.copysign(abs(ca) ** (2.0 / pwr), ca)
    sz = math.copysign(abs(sa) ** (2.0 / pwr), sa)
    rz = rzf if sz >= 0.0 else rzb
    x = rx * sx
    z = cz + rz * sz
    ln = max(math.hypot(x, z - cz), 1e-6)
    return np.array([x + extra * x / ln, y, z + extra * (z - cz) / ln], dtype=np.float64)


def build_polo():
    M = 28
    ys = np.linspace(0.92, 1.535, 16)
    rings = []
    for y in ys:
        rx, rzf, rzb, cz, pwr = male_torso_profile(y)
        ang = np.linspace(-0.5 * math.pi, 1.5 * math.pi, M, endpoint=False)
        sa = np.sin(ang)
        ca = np.cos(ang)
        sx = np.sign(ca) * (np.abs(ca) ** (2.0 / pwr))
        sz = np.sign(sa) * (np.abs(sa) ** (2.0 / pwr))
        rz = np.where(sz >= 0.0, rzf, rzb)
        rings.append(np.stack([rx * sx, np.full(M, y), cz + rz * sz], axis=1))
    # Gentle front V-neck opening dip
    for c in range(M):
        ang = -0.5 * math.pi + 2.0 * math.pi * c / M
        sa = math.sin(ang)
        if sa > 0.35:
            dv = 0.045 * ((sa - 0.35) / 0.65) ** 1.7
            rings[-1][c, 1] -= dv
            rings[-2][c, 1] -= dv * 0.48
    parts = [make_closed_tube(rings, u_vals=np.linspace(0.0, 1.0, M + 1), v_vals=(ys - 0.92) / (1.535 - 0.92), cap_start=True, cap_end=False)]

    # Tailored folded polo collar around neck (open front V)
    CM = 24
    c_angs = np.linspace(math.radians(104), math.radians(436), CM)
    cg = np.zeros((4, CM, 3), dtype=np.float64)
    for ci, ang in enumerate(c_angs):
        et = min(ci, CM - 1 - ci) / max(CM - 1, 1)
        flare = 0.010 + 0.006 * smoothstep(0.0, 0.22, et)
        dv = 0.040 * ((math.sin(ang) - 0.35) / 0.65) ** 1.5 if math.sin(ang) > 0.35 else 0.0
        p0 = torso_radius_pt(1.528, ang, extra=-0.001)
        p1 = torso_radius_pt(1.556, ang, extra=0.002)
        p2 = torso_radius_pt(1.546, ang, extra=flare * 0.85 + 0.003)
        p3 = torso_radius_pt(1.512, ang, extra=flare + 0.005)
        for p, k in [(p0, 0.9), (p1, 0.85), (p2, 0.95), (p3, 1.0)]:
            p[1] -= dv * k
        cg[0, ci], cg[1, ci], cg[2, ci], cg[3, ci] = p0, p1, p2, p3
    cu = np.tile(np.linspace(0.05, 0.95, CM)[None, :], (4, 1))
    cv = np.tile(np.array([[0.86], [0.96], [0.92], [0.78]]), (1, CM))
    parts.append(make_grid_slab(cg, cu, cv, thickness=0.0045))

    # Front placket strip
    pg = np.zeros((6, 3, 3), dtype=np.float64)
    for ri, y in enumerate(np.linspace(1.365, 1.485, 6)):
        for ci, x in enumerate([-0.016, 0.0, 0.016]):
            pg[ri, ci] = torso_front_pt(y, x, extra=0.003)
    parts.append(
        make_grid_slab(
            pg,
            np.tile(np.array([[0.46, 0.50, 0.54]]), (6, 1)),
            np.tile(np.linspace(0.68, 0.90, 6)[:, None], (1, 3)),
            thickness=0.004,
            ref_normal=np.array([0, 0, 1]),
        )
    )

    # Short sleeves aligned cleanly with man_in_suit2's exact shoulder -> elbow -> wrist axis
    for side in [1.0, -1.0]:
        p_sh = np.array([side * 0.168, 1.416, -0.018], dtype=np.float64)
        p_el = np.array([side * 0.224, 1.182, -0.042], dtype=np.float64)
        axis = p_el - p_sh
        au = axis / np.linalg.norm(axis)
        uv = np.cross(au, np.array([0, 0, 1]))
        uv /= np.linalg.norm(uv)
        vv = np.cross(au, uv)
        ts = np.linspace(-0.08, 0.68, 9)
        r_prof = np.array([0.032, 0.050, 0.059, 0.060, 0.059, 0.056, 0.054, 0.053, 0.056])
        SM = 20
        srings = []
        for k, tk in enumerate(ts):
            ctr = p_sh + tk * axis
            if tk < 0.14:
                ctr = ctr.copy()
                ctr[0] -= side * (0.028 * (0.14 - tk) / 0.22)
                ctr[1] -= 0.012 * (0.14 - tk) / 0.22
            ang = np.linspace(0.0, 2.0 * math.pi, SM, endpoint=False)
            rg = ctr[None, :] + (r_prof[k] * 0.96 * np.cos(ang))[:, None] * uv[None, :] + (r_prof[k] * 1.10 * np.sin(ang))[:, None] * vv[None, :]
            srings.append(rg)
        c_end = srings[-1].copy()
        srings.append(c_end.mean(0) + (c_end - c_end.mean(0)) * 0.84)
        parts.append(make_closed_tube(srings, v_vals=np.linspace(0.05, 0.32, len(srings)), cap_start=True, cap_end=False))

    # Inner neck skin cylinder bridging chin/jaw/neck down inside polo collar V-neck
    NM = 18
    nrings = []
    for y, rx, rz, cz in [
        (1.40, 0.064, 0.060, 0.020),
        (1.47, 0.060, 0.058, 0.026),
        (1.52, 0.057, 0.056, 0.032),
        (1.57, 0.056, 0.055, 0.034),
    ]:
        ang = np.linspace(0.0, 2.0 * math.pi, NM, endpoint=False)
        nrings.append(np.stack([rx * np.cos(ang), np.full(NM, y), cz + rz * np.sin(ang)], axis=1))
    neck = make_closed_tube(nrings, cap_start=True, cap_end=True)

    return merge_parts(parts), neck


def build_forearms():
    parts = []
    for side in [1.0, -1.0]:
        p_sh = np.array([side * 0.174, 1.422, -0.018], dtype=np.float64)
        p_el = np.array([side * 0.224, 1.182, -0.042], dtype=np.float64)
        p_wr = np.array([side * 0.256, 0.946, -0.016], dtype=np.float64)
        # Start tucked cleanly inside the short sleeve cuff (t=0.58..0.68 overlap)
        pts = np.array([
            p_sh + 0.56 * (p_el - p_sh),
            p_sh + 0.72 * (p_el - p_sh),
            p_sh + 0.90 * (p_el - p_sh),
            p_el,
            p_el + 0.24 * (p_wr - p_el),
            p_el + 0.52 * (p_wr - p_el),
            p_el + 0.78 * (p_wr - p_el),
            p_el + 0.96 * (p_wr - p_el),
            p_el + 1.07 * (p_wr - p_el),
        ])
        rxs = np.array([0.040, 0.041, 0.039, 0.038, 0.039, 0.036, 0.032, 0.029, 0.028])
        rzs = np.array([0.042, 0.043, 0.041, 0.040, 0.041, 0.039, 0.037, 0.035, 0.034])
        AM = 18
        rings = []
        for i in range(len(pts)):
            t = pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]
            t /= np.linalg.norm(t)
            uv = np.cross(t, np.array([0, 0, 1]))
            uv /= np.linalg.norm(uv)
            vv = np.cross(t, uv)
            ang = np.linspace(0.0, 2.0 * math.pi, AM, endpoint=False)
            rings.append(pts[i][None, :] + (rxs[i] * np.cos(ang))[:, None] * uv[None, :] + (rzs[i] * np.sin(ang))[:, None] * vv[None, :])
        parts.append(make_closed_tube(rings, cap_start=True, cap_end=True))
    return merge_parts(parts)


def build_trousers():
    parts = []
    # Pelvis / waist block matching male waist & hip proportions
    M = 28
    py = np.array([0.78, 0.84, 0.90, 0.95, 0.99])
    prx = np.array([0.168, 0.166, 0.158, 0.150, 0.146])
    przf = np.array([0.106, 0.114, 0.120, 0.122, 0.118])
    przb = np.array([0.116, 0.118, 0.114, 0.106, 0.100])
    pcz = np.array([0.008, 0.008, 0.008, 0.008, 0.009])
    prings = []
    for k, y in enumerate(py):
        ang = np.linspace(-0.5 * math.pi, 1.5 * math.pi, M, endpoint=False)
        sa = np.sin(ang)
        ca = np.cos(ang)
        sx = np.sign(ca) * (np.abs(ca) ** (2.0 / 2.35))
        sz = np.sign(sa) * (np.abs(sa) ** (2.0 / 2.35))
        rz = np.where(sz >= 0.0, przf[k], przb[k])
        prings.append(np.stack([prx[k] * sx, np.full(M, y), pcz[k] + rz * sz], axis=1))
    prings[0][:, 1] += 0.024 * np.exp(-(prings[0][:, 0] / 0.05) ** 2)
    parts.append(make_closed_tube(prings, v_vals=np.interp(py, [0.068, 0.99], [0.0, 1.0]), cap_start=True, cap_end=True))

    # Straight-fit male work trouser legs following man_in_suit2's exact leg stance & subtle knee bend
    leg_data = np.array([
        # (y,    cx,    cz,     rx,    rzf,   rzb)
        [0.068, 0.118, -0.020, 0.062, 0.072, 0.068],
        [0.140, 0.115, -0.024, 0.063, 0.070, 0.068],
        [0.260, 0.115, -0.012, 0.066, 0.068, 0.068],
        [0.380, 0.112, -0.008, 0.069, 0.070, 0.072],
        [0.500, 0.106,  0.018, 0.072, 0.074, 0.074],
        [0.620, 0.100,  0.022, 0.076, 0.078, 0.078],
        [0.740, 0.092,  0.020, 0.082, 0.086, 0.088],
        [0.860, 0.088,  0.010, 0.084, 0.092, 0.096],
    ])
    LM = 20
    for side in [1.0, -1.0]:
        lrings = []
        for y, cx, cz, rx, rzf, rzb in leg_data:
            ang = np.linspace(0.0, 2.0 * math.pi, LM, endpoint=False)
            sa = np.sin(ang)
            ca = np.cos(ang)
            rz = np.where(sa >= 0.0, rzf, rzb)
            lrings.append(np.stack([side * cx + rx * ca, np.full(LM, y), cz + rz * sa], axis=1))
        hem = lrings[0].copy()
        lrings.insert(0, hem.mean(0) + (hem - hem.mean(0)) * 0.78 + np.array([0, 0.018, 0]))
        ly = np.array([rg[0, 1] for rg in lrings])
        parts.append(make_closed_tube(lrings, v_vals=np.interp(ly, [0.068, 0.99], [0.0, 1.0]), cap_start=True, cap_end=True))
    return merge_parts(parts)


def build_apron_and_badge():
    apron_parts = []
    # 1. Knee-length skirt wrap (y=0.47..0.985)
    SR, SC = 12, 22
    s_ys = np.linspace(0.47, 0.985, SR)
    sg = np.zeros((SR, SC, 3), dtype=np.float64)
    su = np.zeros((SR, SC), dtype=np.float64)
    sv = np.zeros((SR, SC), dtype=np.float64)
    for ri, y in enumerate(s_ys):
        t = (y - 0.47) / (0.985 - 0.47)
        half_span = math.radians(116.0 - 18.0 * t)
        angs = np.linspace(0.5 * math.pi - half_span, 0.5 * math.pi + half_span, SC)
        flare = (1.0 - t) * 0.022
        rx = np.interp(y, [0.47, 0.68, 0.84, 0.985], [0.184, 0.184, 0.180, 0.158]) + flare
        rzf = np.interp(y, [0.47, 0.68, 0.84, 0.985], [0.114, 0.124, 0.132, 0.130]) + flare * 0.9
        rzb = np.interp(y, [0.47, 0.84, 0.985], [0.110, 0.126, 0.112]) + flare * 0.7
        cz = np.interp(y, [0.47, 0.72, 0.985], [0.014, 0.016, 0.010])
        for ci, ang in enumerate(angs):
            ca, sa = math.cos(ang), math.sin(ang)
            rz = rzf if sa >= 0.0 else rzb
            sg[ri, ci] = [
                rx * math.copysign(abs(ca) ** 0.88, ca),
                y,
                cz + rz * math.copysign(abs(sa) ** 0.88, sa),
            ]
            su[ri, ci] = 0.04 + 0.50 * (ci / (SC - 1))
            sv[ri, ci] = 0.04 + 0.44 * t
    apron_parts.append(make_grid_slab(sg, su, sv, thickness=0.0055, ref_normal=np.array([0, 0, 1])))

    # 2. Bib (waist y=0.975 -> chest y=1.39)
    BR, BC = 10, 14
    b_ys = np.linspace(0.975, 1.39, BR)
    bg = np.zeros((BR, BC, 3), dtype=np.float64)
    bu = np.zeros((BR, BC), dtype=np.float64)
    bv = np.zeros((BR, BC), dtype=np.float64)
    for ri, y in enumerate(b_ys):
        t = (y - 0.975) / (1.39 - 0.975)
        hw = np.interp(t, [0.0, 0.45, 0.85, 1.0], [0.150, 0.142, 0.122, 0.110])
        extra = np.interp(t, [0.0, 0.40, 1.0], [0.012, 0.013, 0.011])
        for ci in range(BC):
            fc = ci / (BC - 1)
            bg[ri, ci] = torso_front_pt(y, -hw + 2.0 * hw * fc, extra=extra)
            bu[ri, ci] = 0.04 + 0.50 * fc
            bv[ri, ci] = 0.52 + 0.44 * t
    apron_parts.append(make_grid_slab(bg, bu, bv, thickness=0.0055, ref_normal=np.array([0, 0, 1])))

    # 3. Front pouch pocket (y=0.66..0.85, x=-0.112..+0.112)
    PR, PC = 6, 10
    pk_ys = np.linspace(0.66, 0.85, PR)
    pkg = np.zeros((PR, PC, 3), dtype=np.float64)
    pku = np.zeros((PR, PC), dtype=np.float64)
    pkv = np.zeros((PR, PC), dtype=np.float64)
    for ri, y in enumerate(pk_ys):
        t = (y - 0.47) / (0.985 - 0.47)
        flare = (1.0 - t) * 0.022
        rx = np.interp(y, [0.47, 0.68, 0.84, 0.985], [0.184, 0.184, 0.180, 0.158]) + flare
        rzf = np.interp(y, [0.47, 0.68, 0.84, 0.985], [0.114, 0.124, 0.132, 0.130]) + flare * 0.9
        cz = np.interp(y, [0.47, 0.72, 0.985], [0.014, 0.016, 0.010])
        hw = 0.110
        for ci in range(PC):
            fc = ci / (PC - 1)
            x = -hw + 2.0 * hw * fc
            nx = np.clip(x / rx, -0.95, 0.95)
            sa = math.sqrt(max(1.0 - nx * nx, 0.04))
            pkg[ri, ci] = [x, y, cz + rzf * (sa ** 0.88) + 0.010]
            pku[ri, ci] = 0.58 + 0.38 * fc
            pkv[ri, ci] = 0.06 + 0.32 * (ri / (PR - 1))
    apron_parts.append(make_grid_slab(pkg, pku, pkv, thickness=0.007, ref_normal=np.array([0, 0, 1])))

    # 4. Neck strap over shoulders & around back of neck below hair
    ns_pts = []
    for t in np.linspace(0.0, 1.0, 5):
        y = 1.384 + 0.126 * t
        x = 0.104 - 0.032 * t
        ns_pts.append(torso_front_pt(y, x, extra=0.011 + 0.003 * t))
    ns_pts.append(np.array([0.072, 1.522, 0.044]))
    ns_pts.append(np.array([0.072, 1.524, 0.004]))
    ns_pts.append(np.array([0.060, 1.518, -0.042]))
    for a in np.linspace(0.32, -0.32, 7):
        ns_pts.append(torso_radius_pt(1.512, -0.5 * math.pi + a * math.pi, extra=0.012))
    ns_pts.append(np.array([-0.060, 1.518, -0.042]))
    ns_pts.append(np.array([-0.072, 1.524, 0.004]))
    ns_pts.append(np.array([-0.072, 1.522, 0.044]))
    for t in np.linspace(1.0, 0.0, 5):
        y = 1.384 + 0.126 * t
        x = -0.104 + 0.032 * t
        ns_pts.append(torso_front_pt(y, x, extra=0.011 + 0.003 * t))
    ns_pts = np.array(ns_pts, dtype=np.float64)

    def strap_n(i, p, t):
        if p[1] > 1.518 and -0.030 < p[2] < 0.050:
            return np.array([0.0, 1.0, 0.0])
        d = np.array([p[0], 0.0, p[2] - 0.012])
        return d / max(np.linalg.norm(d), 1e-6)

    apron_parts.append(make_ribbon(ns_pts, 0.024, strap_n, thick=0.005))

    # 5. Waistband strap around waist to lower back bow
    wa_angs = np.linspace(0.0, 2.0 * math.pi, 30, endpoint=False)
    wa_pts = []
    for a in wa_angs:
        ca, sa = math.cos(a), math.sin(a)
        rx, rzf, rzb = 0.162, 0.138, 0.108
        rz = rzf if sa >= 0.0 else rzb
        wa_pts.append(np.array([rx * math.copysign(abs(ca) ** 0.88, ca), 0.978, 0.010 + rz * math.copysign(abs(sa) ** 0.88, sa)]))
    wa_pts.append(wa_pts[0].copy())
    wa_pts = np.array(wa_pts, dtype=np.float64)
    apron_parts.append(make_ribbon(wa_pts, 0.026, lambda i, p, t: np.array([p[0], 0.0, p[2] - 0.010]), thick=0.0055))

    # 6. Lower-back knot + 2 bow loops + 2 dangling ribbon tails seated flush on waistband
    km = 10
    krings = [
        np.stack([0.017 * np.cos(np.linspace(0, 2 * math.pi, km, endpoint=False)), np.full(km, yy), -0.097 + 0.010 * np.sin(np.linspace(0, 2 * math.pi, km, endpoint=False))], axis=1)
        for yy in np.linspace(0.962, 0.994, 4)
    ]
    apron_parts.append(make_closed_tube(krings, cap_start=True, cap_end=True))
    for side in [1.0, -1.0]:
        lt = np.linspace(0.0, 2.0 * math.pi, 14)
        lpts = np.stack([
            side * (0.011 + 0.048 * (1.0 - np.cos(lt)) * 0.5),
            0.978 + 0.028 * np.sin(lt),
            -0.100 - 0.014 * np.sin(0.5 * lt) ** 2,
        ], axis=1)
        apron_parts.append(make_ribbon(lpts, 0.022, lambda i, p, t: np.array([0.0, 0.0, -1.0]), thick=0.0048))
        tt = np.linspace(0.0, 1.0, 8)
        tpts = np.stack([
            side * (0.014 + 0.042 * tt + 0.006 * np.sin(tt * math.pi)),
            0.968 - 0.165 * tt,
            -0.102 - 0.016 * (tt ** 0.7) - 0.005 * np.sin(tt * math.pi),
        ], axis=1)
        apron_parts.append(make_ribbon(tpts, 0.022, lambda i, p, t: np.array([side * 0.25, 0.0, -1.0]), thick=0.0045))

    # 7. White & silver staff name badge on upper-left chest (+X = character's left, viewer's right)
    bdg = np.zeros((3, 3, 3), dtype=np.float64)
    for ri, y in enumerate(np.linspace(1.312, 1.340, 3)):
        for ci, x in enumerate(np.linspace(0.036, 0.094, 3)):
            bdg[ri, ci] = torso_front_pt(y, x, extra=0.019)
    badge = make_grid_slab(
        bdg,
        np.tile(np.array([[0.0, 0.5, 1.0]]), (3, 1)),
        np.tile(np.array([[1.0], [0.5], [0.0]]), (1, 3)),
        thickness=0.004,
        ref_normal=np.array([0, 0, 1]),
    )
    return merge_parts(apron_parts), badge


# -----------------------------------------------------------------------------
# Procedural matte textures matching reference image
# -----------------------------------------------------------------------------
def png_bytes(img: Image.Image) -> bytes:
    bio = io.BytesIO()
    img.save(bio, format="PNG", optimize=True)
    return bio.getvalue()


def make_polo_tex():
    W, H = 512, 512
    rng = np.random.default_rng(101)
    y = np.linspace(0.0, 1.0, H)[:, None]
    x = np.linspace(0.0, 1.0, W)[None, :]
    base = np.array([232.0, 219.0, 194.0])
    img = np.broadcast_to(base, (H, W, 3)).copy()
    img += (2.8 * np.sin(x * 260 * np.pi) * np.sin(y * 260 * np.pi) + rng.normal(0, 1.6, (H, W)))[..., None]
    img *= (1.0 - 0.09 * ((1.0 - y) ** 3) - 0.05 * (np.abs(x - 0.5) * 2.0) ** 3)[..., None]
    pil = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB")
    dr = ImageDraw.Draw(pil)
    dr.line([(0, 480), (W, 480)], fill=(195, 179, 152), width=2)
    dr.line([(0, 26), (W, 26)], fill=(198, 182, 156), width=2)
    dr.rectangle([W // 2 - 14, 48, W // 2 + 14, 175], fill=(224, 210, 184), outline=(186, 170, 144), width=2)
    for by in [92, 138]:
        dr.ellipse([W // 2 - 5, by - 5, W // 2 + 5, by + 5], fill=(244, 237, 224), outline=(156, 140, 118), width=1)
    return png_bytes(pil.transpose(Image.FLIP_TOP_BOTTOM))


def make_trousers_tex():
    W, H = 512, 512
    rng = np.random.default_rng(102)
    y = np.linspace(0.0, 1.0, H)[:, None]
    x = np.linspace(0.0, 1.0, W)[None, :]
    base = np.array([58.0, 49.0, 43.0])
    img = np.broadcast_to(base, (H, W, 3)).copy()
    img += (2.4 * np.sin((x + y) * 300 * np.pi) + rng.normal(0, 1.6, (H, W)))[..., None]
    img *= (1.0 - 0.12 * (y ** 2.4) + 0.05 * np.cos((x - 0.5) * 4.0 * np.pi))[..., None]
    pil = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB")
    dr = ImageDraw.Draw(pil)
    dr.rectangle([0, 0, W, 28], fill=(50, 42, 37))
    dr.line([(0, 28), (W, 28)], fill=(84, 70, 58), width=2)
    dr.line([(0, 492), (W, 492)], fill=(82, 68, 56), width=2)
    return png_bytes(pil.transpose(Image.FLIP_TOP_BOTTOM))


def make_apron_tex():
    W, H = 512, 512
    rng = np.random.default_rng(103)
    y = np.linspace(0.0, 1.0, H)[:, None]
    x = np.linspace(0.0, 1.0, W)[None, :]
    base = np.array([94.0, 65.0, 46.0])
    img = np.broadcast_to(base, (H, W, 3)).copy()
    img += (3.0 * (np.sin(x * 280 * np.pi) + np.sin(y * 280 * np.pi)) * 0.5 + rng.normal(0, 2.2, (H, W)))[..., None]
    img *= (1.0 + 0.05 * np.sin(x * 5.0 * np.pi) - 0.09 * (y ** 2.2))[..., None]
    pil = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB")
    dr = ImageDraw.Draw(pil)
    stitch = (138, 99, 68)
    # Dedicated non-overlapping UV bands (skirt, bib, pocket, plain canvas for straps/bow)
    dr.rectangle([22, 268, 274, 488], outline=stitch, width=3)
    dr.rectangle([22, 22, 274, 244], outline=stitch, width=3)
    dr.rectangle([300, 320, 488, 478], outline=stitch, width=3)
    dr.line([(300, 336), (488, 336)], fill=stitch, width=2)
    return png_bytes(pil.transpose(Image.FLIP_TOP_BOTTOM))


def make_badge_tex():
    pil = Image.new("RGB", (256, 128), (242, 243, 245))
    dr = ImageDraw.Draw(pil)
    dr.rectangle([0, 0, 255, 127], outline=(168, 174, 180), width=12)
    dr.rectangle([22, 26, 233, 52], fill=(82, 86, 94))
    dr.rectangle([38, 74, 186, 88], fill=(166, 170, 176))
    return png_bytes(pil)


# -----------------------------------------------------------------------------
# GLB Writer
# -----------------------------------------------------------------------------
class GlbBuilder:
    def __init__(self):
        self.buf = bytearray()
        self.bufferViews = []
        self.accessors = []
        self.images = []
        self.textures = []
        self.materials = []

    def add_bytes(self, data: bytes, target=None) -> int:
        while len(self.buf) % 4 != 0:
            self.buf.append(0)
        off = len(self.buf)
        self.buf.extend(data)
        bv = {"buffer": 0, "byteOffset": off, "byteLength": len(data)}
        if target is not None:
            bv["target"] = target
        i = len(self.bufferViews)
        self.bufferViews.append(bv)
        return i

    def add_acc(self, arr, comp_type, atype, target=None, minmax=False) -> int:
        arr = np.ascontiguousarray(arr)
        bv = self.add_bytes(arr.tobytes(), target=target)
        a = {"bufferView": bv, "componentType": comp_type, "count": int(arr.shape[0]), "type": atype}
        if minmax:
            a["min"] = np.min(arr, axis=0).astype(float).tolist()
            a["max"] = np.max(arr, axis=0).astype(float).tolist()
        i = len(self.accessors)
        self.accessors.append(a)
        return i

    def add_tex(self, png_data: bytes) -> int:
        bv = self.add_bytes(png_data)
        im_i = len(self.images)
        self.images.append({"bufferView": bv, "mimeType": "image/png"})
        t_i = len(self.textures)
        self.textures.append({"source": im_i, "sampler": 0})
        return t_i

    def add_mat(self, name, color=None, tex_idx=None, metallic=0.0, roughness=0.88, double_sided=True):
        pbr = {"metallicFactor": float(metallic), "roughnessFactor": float(roughness)}
        if tex_idx is not None:
            pbr["baseColorTexture"] = {"index": int(tex_idx)}
        if color is not None:
            pbr["baseColorFactor"] = [float(c) for c in color]
        m = {"name": name, "pbrMetallicRoughness": pbr, "doubleSided": bool(double_sided)}
        i = len(self.materials)
        self.materials.append(m)
        return i

    def add_prim(self, part, mat_idx: int):
        attrs = {
            "POSITION": self.add_acc(part["pos"].astype("<f4"), 5126, "VEC3", target=34962, minmax=True),
            "NORMAL": self.add_acc(part["nrm"].astype("<f4"), 5126, "VEC3", target=34962),
        }
        if "uv" in part and part["uv"] is not None:
            attrs["TEXCOORD_0"] = self.add_acc(part["uv"].astype("<f4"), 5126, "VEC2", target=34962)
        if "joints" in part and "weights" in part:
            attrs["JOINTS_0"] = self.add_acc(part["joints"].astype(np.uint8), 5121, "VEC4", target=34962)
            attrs["WEIGHTS_0"] = self.add_acc(part["weights"].astype("<f4"), 5126, "VEC4", target=34962)
        ind = self.add_acc(part["tri"].reshape(-1).astype("<u4"), 5125, "SCALAR", target=34963)
        return {"attributes": attrs, "indices": ind, "material": int(mat_idx), "mode": 4}


def pack_weights(pairs):
    n = pairs[0][1].shape[0]
    w_all = np.zeros((n, 9), dtype=np.float32)
    for j_arr, w_arr in pairs:
        idx = np.arange(n)
        np.add.at(w_all, (idx, j_arr.astype(np.int32)), np.maximum(w_arr, 0.0).astype(np.float32))
    order = np.argsort(-w_all, axis=1)[:, :4]
    vals = np.take_along_axis(w_all, order, axis=1)
    s = vals.sum(axis=1, keepdims=True)
    zero_mask = (s[:, 0] <= 1e-6)
    vals[zero_mask] = [1.0, 0.0, 0.0, 0.0]
    order[zero_mask] = [0, 0, 0, 0]
    s = np.maximum(vals.sum(axis=1, keepdims=True), 1e-6)
    return order.astype(np.uint8), (vals / s).astype(np.float32)


def skin_male_part(part, tag: str):
    p = part["pos"]
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    n = len(p)
    j_root = np.zeros(n, dtype=np.int32)
    j_l_hip = np.full(n, 1, dtype=np.int32)
    j_l_knee = np.full(n, 2, dtype=np.int32)
    j_l_arm = np.full(n, 3, dtype=np.int32)
    j_l_fore = np.full(n, 4, dtype=np.int32)
    j_r_hip = np.full(n, 5, dtype=np.int32)
    j_r_knee = np.full(n, 6, dtype=np.int32)
    j_r_arm = np.full(n, 7, dtype=np.int32)
    j_r_fore = np.full(n, 8, dtype=np.int32)

    if tag == "head":
        j, w = pack_weights([(j_root, np.ones(n, dtype=np.float32))])
    elif tag == "skin_mixed":
        # Head/neck sit above y=1.40; hands sit below y=1.20 on ±X sides.
        is_hand = (y < 1.25) & (np.abs(x) > 0.14)
        l_hand = is_hand & (x >= 0.0)
        r_hand = is_hand & (x < 0.0)
        j, w = pack_weights([
            (j_root, (~is_hand).astype(np.float32)),
            (j_l_fore, l_hand.astype(np.float32)),
            (j_r_fore, r_hand.astype(np.float32)),
        ])
    elif tag == "shoe":
        is_l = (x >= 0.0).astype(np.float32)
        j, w = pack_weights([(j_l_knee, is_l), (j_r_knee, 1.0 - is_l)])
    elif tag == "forearms_neck":
        is_neck = (y > 1.32)
        is_l = (x >= 0.0) & (~is_neck)
        is_r = (x < 0.0) & (~is_neck)
        w_fore = smoothstep(1.225, 1.140, y)
        j, w = pack_weights([
            (j_root, is_neck.astype(np.float32)),
            (j_l_arm, is_l * (1.0 - w_fore)),
            (j_l_fore, is_l * w_fore),
            (j_r_arm, is_r * (1.0 - w_fore)),
            (j_r_fore, is_r * w_fore),
        ])
    elif tag == "polo":
        w_la = smoothstep(0.145, 0.200, x) * smoothstep(1.18, 1.36, y)
        w_ra = smoothstep(0.145, 0.200, -x) * smoothstep(1.18, 1.36, y)
        w_r = np.maximum(0.0, 1.0 - w_la - w_ra)
        j, w = pack_weights([(j_root, w_r), (j_l_arm, w_la), (j_r_arm, w_ra)])
    elif tag == "trousers":
        w_leg_blend = smoothstep(0.95, 0.80, y)
        w_knee = smoothstep(0.55, 0.43, y)
        side_l = smoothstep(-0.04, 0.04, x)
        side_r = 1.0 - side_l
        j, w = pack_weights([
            (j_root, 1.0 - w_leg_blend),
            (j_l_hip, w_leg_blend * side_l * (1.0 - w_knee)),
            (j_l_knee, w_leg_blend * side_l * w_knee),
            (j_r_hip, w_leg_blend * side_r * (1.0 - w_knee)),
            (j_r_knee, w_leg_blend * side_r * w_knee),
        ])
    elif tag == "apron":
        # Skirt gently splits left/right below waist so knees never poke through during stride.
        w_skirt = smoothstep(0.92, 0.56, y) * 0.58
        side_l = smoothstep(-0.09, 0.09, x)
        side_r = 1.0 - side_l
        j, w = pack_weights([
            (j_root, 1.0 - w_skirt),
            (j_l_hip, w_skirt * side_l),
            (j_r_hip, w_skirt * side_r),
        ])
    else:
        j, w = pack_weights([(j_root, np.ones(n, dtype=np.float32))])
    out = dict(part)
    out["joints"] = j
    out["weights"] = w
    return out


def main():
    g, blob = read_glb(SRC_GLB)
    mats = g["materials"]

    def mat4(m):
        return np.array(m, dtype=np.float64).reshape(4, 4).T

    W = mat4(g["nodes"][0]["matrix"]) @ mat4(g["nodes"][1]["matrix"]) @ mat4(g["nodes"][3]["matrix"])
    R = W[:3, :3]

    def extract_mat(mname):
        for m in g["meshes"]:
            for p in m["primitives"]:
                if mats[p["material"]]["name"] == mname:
                    pos_raw = read_accessor(g, blob, p["attributes"]["POSITION"]).astype(np.float64)
                    pos = ((W @ np.hstack([pos_raw, np.ones((len(pos_raw), 1))]).T).T[:, :3]) * 0.01
                    nrm_raw = read_accessor(g, blob, p["attributes"]["NORMAL"]).astype(np.float64)
                    nrm = (R @ nrm_raw.T).T
                    nrm /= np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-9)
                    tri = read_accessor(g, blob, p["indices"]).reshape(-1, 3).astype(np.uint32)
                    # Check winding vs transformed normals
                    fn = np.cross(pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]])
                    if np.median(np.sum(fn * nrm[tri[:, 0]], axis=1)) < 0:
                        tri = tri[:, [0, 2, 1]]
                    sm = mats[p["material"]]
                    return {"pos": pos.astype(np.float32), "nrm": nrm.astype(np.float32), "tri": tri}, sm
        raise KeyError(mname)

    b = GlbBuilder()
    prims = []

    # 1. Preserved face, hair, lips, eyes, hands (exact PBR colors from man_in_suit2.glb!)
    for keep_name in ["skin", "lips", "hair", "eye_mat1", "eye_mat2", "eye_mat3"]:
        pt, sm = extract_mat(keep_name)
        pbr = sm["pbrMetallicRoughness"]
        mi = b.add_mat(keep_name, color=pbr.get("baseColorFactor"), roughness=pbr.get("roughnessFactor", 0.85))
        tag = "skin_mixed" if keep_name == "skin" else "head"
        prims.append(b.add_prim(skin_male_part(pt, tag), mi))
        if keep_name == "skin":
            skin_pbr = pbr

    # Eyebrows only from Material_128 (y > 1.50; drop waist pocket bits at y=0.99!)
    m128_pt, m128_sm = extract_mat("Material_128")
    brows_pt = filter_tris_by_y(m128_pt, min_y=1.50)
    brows_mi = b.add_mat("eyebrows", color=[0.045, 0.028, 0.015, 1.0], roughness=0.80)
    prims.append(b.add_prim(skin_male_part(brows_pt, "head"), brows_mi))

    # Shoes only from leather (y < 0.25; drop belt bits at y=0.96..1.01!)
    l_pt, l_sm = extract_mat("leather")
    shoes_pt = filter_tris_by_y(l_pt, max_y=0.25)
    # Warm rich dark brown work shoe leather matching reference image
    shoes_mi = b.add_mat("StaffShoeUpper", color=[0.11, 0.058, 0.036, 1.0], roughness=0.72)
    prims.append(b.add_prim(skin_male_part(shoes_pt, "shoe"), shoes_mi))

    sole_pt, sole_sm = extract_mat("sole")
    sole_mi = b.add_mat("StaffShoeSole", color=[0.032, 0.020, 0.014, 1.0], roughness=0.92)
    prims.append(b.add_prim(skin_male_part(sole_pt, "shoe"), sole_mi))

    # 2. New Cafe Staff attire parts
    polo_pt, neck_pt = build_polo()
    forearms_pt = build_forearms()
    trousers_pt = build_trousers()
    apron_pt, badge_pt = build_apron_and_badge()

    # Exact matching skin PBR material for forearms & inner neck fill!
    skin_match_mi = b.add_mat(
        "skin",
        color=skin_pbr.get("baseColorFactor", [0.737255, 0.431373, 0.298039, 1.0]),
        roughness=skin_pbr.get("roughnessFactor", 0.893),
    )
    prims.append(b.add_prim(skin_male_part(merge_parts([forearms_pt, neck_pt]), "forearms_neck"), skin_match_mi))

    polo_mi = b.add_mat("StaffPolo", tex_idx=b.add_tex(make_polo_tex()), roughness=0.88)
    prims.append(b.add_prim(skin_male_part(polo_pt, "polo"), polo_mi))

    trousers_mi = b.add_mat("StaffTrousers", tex_idx=b.add_tex(make_trousers_tex()), roughness=0.88)
    prims.append(b.add_prim(skin_male_part(trousers_pt, "trousers"), trousers_mi))

    apron_mi = b.add_mat("StaffApron", tex_idx=b.add_tex(make_apron_tex()), roughness=0.92)
    prims.append(b.add_prim(skin_male_part(apron_pt, "apron"), apron_mi))

    badge_mi = b.add_mat("StaffBadge", tex_idx=b.add_tex(make_badge_tex()), metallic=0.18, roughness=0.35)
    prims.append(b.add_prim(skin_male_part(badge_pt, "head"), badge_mi))

    # 9-bone Intropia skeleton matching female_cafestaff.glb / Actors.walk() indices 0..8.
    joints_world = {
        0: np.array([0.0, 0.0, 0.0], dtype=np.float32),
        1: np.array([0.090, 0.860, 0.010], dtype=np.float32),
        2: np.array([0.106, 0.490, 0.018], dtype=np.float32),
        3: np.array([0.170, 1.418, -0.018], dtype=np.float32),
        4: np.array([0.224, 1.182, -0.042], dtype=np.float32),
        5: np.array([-0.090, 0.860, 0.010], dtype=np.float32),
        6: np.array([-0.106, 0.490, 0.018], dtype=np.float32),
        7: np.array([-0.170, 1.418, -0.018], dtype=np.float32),
        8: np.array([-0.224, 1.182, -0.042], dtype=np.float32),
    }
    j_names = [
        "Root", "LeftUpLeg", "LeftLeg", "LeftArm", "LeftForeArm",
        "RightUpLeg", "RightLeg", "RightArm", "RightForeArm",
    ]
    j_parent = [-1, 0, 1, 0, 3, 0, 5, 0, 7]
    j_children = {0: [2, 4, 6, 8], 1: [3], 2: [], 3: [5], 4: [], 5: [7], 6: [], 7: [9], 8: []}
    ibms = []
    for ji in range(9):
        m = np.eye(4, dtype=np.float32)
        m[:3, 3] = -joints_world[ji]
        ibms.append(m.T.reshape(-1))  # column-major for glTF
    ibm_acc = b.add_acc(np.stack(ibms, axis=0).astype("<f4"), 5126, "MAT4")
    nodes = [{"name": "male_cafestaff", "mesh": 0, "skin": 0}]
    for ji in range(9):
        par = j_parent[ji]
        rel = joints_world[ji] if par < 0 else (joints_world[ji] - joints_world[par])
        nd = {"name": j_names[ji], "translation": [float(v) for v in rel]}
        if j_children[ji]:
            nd["children"] = j_children[ji]
        nodes.append(nd)

    out_doc = {
        "asset": {
            "version": "2.0",
            "generator": "Intropia / Pipeline/male_cafestaff.py",
            "extras": {
                "title": "male_cafestaff (adapted from Man In Suit)",
                "author": "jetsu (https://sketchfab.com/jetsu) / Intropia attire adaptation",
                "license": "CC-BY-4.0 (http://creativecommons.org/licenses/by/4.0/)",
                "source": "https://sketchfab.com/3d-models/man-in-suit-7668c90721144544b3a929edf9eeac9c",
                "changes": "Converted to metres Y-up facing +Z, removed floor disc/suit/tie/belt/buttons, replaced attire with Intropia Male Cafe Staff barista outfit, and rigged with 9-bone Intropia skeleton.",
            },
        },
        "scene": 0,
        "scenes": [{"nodes": [1, 0]}],
        "nodes": nodes,
        "skins": [{"name": "Armature", "joints": list(range(1, 10)), "skeleton": 1, "inverseBindMatrices": ibm_acc}],
        "meshes": [{"name": "male_cafestaff", "primitives": prims}],
        "materials": b.materials,
        "textures": b.textures,
        "images": b.images,
        "samplers": [{"magFilter": 9729, "minFilter": 9987, "wrapS": 10497, "wrapT": 10497}],
        "accessors": b.accessors,
        "bufferViews": b.bufferViews,
    }
    while len(b.buf) % 4 != 0:
        b.buf.append(0)
    out_doc["buffers"] = [{"byteLength": len(b.buf)}]
    jbytes = json.dumps(out_doc, separators=(",", ":")).encode("utf-8")
    while len(jbytes) % 4 != 0:
        jbytes += b" "
    total_len = 12 + 8 + len(jbytes) + 8 + len(b.buf)
    OUT_GLB.parent.mkdir(parents=True, exist_ok=True)
    with OUT_GLB.open("wb") as fp:
        fp.write(struct.pack("<III", 0x46546C67, 2, total_len))
        fp.write(struct.pack("<II", len(jbytes), 0x4E4F534A))
        fp.write(jbytes)
        fp.write(struct.pack("<II", len(b.buf), 0x004E4942))
        fp.write(b.buf)

    total_tris = sum(len(p["tri"]) for p in [polo_pt, neck_pt, forearms_pt, trousers_pt, apron_pt, badge_pt, brows_pt, shoes_pt, sole_pt])
    print(f"Wrote {OUT_GLB} ({total_len / 1024:.1f} KB)")
    print(f"  Garments: Polo={len(polo_pt['tri'])}, Neck={len(neck_pt['tri'])}, Forearms={len(forearms_pt['tri'])}, Trousers={len(trousers_pt['tri'])}, Apron={len(apron_pt['tri'])}, Badge={len(badge_pt['tri'])}")
    print(f"  Kept: Shoes={len(shoes_pt['tri'])}, Sole={len(sole_pt['tri'])}, Brows={len(brows_pt['tri'])}, added+kept_subset={total_tris}")


if __name__ == "__main__":
    main()
