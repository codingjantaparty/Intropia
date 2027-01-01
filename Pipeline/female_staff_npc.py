"""Generate Femae_StaffNPC_Intropia.glb from Game/crowd/girl.glb.

Keeps girl.glb's exact head, eyes, glasses, hair, hands, shoes, and 9-bone
skeleton/IBMs while replacing her hoodie and shorts/bare legs with the Intropia
Cafe Staff NPC attire:
  - Cream short-sleeved collared polo shirt with placket & buttons
  - Realistic bare forearms bridging short sleeves to original hands
  - Straight-fit dark charcoal-brown work trousers covering the legs to the shoes
  - Dark brown canvas barista apron (bib, neck strap, skirt, pouch pocket,
    silver/white name badge on upper-left chest, waist ties + back bow)
  - Dark brown leather work shoes with matte dark espresso soles

Output: Game/assets/NPCs/Femae_StaffNPC_Intropia.glb
"""
from pathlib import Path
import io
import json
import math
import struct
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.sparse import csr_matrix
from scipy.sparse.csgraph import connected_components

ROOT = Path(r"c:\Users\yash7\Desktop\Intropia")
SRC_GLB = ROOT / "Game/crowd/girl.glb"
OUT_GLB = ROOT / "Game/assets/NPCs/Femae_StaffNPC_Intropia.glb"

# Joint indices in girl.glb
J_ROOT = 0
J_L_UP = 1
J_L_LEG = 2
J_L_ARM = 3
J_L_FORE = 4
J_R_UP = 5
J_R_LEG = 6
J_R_ARM = 7
J_R_FORE = 8


# -----------------------------------------------------------------------------
# GLB reader & helpers
# -----------------------------------------------------------------------------
def read_glb(path: Path):
    raw = path.read_bytes()
    magic, ver, total = struct.unpack_from("<III", raw, 0)
    assert magic == 0x46546C67 and ver == 2
    jlen, jtype = struct.unpack_from("<II", raw, 12)
    assert jtype == 0x4E4F534A
    g = json.loads(raw[20 : 20 + jlen].decode("utf-8"))
    boff = 20 + jlen
    blen, btype = struct.unpack_from("<II", raw, boff)
    assert btype == 0x004E4942
    blob = raw[boff + 8 : boff + 8 + blen]
    return g, blob


def read_accessor(g, blob, idx):
    a = g["accessors"][idx]
    bv = g["bufferViews"][a["bufferView"]]
    off = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    cnt = a["count"]
    tmap = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
    cmap = {
        5120: np.int8,
        5121: np.uint8,
        5122: np.int16,
        5123: np.uint16,
        5125: np.uint32,
        5126: np.float32,
    }
    dt = cmap[a["componentType"]]
    k = tmap[a["type"]]
    isz = np.dtype(dt).itemsize * k
    stride = bv.get("byteStride", isz)
    if stride == isz:
        arr = np.frombuffer(blob, dtype=dt, count=cnt * k, offset=off).reshape(cnt, k).copy()
    else:
        buf = np.frombuffer(blob, dtype=np.uint8, count=stride * cnt, offset=off).reshape(cnt, stride)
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
    n = np.divide(n, np.maximum(ln, 1e-9))
    return n.astype(np.float32)


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def make_weights(pairs):
    """pairs: list of (joint_idx_array, weight_array) matching vertex count N."""
    n = len(pairs[0][1])
    j = np.zeros((n, 4), dtype=np.uint16)
    w = np.zeros((n, 4), dtype=np.float32)
    for k, (ji, wi) in enumerate(pairs[:4]):
        j[:, k] = ji
        w[:, k] = np.clip(wi, 0.0, 1.0)
    s = np.maximum(w.sum(axis=1, keepdims=True), 1e-8)
    w /= s
    return j, w


def keep_hand_triangles(pos, tri, uv, nrm, jnt, wgt):
    """Keep only the left/right hand components of AvatarBody, dropping bare legs."""
    keys = np.round(pos * 2000.0).astype(np.int64)
    _, inv = np.unique(keys, axis=0, return_inverse=True)
    nv = int(inv.max()) + 1
    r = np.concatenate([inv[tri[:, 0]], inv[tri[:, 1]], inv[tri[:, 2]]])
    c = np.concatenate([inv[tri[:, 1]], inv[tri[:, 2]], inv[tri[:, 0]]])
    adj = csr_matrix((np.ones(len(r)), (r, c)), shape=(nv, nv))
    ncc, lab = connected_components(adj, directed=False)
    vlab = lab[inv]
    keep_c = set()
    for cid in range(ncc):
        m = vlab == cid
        if m.sum() > 100 and np.abs(pos[m, 0].mean()) > 0.12:
            keep_c.add(cid)
    t_keep = np.isin(vlab[tri[:, 0]], list(keep_c))
    kt = tri[t_keep]
    used, new_idx = np.unique(kt.reshape(-1), return_inverse=True)
    return {
        "pos": pos[used].astype(np.float32),
        "nrm": nrm[used].astype(np.float32),
        "uv": uv[used].astype(np.float32),
        "jnt": jnt[used].astype(np.uint16),
        "wgt": wgt[used].astype(np.float32),
        "tri": new_idx.reshape(-1, 3).astype(np.uint32),
    }


def split_shoe_parts(pos, tri, uv, nrm, jnt, wgt, sole_y=0.0175):
    cy = pos[tri, 1].mean(axis=1)
    # Keep slightly taller heel sole at back of shoe
    cz = pos[tri, 2].mean(axis=1)
    thresh = sole_y + 0.008 * smoothstep(-0.01, -0.06, cz)
    parts = {}
    for name, mask in [("upper", cy >= thresh), ("sole", cy < thresh)]:
        kt = tri[mask]
        used, new_idx = np.unique(kt.reshape(-1), return_inverse=True)
        parts[name] = {
            "pos": pos[used].astype(np.float32),
            "nrm": nrm[used].astype(np.float32),
            "uv": uv[used].astype(np.float32),
            "jnt": jnt[used].astype(np.uint16),
            "wgt": wgt[used].astype(np.float32),
            "tri": new_idx.reshape(-1, 3).astype(np.uint32),
        }
    return parts["upper"], parts["sole"]


# -----------------------------------------------------------------------------
# Loft / surface builders (right-handed Y-up, facing +Z, Left = +X)
# -----------------------------------------------------------------------------
def make_mesh_part(pos, uv, tri, jnt, wgt, nrm=None, smooth_iters=0):
    pos = np.asarray(pos, dtype=np.float32)
    uv = np.asarray(uv, dtype=np.float32)
    tri = np.asarray(tri, dtype=np.uint32)
    jnt = np.asarray(jnt, dtype=np.uint16)
    wgt = np.asarray(wgt, dtype=np.float32)
    if nrm is None:
        nrm = compute_normals(pos, tri)
    return {"pos": pos, "nrm": nrm, "uv": uv, "tri": tri, "jnt": jnt, "wgt": wgt}


def merge_parts(parts):
    off = 0
    P, N, U, J, W, T = [], [], [], [], [], []
    for pt in parts:
        P.append(pt["pos"])
        N.append(pt["nrm"])
        U.append(pt["uv"])
        J.append(pt["jnt"])
        W.append(pt["wgt"])
        T.append(pt["tri"] + off)
        off += len(pt["pos"])
    return {
        "pos": np.concatenate(P, 0).astype(np.float32),
        "nrm": np.concatenate(N, 0).astype(np.float32),
        "uv": np.concatenate(U, 0).astype(np.float32),
        "jnt": np.concatenate(J, 0).astype(np.uint16),
        "wgt": np.concatenate(W, 0).astype(np.float32),
        "tri": np.concatenate(T, 0).astype(np.uint32),
    }


def make_closed_tube(rings, u_vals=None, v_vals=None, outward_flip=False, cap_start=False, cap_end=False):
    """Build a closed cylindrical loft from a list of (M, 3) rings.
    Returns (pos, uv, tri) with duplicated seam column for clean UV wrap.
    """
    R = len(rings)
    M = rings[0].shape[0]
    if u_vals is None:
        u_vals = np.linspace(0.0, 1.0, M + 1)
    if v_vals is None:
        v_vals = np.linspace(0.0, 1.0, R)
    pos_list = []
    uv_list = []
    for r in range(R):
        ring = rings[r]
        for c in range(M + 1):
            pos_list.append(ring[c % M])
            uv_list.append([u_vals[c], v_vals[r]])
    pos = np.array(pos_list, dtype=np.float32)
    uv = np.array(uv_list, dtype=np.float32)
    tris = []
    stride = M + 1
    for r in range(R - 1):
        for c in range(M):
            a = r * stride + c
            b = a + 1
            d = (r + 1) * stride + c
            e = d + 1
            if outward_flip:
                tris.append([a, d, b])
                tris.append([b, d, e])
            else:
                tris.append([a, b, d])
                tris.append([b, e, d])
    # Ensure outward normals by comparing centroid radial vector
    pos_arr = pos
    tri_arr = np.array(tris, dtype=np.uint32)
    test_n = compute_normals(pos_arr, tri_arr)
    center = np.mean(np.concatenate(rings, 0), axis=0)
    # Use ring-local center for accuracy
    rc = np.repeat(np.array([rg.mean(0) for rg in rings]), stride, axis=0)
    dots = np.sum(test_n * (pos_arr - rc), axis=1)
    if np.median(dots) < 0:
        tri_arr = tri_arr[:, [0, 2, 1]]
    if cap_start:
        c0 = rings[0].mean(0)
        ci = len(pos_arr)
        pos_arr = np.vstack([pos_arr, c0[None]])
        uv_arr = np.vstack([uv, [[0.5, 0.0]]])
        cap_t = []
        for c in range(M):
            cap_t.append([ci, c + 1, c])
        ct = np.array(cap_t, dtype=np.uint32)
        cn = compute_normals(pos_arr, ct)
        axis = rings[1].mean(0) - c0
        if np.dot(cn[ci], axis) > 0:
            ct = ct[:, [0, 2, 1]]
        tri_arr = np.vstack([tri_arr, ct])
        uv = uv_arr
    if cap_end:
        c1 = rings[-1].mean(0)
        ci = len(pos_arr)
        base = (R - 1) * stride
        pos_arr = np.vstack([pos_arr, c1[None]])
        uv_arr = np.vstack([uv, [[0.5, 1.0]]])
        cap_t = []
        for c in range(M):
            cap_t.append([ci, base + c, base + c + 1])
        ct = np.array(cap_t, dtype=np.uint32)
        cn = compute_normals(pos_arr, ct)
        axis = c1 - rings[-2].mean(0)
        if np.dot(cn[ci], axis) < 0:
            ct = ct[:, [0, 2, 1]]
        tri_arr = np.vstack([tri_arr, ct])
        uv = uv_arr
    return pos_arr.astype(np.float32), uv.astype(np.float32), tri_arr.astype(np.uint32)


def make_grid_slab(grid, u_grid, v_grid, thickness=0.004, ref_normal=None):
    """Turn a (R, C, 3) surface grid into a clean watertight thin slab with front, back, and perimeter rim."""
    R, C, _ = grid.shape
    # Compute smooth surface normals
    fn = np.zeros_like(grid, dtype=np.float64)
    for r in range(R):
        for c in range(C):
            du = grid[r, min(c + 1, C - 1)] - grid[r, max(c - 1, 0)]
            dv = grid[min(r + 1, R - 1), c] - grid[max(r - 1, 0), c]
            n = np.cross(du, dv)
            ln = np.linalg.norm(n)
            fn[r, c] = n / ln if ln > 1e-9 else np.array([0, 0, 1])
    if ref_normal is not None:
        if np.mean(np.sum(fn * ref_normal, axis=-1)) < 0:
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
    # Front
    for r in range(R - 1):
        for c in range(C - 1):
            a = r * C + c
            b = a + 1
            d = (r + 1) * C + c
            e = d + 1
            tris.append([a, b, e])
            tris.append([a, e, d])
    # Back
    for r in range(R - 1):
        for c in range(C - 1):
            a = off + r * C + c
            b = a + 1
            d = off + (r + 1) * C + c
            e = d + 1
            tris.append([a, e, b])
            tris.append([a, d, e])
    # Verify front orientation matches fn
    t_front = np.array(tris[: 2 * (R - 1) * (C - 1)], dtype=np.uint32)
    n_test = compute_normals(pos, t_front)[:off]
    if np.mean(np.sum(n_test * fn.reshape(-1, 3), axis=1)) < 0:
        tris = [[t[0], t[2], t[1]] for t in tris]
    # Perimeter edges
    def add_quad(f0, f1, b0, b1):
        # Orient edge quad outward from slab center
        p_mid = 0.25 * (pos[f0] + pos[f1] + pos[b0] + pos[b1])
        tris.append([f0, f1, b1])
        tris.append([f0, b1, b0])
        t_last = np.array([tris[-2]], dtype=np.uint32)
        n_q = np.cross(pos[f1] - pos[f0], pos[b1] - pos[f0])
        # Outward direction is roughly along edge perpendicular away from neighbor
        # Check against front face average direction? Easier: handled cleanly per edge below
        tris.pop(); tris.pop()
        if np.dot(n_q, (p_mid - grid.mean((0, 1)))) < 0:
            tris.append([f0, b1, f1])
            tris.append([f0, b0, b1])
        else:
            tris.append([f0, f1, b1])
            tris.append([f0, b1, b0])

    # Top row r=0
    for c in range(C - 1):
        add_quad(c, c + 1, off + c, off + c + 1)
    # Bottom row r=R-1
    for c in range(C - 1):
        f0 = (R - 1) * C + c
        add_quad(f0 + 1, f0, off + f0 + 1, off + f0)
    # Left col c=0
    for r in range(R - 1):
        f0 = r * C
        add_quad(f0 + C, f0, off + f0 + C, off + f0)
    # Right col c=C-1
    for r in range(R - 1):
        f0 = r * C + (C - 1)
        add_quad(f0, f0 + C, off + f0, off + f0 + C)
    return pos, uv, np.array(tris, dtype=np.uint32)


def make_ribbon(pts, width_fn, normal_fn, thick=0.004, u_vals=None, closed=False):
    """Sweep a flat rectangular canvas ribbon along a 3D centerline curve."""
    N = len(pts)
    grid = np.zeros((N, 2, 3), dtype=np.float64)
    for i in range(N):
        t = (pts[(i + 1) % N] - pts[(i - 1) % N]) if closed else (pts[min(i + 1, N - 1)] - pts[max(i - 1, 0)])
        t = t / max(np.linalg.norm(t), 1e-9)
        n = np.asarray(normal_fn(i, pts[i], t), dtype=np.float64)
        n = n - np.dot(n, t) * t
        n = n / max(np.linalg.norm(n), 1e-9)
        b = np.cross(n, t)
        b = b / max(np.linalg.norm(b), 1e-9)
        w = 0.5 * float(width_fn(i))
        grid[i, 0] = pts[i] - w * b
        grid[i, 1] = pts[i] + w * b
    if u_vals is None:
        v_grid = np.tile(np.linspace(0.46, 0.94, N)[:, None], (1, 2))
    else:
        v_grid = np.tile(np.asarray(u_vals)[:, None], (1, 2))
    u_grid = np.tile(np.array([[0.64, 0.90]]), (N, 1))
    return make_grid_slab(grid, u_grid, v_grid, thickness=thick)


# -----------------------------------------------------------------------------
# Procedural garment profiles fitted tightly to girl.glb's exact measurements
# -----------------------------------------------------------------------------
def superellipse_ring(y, cx, cz, rx, rz_front, rz_back, M=32, power=2.0, bust_bump=0.0, spine_dip=0.0):
    ang = np.linspace(0.0, 2.0 * np.pi, M, endpoint=False)
    sa = np.sin(ang)  # +Z front at pi/2
    ca = np.cos(ang)  # +X left at 0
    sx = np.sign(ca) * (np.abs(ca) ** (2.0 / power))
    sz = np.sign(sa) * (np.abs(sa) ** (2.0 / power))
    x = cx + rx * sx
    rz = np.where(sz >= 0.0, rz_front, rz_back)
    z = cz + rz * sz
    if bust_bump > 0.0:
        # Subtle feminine dual-curve bust contour on front (+Z)
        front = np.maximum(sz, 0.0) ** 1.4
        dual = np.exp(-((np.abs(ca) - 0.36) / 0.30) ** 2)
        z += bust_bump * front * (0.55 + 0.55 * dual)
    if spine_dip > 0.0:
        back = np.maximum(-sz, 0.0) ** 1.6
        center = np.exp(-(ca / 0.28) ** 2)
        z += spine_dip * back * center
    return np.stack([x, np.full(M, y), z], axis=1)


def build_torso_profile(y):
    """Smooth natural feminine torso cross-section matching girl.glb's waist/hips/chest/neck,
    with the floral hoodie's big back hood bulge completely removed."""
    # Wait: snug torso shoulder taper at y=1.23..1.32 so collar & sleeves hug naturally
    keys = np.array([
        [0.84, 0.112, 0.094, 0.088, -0.004, 0.000, 0.000, 2.2],
        [0.91, 0.114, 0.098, 0.090, -0.004, 0.000, 0.002, 2.2],
        [0.955, 0.116, 0.102, 0.092, -0.004, 0.000, 0.004, 2.2],
        [1.01, 0.116, 0.106, 0.088, -0.004, 0.002, 0.007, 2.2],
        [1.07, 0.122, 0.108, 0.088, -0.004, 0.010, 0.006, 2.2],
        [1.13, 0.132, 0.112, 0.095, -0.008, 0.022, 0.004, 2.3],
        [1.18, 0.139, 0.102, 0.091, -0.014, 0.018, 0.002, 2.3],
        [1.23, 0.144, 0.078, 0.078, -0.025, 0.004, 0.000, 2.35],
        [1.27, 0.124, 0.064, 0.064, -0.031, 0.000, 0.000, 2.25],
        [1.30, 0.086, 0.056, 0.056, -0.034, 0.000, 0.000, 2.1],
        [1.320, 0.056, 0.052, 0.052, -0.034, 0.000, 0.000, 2.0],
    ])
    vals = [np.interp(y, keys[:, 0], keys[:, i]) for i in range(1, keys.shape[1])]
    return vals  # rx, rzf, rzb, cz, bust, dip, pow


def torso_front_pt(y, x, extra=0.0):
    rx, rzf, rzb, cz, bust, dip, pwr = build_torso_profile(y)
    nx = np.clip(x / max(rx, 1e-4), -0.96, 0.96)
    ang = np.arccos(nx)  # 0..pi on front (+Z)
    sa = np.sin(ang)
    ca = np.cos(ang)
    sz = np.sign(sa) * (np.abs(sa) ** (2.0 / pwr))
    z = cz + rzf * sz
    if bust > 0.0:
        front = max(sz, 0.0) ** 1.4
        dual = math.exp(-((abs(ca) - 0.36) / 0.30) ** 2)
        z += bust * front * (0.55 + 0.55 * dual)
    return np.array([x, y, z + extra], dtype=np.float64)


def torso_back_pt(y, x, extra=0.0):
    rx, rzf, rzb, cz, bust, dip, pwr = build_torso_profile(y)
    nx = np.clip(x / max(rx, 1e-4), -0.96, 0.96)
    ang = -np.arccos(nx)
    sa = np.sin(ang)
    ca = np.cos(ang)
    sz = np.sign(sa) * (np.abs(sa) ** (2.0 / pwr))
    z = cz + rzb * sz
    if dip > 0.0:
        back = max(-sz, 0.0) ** 1.6
        center = math.exp(-(ca / 0.28) ** 2)
        z += dip * back * center
    return np.array([x, y, z - extra], dtype=np.float64)


def torso_radius_pt(y, ang, extra=0.0):
    rx, rzf, rzb, cz, bust, dip, pwr = build_torso_profile(y)
    sa = math.sin(ang)
    ca = math.cos(ang)
    sx = math.copysign(abs(ca) ** (2.0 / pwr), ca)
    sz = math.copysign(abs(sa) ** (2.0 / pwr), sa)
    rz = rzf if sz >= 0.0 else rzb
    x = rx * sx
    z = cz + rz * sz
    if bust > 0.0:
        front = max(sz, 0.0) ** 1.4
        dual = math.exp(-((abs(ca) - 0.36) / 0.30) ** 2)
        z += bust * front * (0.55 + 0.55 * dual)
    if dip > 0.0:
        back = max(-sz, 0.0) ** 1.6
        center = math.exp(-(ca / 0.28) ** 2)
        z += dip * back * center
    # Normal offset radially in XZ
    dx, dz = x, z - cz
    ln = max(math.hypot(dx, dz), 1e-6)
    return np.array([x + extra * dx / ln, y, z + extra * dz / ln], dtype=np.float64)


def build_polo_and_neck():
    """Cream short-sleeved collared polo shirt + inner neck skin fill."""
    M = 36
    ys = np.linspace(0.87, 1.320, 22)
    rings = []
    for y in ys:
        rx, rzf, rzb, cz, bust, dip, pwr = build_torso_profile(y)
        rings.append(superellipse_ring(y, 0.0, cz, rx, rzf, rzb, M=M, power=pwr, bust_bump=bust, spine_dip=dip))
    # Map U cleanly so front center (+Z, ang=pi/2) sits at u=0.5 for placket texture
    pos_t, uv_t, tri_t = make_closed_tube(rings, u_vals=np.linspace(0.0, 1.0, M + 1), v_vals=np.linspace(0.0, 1.0, len(ys)), cap_start=True, cap_end=False)
    # Shift U so ang=pi/2 (+Z front center) maps to u=0.5
    ang_of_col = np.linspace(0.0, 2.0 * np.pi, M + 1)
    # Adjust u_vals explicitly:
    # Build torso UV: front (+Z) occupies [0.25..0.75], centered at u=0.5
    # Wait: ang=0 is +X, ang=pi/2 is +Z -> (ang/(2pi) + 0.25) % 1 gives 0.5 at front!
    # We'll simply generate rings starting at -Z (ang=-pi/2) so u runs 0..1 without seam wrap jump!
    rings_s = []
    for y in ys:
        rx, rzf, rzb, cz, bust, dip, pwr = build_torso_profile(y)
        ang = np.linspace(-0.5 * np.pi, 1.5 * np.pi, M, endpoint=False)
        sa = np.sin(ang); ca = np.cos(ang)
        sx = np.sign(ca) * (np.abs(ca) ** (2.0 / pwr))
        sz = np.sign(sa) * (np.abs(sa) ** (2.0 / pwr))
        rz = np.where(sz >= 0.0, rzf, rzb)
        x = rx * sx
        z = cz + rz * sz
        if bust > 0.0:
            front = np.maximum(sz, 0.0) ** 1.4
            dual = np.exp(-((np.abs(ca) - 0.36) / 0.30) ** 2)
            z += bust * front * (0.55 + 0.55 * dual)
        if spine_dip := dip:
            back = np.maximum(-sz, 0.0) ** 1.6
            center = np.exp(-(ca / 0.28) ** 2)
            z += spine_dip * back * center
        rings_s.append(np.stack([x, np.full(M, y), z], axis=1))
    v_vals = (ys - 0.87) / (1.320 - 0.87)
    # Slightly dip front collar V-opening at the very top ring
    for c in range(M):
        ang = -0.5 * np.pi + 2.0 * np.pi * c / M
        sa = math.sin(ang)
        if sa > 0.35:
            dip_v = 0.030 * ((sa - 0.35) / 0.65) ** 1.8
            rings_s[-1][c, 1] -= dip_v
            rings_s[-2][c, 1] -= dip_v * 0.45
    pos_t, uv_t, tri_t = make_closed_tube(rings_s, u_vals=np.linspace(0.0, 1.0, M + 1), v_vals=v_vals, cap_start=True, cap_end=False)
    # Skin weights for torso: Root + slight arm influence right near shoulders
    w_r = np.ones(len(pos_t), dtype=np.float32)
    w_la = smoothstep(0.115, 0.165, pos_t[:, 0]) * smoothstep(1.13, 1.24, pos_t[:, 1]) * 0.42
    w_ra = smoothstep(0.115, 0.165, -pos_t[:, 0]) * smoothstep(1.13, 1.24, pos_t[:, 1]) * 0.42
    w_r = np.maximum(0.05, 1.0 - w_la - w_ra)
    j_t, w_t = make_weights([
        (np.full(len(pos_t), J_ROOT), w_r),
        (np.full(len(pos_t), J_L_ARM), w_la),
        (np.full(len(pos_t), J_R_ARM), w_ra),
    ])
    polo_parts = [make_mesh_part(pos_t, uv_t, tri_t, j_t, w_t)]

    # Folded polo collar (crisp tailored turnover band hugging the neck closely)
    CM = 28
    c_angs = np.linspace(math.radians(104), math.radians(436), CM)  # skips front V gap [76..104]
    c_grid = np.zeros((4, CM, 3), dtype=np.float64)
    for ci, ang in enumerate(c_angs):
        end_t = min(ci, CM - 1 - ci) / max(CM - 1, 1)
        flare = 0.007 + 0.005 * smoothstep(0.0, 0.22, end_t)
        dip_v = 0.030 * ((math.sin(ang) - 0.35) / 0.65) ** 1.5 if math.sin(ang) > 0.35 else 0.0
        # Slightly roomier fold_out so back collar never z-fights torso top ring
        base_p = torso_radius_pt(1.314, ang, extra=-0.001)
        base_p[1] -= dip_v * 0.9
        mid_top = torso_radius_pt(1.336, ang, extra=0.002)
        mid_top[1] -= dip_v * 0.85
        fold_out = torso_radius_pt(1.327, ang, extra=flare * 0.82 + 0.002)
        fold_out[1] -= dip_v * 0.95
        tip_p = torso_radius_pt(1.298, ang, extra=flare + 0.004)
        tip_p[1] -= dip_v
        c_grid[0, ci] = base_p
        c_grid[1, ci] = mid_top
        c_grid[2, ci] = fold_out
        c_grid[3, ci] = tip_p
    cu = np.tile(np.linspace(0.05, 0.95, CM)[None, :], (4, 1))
    cv = np.tile(np.array([[0.86], [0.96], [0.92], [0.78]]), (1, CM))
    pc, uvc, tric = make_grid_slab(c_grid, cu, cv, thickness=0.0038)
    # Shift ribbon UVs into clean plain canvas band (u=0.58..0.96, v=0.46..0.94)
    # Wait: make_ribbon maps u=0.15..0.85, remap straps cleanly via helper inside apron builder below!
    nc = compute_normals(pc, tric)
    jc, wc = make_weights([(np.full(len(pc), J_ROOT), np.ones(len(pc)))])
    polo_parts.append(make_mesh_part(pc, uvc, tric, jc, wc, nc))

    # Front placket strip
    p_grid = np.zeros((7, 3, 3), dtype=np.float64)
    p_ys = np.linspace(1.175, 1.280, 7)
    for ri, y in enumerate(p_ys):
        for ci, x in enumerate([-0.014, 0.0, 0.014]):
            p_grid[ri, ci] = torso_front_pt(y, x, extra=0.0028)
    pu = np.tile(np.array([[0.46, 0.50, 0.54]]), (7, 1))
    pv = np.tile(np.linspace(0.68, 0.90, 7)[:, None], (1, 3))
    pp, uvp, trip = make_grid_slab(p_grid, pu, pv, thickness=0.0035, ref_normal=np.array([0, 0, 1]))
    jp, wp = make_weights([(np.full(len(pp), J_ROOT), np.ones(len(pp)))])
    polo_parts.append(make_mesh_part(pp, uvp, trip, jp, wp))

    # Short sleeves (Left +X and Right -X), centered on exact Arm joint axis so forearms never poke through
    for side, j_arm in [(1.0, J_L_ARM), (-1.0, J_R_ARM)]:
        p_sh = np.array([side * 0.130, 1.242, -0.039], dtype=np.float64)
        p_el = np.array([side * 0.1518, 1.0158, -0.0360], dtype=np.float64)
        axis = p_el - p_sh
        axis_u = axis / np.linalg.norm(axis)
        ts = np.linspace(-0.06, 0.70, 11)
        # Smooth rounded deltoid cap tapering up gently into shoulder slope (no square pad corner!)
        r_prof = np.array([0.028, 0.045, 0.052, 0.052, 0.050, 0.048, 0.046, 0.045, 0.044, 0.044, 0.046])
        SM = 24
        u_vec = np.cross(axis_u, np.array([0, 0, 1]))
        u_vec /= np.linalg.norm(u_vec)
        v_vec = np.cross(axis_u, u_vec)
        s_rings = []
        for k, tk in enumerate(ts):
            ctr = p_sh + tk * axis
            # Tuck shoulder cap inward so it merges seamlessly beneath the sloped clavicle
            if tk < 0.12:
                ctr = ctr.copy()
                ctr[0] -= side * (0.024 * (0.12 - tk) / 0.18)
                ctr[1] -= 0.006 * (0.12 - tk) / 0.18
            rad_x = r_prof[k] * 0.96
            rad_z = r_prof[k] * 1.12
            ang = np.linspace(0.0, 2.0 * np.pi, SM, endpoint=False)
            rg = ctr[None, :] + (rad_x * np.cos(ang))[:, None] * u_vec[None, :] + (rad_z * np.sin(ang))[:, None] * v_vec[None, :]
            s_rings.append(rg)
        # Add hem fold lip inward slightly at cuff (no visible hollow gap!)
        c_end = s_rings[-1].copy()
        c_ctr = c_end.mean(0)
        s_rings.append(c_ctr + (c_end - c_ctr) * 0.86)
        sv = np.linspace(0.05, 0.32, len(s_rings))
        ps, uvs, tris = make_closed_tube(s_rings, v_vals=sv, cap_start=True, cap_end=False)
        # Smooth shoulder blend: top near torso gets partial Root weight, lower sleeve 100% Arm
        t_proj = ((ps - p_sh) @ axis) / (axis @ axis)
        w_arm = smoothstep(-0.08, 0.24, t_proj)
        w_root = 1.0 - w_arm
        js, ws = make_weights([
            (np.full(len(ps), J_ARM := j_arm), w_arm),
            (np.full(len(ps), J_ROOT), w_root),
        ])
        polo_parts.append(make_mesh_part(ps, uvs, tris, js, ws))

    # Inner neck skin cylinder bridging AvatarHead neck bottom down into polo V-neck
    NM = 20
    n_rings = []
    for y, rx, rz, cz in [
        (1.215, 0.053, 0.052, -0.025),
        (1.265, 0.050, 0.050, -0.030),
        (1.305, 0.047, 0.048, -0.033),
        (1.335, 0.044, 0.046, -0.034),
    ]:
        ang = np.linspace(0.0, 2.0 * np.pi, NM, endpoint=False)
        n_rings.append(np.stack([rx * np.cos(ang), np.full(NM, y), cz + rz * np.sin(ang)], axis=1))
    pn, uvn, trin = make_closed_tube(n_rings, cap_start=True, cap_end=True)
    jn, wn = make_weights([(np.full(len(pn), J_ROOT), np.ones(len(pn)))])
    neck_part = make_mesh_part(pn, uvn, trin, jn, wn)

    return merge_parts(polo_parts), neck_part


def build_forearms():
    """Smooth realistic bare upper/lower forearms emerging from polo short sleeves
    and overlapping seamlessly into AvatarBody's exact left & right wrist rings."""
    parts = []
    for side, j_arm, j_fore in [(1.0, J_L_ARM, J_L_FORE), (-1.0, J_R_ARM, J_R_FORE)]:
        p_sh = np.array([side * 0.1337, 1.2564, -0.0412], dtype=np.float64)
        p_el = np.array([side * 0.1518, 1.0158, -0.0360], dtype=np.float64)
        p_wr = np.array([side * 0.1912, 0.7858, 0.0340], dtype=np.float64)
        # Start tucked inside the short sleeve cuff (t=0.58..0.70 overlap) so no poke-through or gap
        pts = np.array([
            p_sh + 0.58 * (p_el - p_sh),
            p_sh + 0.72 * (p_el - p_sh),
            p_sh + 0.88 * (p_el - p_sh),
            p_el,
            p_el + 0.18 * (p_wr - p_el),
            p_el + 0.42 * (p_wr - p_el),
            p_el + 0.68 * (p_wr - p_el),
            p_el + 0.88 * (p_wr - p_el),
            p_el + 0.98 * (p_wr - p_el),
            p_el + 1.07 * (p_wr - p_el),
        ])
        rxs = np.array([0.032, 0.033, 0.032, 0.030, 0.031, 0.029, 0.026, 0.023, 0.0205, 0.0195])
        rzs = np.array([0.034, 0.035, 0.033, 0.031, 0.033, 0.033, 0.033, 0.0335, 0.0345, 0.034])
        AM = 24
        rings = []
        for i in range(len(pts)):
            t = pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]
            t = t / np.linalg.norm(t)
            u_vec = np.cross(t, np.array([0, 0, 1]))
            u_vec /= np.linalg.norm(u_vec)
            v_vec = np.cross(t, u_vec)
            ang = np.linspace(0.0, 2.0 * np.pi, AM, endpoint=False)
            rg = pts[i][None, :] + (rxs[i] * np.cos(ang))[:, None] * u_vec[None, :] + (rzs[i] * np.sin(ang))[:, None] * v_vec[None, :]
            rings.append(rg)
        v_vals = np.linspace(0.0, 1.0, len(pts))
        pa, uva, tria = make_closed_tube(rings, v_vals=v_vals, cap_start=True, cap_end=True)
        # Smooth elbow blend around y = 1.0158
        w_fore = smoothstep(1.065, 0.965, pa[:, 1])
        w_arm = 1.0 - w_fore
        ja, wa = make_weights([
            (np.full(len(pa), j_arm), w_arm),
            (np.full(len(pa), j_fore), w_fore),
        ])
        parts.append(make_mesh_part(pa, uva, tria, ja, wa))
    return merge_parts(parts)


def build_trousers():
    """Straight-fit dark charcoal-brown work trousers from waist (y=0.955) down
    over the bare legs right onto the shoe collar (y=0.052)."""
    parts = []
    # Pelvis block (waist -> upper hip/seat, tapered neatly into leg tops with no sharp step)
    M = 36
    p_ys = np.array([0.70, 0.74, 0.78, 0.82, 0.86, 0.90, 0.94, 0.96])
    p_rx = np.array([0.140, 0.151, 0.158, 0.156, 0.148, 0.138, 0.130, 0.126])
    p_rzf = np.array([0.088, 0.098, 0.106, 0.112, 0.116, 0.115, 0.111, 0.107])
    p_rzb = np.array([0.098, 0.114, 0.124, 0.126, 0.123, 0.115, 0.106, 0.100])
    p_cz = np.array([-0.010, -0.011, -0.012, -0.011, -0.008, -0.005, -0.003, -0.003])
    prings = []
    for k, y in enumerate(p_ys):
        ang = np.linspace(-0.5 * np.pi, 1.5 * np.pi, M, endpoint=False)
        sa = np.sin(ang); ca = np.cos(ang)
        sx = np.sign(ca) * (np.abs(ca) ** (2.0 / 2.35))
        sz = np.sign(sa) * (np.abs(sa) ** (2.0 / 2.35))
        rz = np.where(sz >= 0.0, p_rzf[k], p_rzb[k])
        prings.append(np.stack([p_rx[k] * sx, np.full(M, y), p_cz[k] + rz * sz], axis=1))
    # Gentle crotch saddle pinch on bottom ring
    prings[0][:, 1] += 0.025 * np.exp(-(prings[0][:, 0] / 0.045) ** 2)
    pv = np.interp(p_ys, [0.052, 0.96], [0.0, 1.0])
    pp, uvp, trip = make_closed_tube(prings, v_vals=pv, cap_start=True, cap_end=True)
    w_l = smoothstep(0.0, 0.08, pp[:, 0]) * smoothstep(0.92, 0.78, pp[:, 1])
    w_r = smoothstep(0.0, 0.08, -pp[:, 0]) * smoothstep(0.92, 0.78, pp[:, 1])
    w_root = np.maximum(0.08, 1.0 - w_l - w_r)
    jp, wp = make_weights([
        (np.full(len(pp), J_ROOT), w_root),
        (np.full(len(pp), J_L_UP), w_l),
        (np.full(len(pp), J_R_UP), w_r),
    ])
    parts.append(make_mesh_part(pp, uvp, trip, jp, wp))

    # Straight-fit trouser legs covering AvatarBody legs completely (+1.3..1.8 cm ease)
    LM = 26
    leg_data = np.array([
        # (y,    cx,    cz,     rx,    rzf,   rzb)
        [0.052, 0.090, -0.012, 0.056, 0.068, 0.062],
        [0.100, 0.090, -0.022, 0.057, 0.064, 0.062],
        [0.180, 0.090, -0.032, 0.060, 0.062, 0.062],
        [0.260, 0.088, -0.038, 0.064, 0.064, 0.068],
        [0.340, 0.086, -0.038, 0.067, 0.066, 0.070],
        [0.420, 0.083, -0.026, 0.068, 0.068, 0.068],
        [0.500, 0.080, -0.016, 0.071, 0.072, 0.070],
        [0.580, 0.079, -0.014, 0.075, 0.076, 0.074],
        [0.660, 0.077, -0.008, 0.080, 0.082, 0.082],
        [0.740, 0.074, -0.008, 0.085, 0.088, 0.092],
        [0.800, 0.070, -0.010, 0.086, 0.092, 0.098],
    ])
    for side, j_up, j_leg in [(1.0, J_L_UP, J_L_LEG), (-1.0, J_R_UP, J_R_LEG)]:
        lrings = []
        for row in leg_data:
            y, cx, cz, rx, rzf, rzb = row
            ang = np.linspace(0.0, 2.0 * np.pi, LM, endpoint=False)
            sa = np.sin(ang); ca = np.cos(ang)
            rz = np.where(sz := sa >= 0.0, rzf, rzb)
            rg = np.stack([side * cx + rx * ca, np.full(LM, y), cz + rz * sa], axis=1)
            lrings.append(rg)
        # Tuck bottom hem inward slightly for solid cuff appearance
        hem = lrings[0].copy()
        hctr = hem.mean(0)
        lrings.insert(0, hctr + (hem - hctr) * 0.78 + np.array([0, 0.016, 0]))
        ly = np.array([r[0, 1] for r in lrings])
        lv = np.interp(ly, [0.052, 0.96], [0.0, 1.0])
        pl, uvl, tril = make_closed_tube(lrings, v_vals=lv, cap_start=True, cap_end=True)
        # Natural knee bend blend around LeftLeg/RightLeg y=0.4461
        w_low = smoothstep(0.515, 0.375, pl[:, 1])
        w_root = smoothstep(0.70, 0.82, pl[:, 1]) * 0.45
        w_up = np.maximum(0.0, 1.0 - w_low - w_root)
        jl, wl = make_weights([
            (np.full(len(pl), j_up), w_up),
            (np.full(len(pl), j_leg), w_low),
            (np.full(len(pl), J_ROOT), w_root),
        ])
        parts.append(make_mesh_part(pl, uvl, tril, jl, wl))
    return merge_parts(parts)


def build_apron_and_badge():
    """Dark brown canvas barista apron matching reference image:
    skirt, bib, front pouch pocket, neck strap, waist ties + back bow, and chest badge."""
    apron_parts = []

    # 1. Skirt wrap (just above knees y=0.39 up to waist y=0.955, wraps front + sides)
    SR, SC = 16, 26
    s_ys = np.linspace(0.39, 0.955, SR)
    s_grid = np.zeros((SR, SC, 3), dtype=np.float64)
    su = np.zeros((SR, SC), dtype=np.float64)
    sv = np.zeros((SR, SC), dtype=np.float64)
    for ri, y in enumerate(s_ys):
        t = (y - 0.39) / (0.955 - 0.39)  # 0 bottom hem, 1 waist
        # Half-angle sweep around front (+Z = pi/2): wider at hem, wraps further at waist
        half_span = math.radians(118.0 - 20.0 * t)
        angs = np.linspace(0.5 * math.pi - half_span, 0.5 * math.pi + half_span, SC)
        # Skirt contour clears trousers generously (+1.6..2.6 cm) and flares gently downward
        flare = (1.0 - t) * 0.025
        rx = np.interp(y, [0.39, 0.62, 0.78, 0.88, 0.955], [0.172, 0.172, 0.175, 0.162, 0.140]) + flare
        rzf = np.interp(y, [0.39, 0.62, 0.78, 0.88, 0.955], [0.102, 0.112, 0.125, 0.135, 0.125]) + flare * 0.95
        rzb = np.interp(y, [0.39, 0.78, 0.955], [0.098, 0.134, 0.120]) + flare * 0.7
        cz = np.interp(y, [0.39, 0.65, 0.85, 0.955], [-0.020, -0.012, -0.008, -0.004])
        for ci, ang in enumerate(angs):
            ca = math.cos(ang); sa = math.sin(ang)
            rz = rzf if sa >= 0.0 else rzb
            pleat = 0.003 * (1.0 - t) * math.cos(5.0 * (ang - 0.5 * math.pi))
            x = (rx + pleat) * math.copysign(abs(ca) ** 0.88, ca)
            z = cz + (rz + pleat) * math.copysign(abs(sa) ** 0.88, sa)
            s_grid[ri, ci] = [x, y, z]
            # Dedicated skirt UV band (u=0.04..0.54, v=0.04..0.48) — zero bleed from pocket!
            su[ri, ci] = 0.04 + 0.50 * (ci / (SC - 1))
            sv[ri, ci] = 0.04 + 0.44 * t
    ps, uvs, tris = make_grid_slab(s_grid, su, sv, thickness=0.0055, ref_normal=np.array([0, 0, 1]))
    # Closely track leg bones on left/right panels so walking thighs stay cleanly behind the apron
    below = smoothstep(0.92, 0.72, ps[:, 1])
    side_blend = 0.5 + 0.5 * np.tanh(ps[:, 0] / 0.032)
    w_l = below * side_blend * 0.94
    w_r = below * (1.0 - side_blend) * 0.94
    w_root = np.maximum(0.06, 1.0 - w_l - w_r)
    js, ws = make_weights([
        (np.full(len(ps), J_ROOT), w_root),
        (np.full(len(ps), J_L_UP), w_l),
        (np.full(len(ps), J_R_UP), w_r),
    ])
    apron_parts.append(make_mesh_part(ps, uvs, tris, js, ws))

    # 2. Bib (waist y=0.945 -> upper chest y=1.242), curved cleanly proud of polo shirt
    BR, BC = 12, 17
    b_ys = np.linspace(0.945, 1.242, BR)
    b_grid = np.zeros((BR, BC, 3), dtype=np.float64)
    bu = np.zeros((BR, BC), dtype=np.float64)
    bv = np.zeros((BR, BC), dtype=np.float64)
    for ri, y in enumerate(b_ys):
        t = (y - 0.945) / (1.242 - 0.945)
        hw = np.interp(t, [0.0, 0.40, 0.80, 1.0], [0.132, 0.122, 0.102, 0.088])
        extra = np.interp(t, [0.0, 0.30, 0.65, 1.0], [0.011, 0.012, 0.012, 0.009])
        for ci in range(BC):
            fc = ci / (BC - 1)
            x = -hw + 2.0 * hw * fc
            b_grid[ri, ci] = torso_front_pt(y, x, extra=extra)
            # Dedicated bib UV band (u=0.04..0.54, v=0.52..0.96)
            bu[ri, ci] = 0.04 + 0.50 * fc
            bv[ri, ci] = 0.52 + 0.44 * t
    pb, uvb, trib = make_grid_slab(b_grid, bu, bv, thickness=0.0055, ref_normal=np.array([0, 0, 1]))
    jb, wb = make_weights([(np.full(len(pb), J_ROOT), np.ones(len(pb)))])
    apron_parts.append(make_mesh_part(pb, uvb, trib, jb, wb))

    # 3. Front pouch pocket (y=0.56..0.755, x=-0.100..+0.100) proud on apron skirt
    PR, PC = 8, 12
    pk_ys = np.linspace(0.56, 0.755, PR)
    pk_grid = np.zeros((PR, PC, 3), dtype=np.float64)
    pku = np.zeros((PR, PC), dtype=np.float64)
    pkv = np.zeros((PR, PC), dtype=np.float64)
    for ri, y in enumerate(pk_ys):
        t = (y - 0.39) / (0.955 - 0.39)
        flare = (1.0 - t) * 0.025
        rzf = np.interp(y, [0.39, 0.62, 0.78, 0.88, 0.955], [0.102, 0.112, 0.125, 0.135, 0.125]) + flare * 0.95
        rx = np.interp(y, [0.39, 0.62, 0.78, 0.88, 0.955], [0.172, 0.172, 0.175, 0.162, 0.140]) + flare
        cz = np.interp(y, [0.39, 0.65, 0.85, 0.955], [-0.020, -0.012, -0.008, -0.004])
        hw = 0.098
        for ci in range(PC):
            fc = ci / (PC - 1)
            x = -hw + 2.0 * hw * fc
            nx = np.clip(x / rx, -0.95, 0.95)
            sa = math.sqrt(max(1.0 - nx * nx, 0.04))
            z = cz + rzf * (sa ** 0.88) + 0.010
            pk_grid[ri, ci] = [x, y, z]
            pku[ri, ci] = fc
            pkv[ri, ci] = ri / (PR - 1)
    # Dedicated pocket UV band (u=0.58..0.96, v=0.06..0.38)
    pku = 0.58 + 0.38 * pku
    pkv = 0.06 + 0.32 * pkv
    ppk, uvpk, tripk = make_grid_slab(pk_grid, pku, pkv, thickness=0.007, ref_normal=np.array([0, 0, 1]))
    p_below = smoothstep(0.92, 0.72, ppk[:, 1])
    p_side = 0.5 + 0.5 * np.tanh(ppk[:, 0] / 0.032)
    w_pl = p_below * p_side * 0.94
    w_pr = p_below * (1.0 - p_side) * 0.94
    w_pr0 = np.maximum(0.06, 1.0 - w_pl - w_pr)
    jpk, wpk = make_weights([
        (np.full(len(ppk), J_ROOT), w_pr0),
        (np.full(len(ppk), J_L_UP), w_pl),
        (np.full(len(ppk), J_R_UP), w_pr),
    ])
    apron_parts.append(make_mesh_part(ppk, uvpk, tripk, jpk, wpk))

    # 4. Neck strap looping from bib top-left (+0.078) over shoulder, behind neck, to bib top-right (-0.078)
    ns_pts = []
    # Left front rise
    for t in np.linspace(0.0, 1.0, 6):
        y = 1.236 + 0.072 * t
        x = 0.078 - 0.020 * t
        ns_pts.append(torso_front_pt(y, x, extra=0.009 + 0.003 * t))
    # Over left shoulder (hugging snug collar edge)
    ns_pts.append(np.array([0.058, 1.314, -0.004]))
    ns_pts.append(np.array([0.058, 1.314, -0.034]))
    ns_pts.append(np.array([0.050, 1.309, -0.068]))
    # Around back of neck under hair (hair bottom back is y=1.3297)
    for a in np.linspace(0.30, -0.30, 7):
        ang = -0.5 * math.pi + a * math.pi
        p = torso_radius_pt(1.305, ang, extra=0.011)
        ns_pts.append(p)
    # Over right shoulder
    ns_pts.append(np.array([-0.050, 1.309, -0.068]))
    ns_pts.append(np.array([-0.058, 1.314, -0.034]))
    ns_pts.append(np.array([-0.058, 1.314, -0.004]))
    # Right front drop
    for t in np.linspace(1.0, 0.0, 6):
        y = 1.236 + 0.072 * t
        x = -0.078 + 0.020 * t
        ns_pts.append(torso_front_pt(y, x, extra=0.009 + 0.003 * t))
    ns_pts = np.array(ns_pts, dtype=np.float64)

    def strap_normal(i, p, t):
        d = np.array([p[0], 0.0, p[2] + 0.032])
        if p[1] > 1.315 and abs(p[2] + 0.025) < 0.045:
            return np.array([0.0, 1.0, 0.0])
        return d / max(np.linalg.norm(d), 1e-6)

    pns, uvns, trins = make_ribbon(ns_pts, lambda i: 0.020, strap_normal, thick=0.0045)
    jns, wns = make_weights([(np.full(len(pns), J_ROOT), np.ones(len(pns)))])
    apron_parts.append(make_mesh_part(pns, uvns, trins, jns, wns))

    # 5. Waistband strap wrapping all the way around waist (y=0.945) to back center
    wa_angs = np.linspace(0.0, 2.0 * math.pi, 34, endpoint=False)
    wa_pts = []
    # Adjust waistband rx/rz to hug smoothly over tucked waist trousers & skirt
    for a in wa_angs:
        rx, rzf, rzb = 0.138, 0.126, 0.114
        ca, sa = math.cos(a), math.sin(a)
        rz = rzf if sa >= 0.0 else rzb
        wa_pts.append(np.array([rx * math.copysign(abs(ca) ** 0.88, ca), 0.946, -0.004 + rz * math.copysign(abs(sa) ** 0.88, sa)]))
    wa_pts.append(wa_pts[0].copy())
    wa_pts = np.array(wa_pts, dtype=np.float64)
    pwa, uvwa, triwa = make_ribbon(wa_pts, lambda i: 0.024, lambda i, p, t: np.array([p[0], 0.0, p[2] + 0.004]), thick=0.0055)
    jwa, wwa = make_weights([(np.full(len(pwa), J_ROOT), np.ones(len(pwa)))])
    apron_parts.append(make_mesh_part(pwa, uvwa, triwa, jwa, wwa))

    # 6. Back bow knot + 2 loops + 2 dangling tails flush against back waistband (-0.118)
    knot_c = np.array([0.0, 0.944, -0.122])
    km = 10
    krings = []
    for yy in np.linspace(0.930, 0.958, 4):
        ang = np.linspace(0.0, 2.0 * math.pi, km, endpoint=False)
        krings.append(np.stack([0.015 * np.cos(ang), np.full(km, yy), -0.121 + 0.010 * np.sin(ang)], axis=1))
    pkn, uvkn, trikn = make_closed_tube(krings, cap_start=True, cap_end=True)
    jkn, wkn = make_weights([(np.full(len(pkn), J_ROOT), np.ones(len(pkn)))])
    apron_parts.append(make_mesh_part(pkn, uvkn, trikn, jkn, wkn))

    for side in [1.0, -1.0]:
        # Bow loop
        lt = np.linspace(0.0, 2.0 * math.pi, 14)
        lpts = np.stack([
            side * (0.010 + 0.042 * (1.0 - np.cos(lt)) * 0.5),
            0.944 + 0.024 * np.sin(lt),
            -0.125 - 0.016 * np.sin(0.5 * lt) ** 2,
        ], axis=1)
        plp, uvlp, trilp = make_ribbon(lpts, lambda i: 0.020, lambda i, p, t: np.array([0.0, 0.0, -1.0]), thick=0.0045)
        jlp, wlp = make_weights([(np.full(len(plp), J_ROOT), np.ones(len(plp)))])
        apron_parts.append(make_mesh_part(plp, uvlp, trilp, jlp, wlp))
        # Dangling ribbon tail
        tt = np.linspace(0.0, 1.0, 8)
        tpts = np.stack([
            side * (0.012 + 0.036 * tt + 0.006 * np.sin(tt * math.pi)),
            0.936 - 0.145 * tt,
            -0.127 - 0.018 * (tt ** 0.7) - 0.006 * np.sin(tt * math.pi),
        ], axis=1)
        ptl, uvtl, tritl = make_ribbon(tpts, lambda i: 0.020, lambda i, p, t: np.array([side * 0.25, 0.0, -1.0]), thick=0.0042)
        jtl, wtl = make_weights([(np.full(len(ptl), J_ROOT), np.ones(len(ptl)))])
        apron_parts.append(make_mesh_part(ptl, uvtl, tritl, jtl, wtl))

    # 7. Staff Name Badge on upper-left chest of apron (character's left = +X, viewer's right!)
    b_g = np.zeros((3, 3, 3), dtype=np.float64)
    bx0, bx1 = 0.028, 0.080
    by0, by1 = 1.178, 1.203
    for ri, y in enumerate(np.linspace(by0, by1, 3)):
        for ci, x in enumerate(np.linspace(bx0, bx1, 3)):
            b_g[ri, ci] = torso_front_pt(y, x, extra=0.0172)
    b_u = np.tile(np.array([[0.0, 0.5, 1.0]]), (3, 1))
    b_v = np.tile(np.array([[1.0], [0.5], [0.0]]), (1, 3))
    pbg, uvbg, tribg = make_grid_slab(b_g, b_u, b_v, thickness=0.0038, ref_normal=np.array([0, 0, 1]))
    jbg, wbg = make_weights([(np.full(len(pbg), J_ROOT), np.ones(len(pbg)))])
    badge_part = make_mesh_part(pbg, uvbg, tribg, jbg, wbg)

    return merge_parts(apron_parts), badge_part


# -----------------------------------------------------------------------------
# Procedural PBR texture generators (baked straight into GLB!)
# -----------------------------------------------------------------------------
def png_bytes(img: Image.Image) -> bytes:
    bio = io.BytesIO()
    img.save(bio, format="PNG", optimize=True)
    return bio.getvalue()


def make_polo_tex():
    W, H = 512, 512
    rng = np.random.default_rng(11)
    y = np.linspace(0.0, 1.0, H)[:, None]  # v=0 top in PIL; remember glTF v=0 is bottom!
    x = np.linspace(0.0, 1.0, W)[None, :]
    base = np.array([232.0, 219.0, 194.0])  # Warm cream polo (#E8DBC2)
    img = np.broadcast_to(base, (H, W, 3)).copy()
    # Subtle pique cotton knit texture
    weave = 3.0 * np.sin(x * 260 * np.pi) * np.sin(y * 260 * np.pi) + rng.normal(0, 1.8, (H, W))
    img += weave[..., None]
    # Gentle vertical waist/hem AO (remember flipud for glTF v=0 bottom!)
    ao = 1.0 - 0.11 * ((1.0 - y) ** 3) - 0.06 * (np.abs(x - 0.5) * 2.0) ** 3
    img *= ao[..., None]
    pil = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB")
    dr = ImageDraw.Draw(pil)
    # Flip coordinates: glTF v=1 is y=0 in PIL; v=0 is y=511
    # Hem double-stitch near bottom (v=0.05..0.08 -> y=470..486)
    dr.line([(0, 480), (W, 480)], fill=(195, 179, 152), width=2)
    dr.line([(0, 486), (W, 486)], fill=(195, 179, 152), width=1)
    # Subtle collar edge stitch near top (v=0.80..0.95)
    dr.line([(0, 26), (W, 26)], fill=(198, 182, 156), width=2)
    # Front placket center stitching + 2 pearl buttons (u=0.5, v=0.68..0.90 -> y=51..164)
    dr.rectangle([W // 2 - 14, 48, W // 2 + 14, 175], fill=(224, 210, 184), outline=(186, 170, 144), width=2)
    for by in [92, 138]:
        dr.ellipse([W // 2 - 5, by - 5, W // 2 + 5, by + 5], fill=(244, 237, 224), outline=(156, 140, 118), width=1)
    # Short sleeve hem stitching around v=0.28..0.32 -> y=348..368
    return png_bytes(pil.transpose(Image.FLIP_TOP_BOTTOM))


def make_trousers_tex():
    W, H = 512, 512
    rng = np.random.default_rng(22)
    y = np.linspace(0.0, 1.0, H)[:, None]
    x = np.linspace(0.0, 1.0, W)[None, :]
    base = np.array([58.0, 49.0, 43.0])  # Dark charcoal-brown twill (#3A312B)
    img = np.broadcast_to(base, (H, W, 3)).copy()
    twill = 2.6 * np.sin((x + y) * 320 * np.pi) + rng.normal(0, 1.8, (H, W))
    img += twill[..., None]
    # Subtle shading lower ankle AO + vertical leg highlight
    ao = 1.0 - 0.14 * (y ** 2.4) + 0.06 * np.cos((x - 0.5) * 4.0 * np.pi)
    img *= ao[..., None]
    pil = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB")
    dr = ImageDraw.Draw(pil)
    # Waistband stitch near top (v=0.95 -> y=26)
    dr.rectangle([0, 0, W, 28], fill=(50, 42, 37))
    dr.line([(0, 28), (W, 28)], fill=(84, 70, 58), width=2)
    # Ankle cuff double stitch near bottom (v=0.04 -> y=492)
    dr.line([(0, 492), (W, 492)], fill=(82, 68, 56), width=2)
    # Subtle center front fly seam
    dr.line([(W // 2, 28), (W // 2, 92)], fill=(40, 33, 28), width=2)
    return png_bytes(pil.transpose(Image.FLIP_TOP_BOTTOM))


def make_apron_tex():
    W, H = 512, 512
    rng = np.random.default_rng(33)
    y = np.linspace(0.0, 1.0, H)[:, None]
    x = np.linspace(0.0, 1.0, W)[None, :]
    base = np.array([96.0, 66.0, 47.0])  # Rich chocolate duck canvas (#60422F)
    img = np.broadcast_to(base, (H, W, 3)).copy()
    canvas = 3.2 * (np.sin(x * 290 * np.pi) + np.sin(y * 290 * np.pi)) * 0.5 + rng.normal(0, 2.5, (H, W))
    img += canvas[..., None]
    # Natural warm-canvas vertical light gradient and faint side fold shadow
    fold = 1.0 + 0.06 * np.sin(x * 5.0 * np.pi) - 0.10 * (y ** 2.2)
    img *= fold[..., None]
    pil = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB")
    dr = ImageDraw.Draw(pil)
    stitch = (138, 99, 68)
    # Skirt hem stitching (dedicated UV u=0.04..0.54, v=0.04..0.48 -> x=20..276, y=266..491)
    dr.rectangle([22, 268, 274, 488], outline=stitch, width=3)
    # Bib border stitching (dedicated UV u=0.04..0.54, v=0.52..0.96 -> x=20..276, y=20..246)
    dr.rectangle([22, 22, 274, 244], outline=stitch, width=3)
    # Front pouch pocket stitched border (dedicated UV u=0.58..0.96, v=0.06..0.38 -> x=297..491, y=317..481)
    dr.rectangle([300, 320, 488, 478], outline=stitch, width=3)
    dr.line([(300, 336), (488, 336)], fill=stitch, width=2)
    return png_bytes(pil.transpose(Image.FLIP_TOP_BOTTOM))


def make_badge_tex():
    W, H = 256, 128
    pil = Image.new("RGB", (W, H), (242, 243, 245))
    dr = ImageDraw.Draw(pil)
    # Brushed silver frame
    dr.rectangle([0, 0, W - 1, H - 1], outline=(168, 174, 180), width=12)
    # Subtle inner header bar matching reference badge
    dr.rectangle([22, 26, W - 23, 52], fill=(82, 86, 94))
    # Subtle name placeholder line
    dr.rectangle([38, 74, W - 70, 88], fill=(166, 170, 176))
    return png_bytes(pil)


def make_skin_tex():
    W, H = 256, 256
    # Matches AvatarBody wrist rendered luminance slightly warmer to blend seamlessly
    y = np.linspace(0.0, 1.0, H)[:, None]
    top_c = np.array([194.0, 126.0, 82.0])
    bot_c = np.array([203.0, 134.0, 88.0])
    rgb = top_c[None, None, :] * (1.0 - y[..., None]) + bot_c[None, None, :] * y[..., None]
    # Subtle soft shading near top sleeve edge (AO under sleeve hem)
    ao = 1.0 - 0.14 * np.exp(-((y - 0.08) / 0.10) ** 2)
    rgb = np.clip(rgb * ao[..., None], 0, 255).astype(np.uint8)
    rgb = np.repeat(rgb, W, axis=1)
    return png_bytes(Image.fromarray(rgb, "RGB").transpose(Image.FLIP_TOP_BOTTOM))


def make_brown_shoe_tex(src_bytes: bytes):
    im = Image.open(io.BytesIO(src_bytes)).convert("RGB")
    arr = np.asarray(im, dtype=np.float32) / 255.0
    # Use girl_shoes.jpg luminance so existing laces/eyelets/stitching shading stays!
    lum = 0.299 * arr[..., 0] + 0.587 * arr[..., 1] + 0.114 * arr[..., 2]
    # Normalize softly so white leather turns rich warm brown
    shade = np.clip(0.50 + 0.58 * lum, 0.32, 1.08)
    leather = np.array([0.36, 0.23, 0.16], dtype=np.float32)
    out = np.clip(shade[..., None] * leather[None, None, :] * 255.0, 0, 255).astype(np.uint8)
    return png_bytes(Image.fromarray(out, "RGB"))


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
        idx = len(self.bufferViews)
        self.bufferViews.append(bv)
        return idx

    def add_acc(self, arr, comp_type, atype, target=None, minmax=False) -> int:
        arr = np.ascontiguousarray(arr)
        bv = self.add_bytes(arr.tobytes(), target=target)
        a = {
            "bufferView": bv,
            "componentType": comp_type,
            "count": int(arr.shape[0]),
            "type": atype,
        }
        if minmax:
            a["min"] = np.min(arr, axis=0).astype(float).tolist()
            a["max"] = np.max(arr, axis=0).astype(float).tolist()
        idx = len(self.accessors)
        self.accessors.append(a)
        return idx

    def add_image_bytes(self, data: bytes, mime: str) -> int:
        bv = self.add_bytes(data)
        idx = len(self.images)
        self.images.append({"bufferView": bv, "mimeType": mime})
        return idx

    def add_texture(self, img_idx: int) -> int:
        idx = len(self.textures)
        self.textures.append({"source": img_idx, "sampler": 0})
        return idx

    def add_material(self, name, tex_idx=None, color=None, metallic=0.0, roughness=0.85, alpha=None, double_sided=True):
        pbr = {"metallicFactor": float(metallic), "roughnessFactor": float(roughness)}
        if tex_idx is not None:
            pbr["baseColorTexture"] = {"index": int(tex_idx)}
        if color is not None:
            pbr["baseColorFactor"] = [float(c) for c in color]
        m = {"name": name, "pbrMetallicRoughness": pbr, "doubleSided": bool(double_sided)}
        if alpha is not None:
            m["alphaMode"] = alpha
            if alpha == "MASK":
                m["alphaCutoff"] = 0.5
        idx = len(self.materials)
        self.materials.append(m)
        return idx

    def make_primitive(self, part, mat_idx: int):
        attrs = {
            "POSITION": self.add_acc(part["pos"].astype("<f4"), 5126, "VEC3", target=34962, minmax=True),
            "NORMAL": self.add_acc(part["nrm"].astype("<f4"), 5126, "VEC3", target=34962),
            "TEXCOORD_0": self.add_acc(part["uv"].astype("<f4"), 5126, "VEC2", target=34962),
            "JOINTS_0": self.add_acc(part["jnt"].astype("<u2"), 5123, "VEC4", target=34962),
            "WEIGHTS_0": self.add_acc(part["wgt"].astype("<f4"), 5126, "VEC4", target=34962),
        }
        ind = self.add_acc(part["tri"].reshape(-1).astype("<u4"), 5125, "SCALAR", target=34963)
        return {"attributes": attrs, "indices": ind, "material": int(mat_idx), "mode": 4}


def main():
    g, blob = read_glb(SRC_GLB)
    src_mats = g["materials"]
    src_prims = {src_mats[p["material"]]["name"]: p for p in g["meshes"][0]["primitives"]}

    def extract_orig(name):
        p = src_prims[name]
        return {
            "pos": read_accessor(g, blob, p["attributes"]["POSITION"]).astype(np.float32),
            "nrm": read_accessor(g, blob, p["attributes"]["NORMAL"]).astype(np.float32),
            "uv": read_accessor(g, blob, p["attributes"]["TEXCOORD_0"]).astype(np.float32),
            "jnt": read_accessor(g, blob, p["attributes"]["JOINTS_0"]).astype(np.uint16),
            "wgt": read_accessor(g, blob, p["attributes"]["WEIGHTS_0"]).astype(np.float32),
            "tri": read_accessor(g, blob, p["indices"]).reshape(-1, 3).astype(np.uint32),
        }

    def image_raw(img_idx):
        im = g["images"][img_idx]
        bv = g["bufferViews"][im["bufferView"]]
        return blob[bv["byteOffset"] : bv["byteOffset"] + bv["byteLength"]], im.get("mimeType", "image/jpeg")

    b = GlbBuilder()
    prims_out = []

    # 1. Keep AvatarHead, eyeballs, glasses, haircut intact!
    for keep_name in ["AvatarHead", "AvatarLeftEyeball", "AvatarRightEyeball", "glasses", "haircut"]:
        sm = src_mats[[m["name"] for m in src_mats].index(keep_name)]
        im_idx = sm["pbrMetallicRoughness"]["baseColorTexture"]["index"]
        raw_im, mime = image_raw(im_idx)
        tex_i = b.add_texture(b.add_image_bytes(raw_im, mime))
        mat_i = b.add_material(keep_name, tex_idx=tex_i, roughness=0.85, alpha=sm.get("alphaMode"))
        prims_out.append(b.make_primitive(extract_orig(keep_name), mat_i))

    # 2. Keep AvatarBody hands only (bare legs dropped since trousers cover them!)
    body_orig = extract_orig("AvatarBody")
    hands_part = keep_hand_triangles(
        body_orig["pos"], body_orig["tri"], body_orig["uv"], body_orig["nrm"], body_orig["jnt"], body_orig["wgt"]
    )
    body_raw, body_mime = image_raw(0)
    body_tex = b.add_texture(b.add_image_bytes(body_raw, body_mime))
    body_mat = b.add_material("AvatarBody", tex_idx=body_tex, roughness=0.80)
    prims_out.append(b.make_primitive(hands_part, body_mat))

    # 3. Shoes: keep exact geometry/weights, brown leather upper + dark espresso sole
    shoes_orig = extract_orig("outfit_shoes")
    shoe_upper, shoe_sole = split_shoe_parts(
        shoes_orig["pos"], shoes_orig["tri"], shoes_orig["uv"], shoes_orig["nrm"], shoes_orig["jnt"], shoes_orig["wgt"]
    )
    shoe_raw, _ = image_raw(7)
    shoe_tex = b.add_texture(b.add_image_bytes(make_brown_shoe_tex(shoe_raw), "image/png"))
    shoe_u_mat = b.add_material("StaffShoeUpper", tex_idx=shoe_tex, roughness=0.68)
    shoe_s_mat = b.add_material("StaffShoeSole", color=[0.13, 0.09, 0.07, 1.0], roughness=0.92)
    prims_out.append(b.make_primitive(shoe_upper, shoe_u_mat))
    prims_out.append(b.make_primitive(shoe_sole, shoe_s_mat))

    # 4. New Cafe Staff attire parts
    polo_part, neck_part = build_polo_and_neck()
    forearms_part = build_forearms()
    trousers_part = build_trousers()
    apron_part, badge_part = build_apron_and_badge()

    skin_tex = b.add_texture(b.add_image_bytes(make_skin_tex(), "image/png"))
    skin_mat = b.add_material("StaffSkin", tex_idx=skin_tex, roughness=0.78)
    prims_out.append(b.make_primitive(merge_parts([forearms_part, neck_part]), skin_mat))

    polo_tex = b.add_texture(b.add_image_bytes(make_polo_tex(), "image/png"))
    polo_mat = b.add_material("StaffPolo", tex_idx=polo_tex, roughness=0.88)
    prims_out.append(b.make_primitive(polo_part, polo_mat))

    trousers_tex = b.add_texture(b.add_image_bytes(make_trousers_tex(), "image/png"))
    trousers_mat = b.add_material("StaffTrousers", tex_idx=trousers_tex, roughness=0.88)
    prims_out.append(b.make_primitive(trousers_part, trousers_mat))

    apron_tex = b.add_texture(b.add_image_bytes(make_apron_tex(), "image/png"))
    apron_mat = b.add_material("StaffApron", tex_idx=apron_tex, roughness=0.92)
    prims_out.append(b.make_primitive(apron_part, apron_mat))

    badge_tex = b.add_texture(b.add_image_bytes(make_badge_tex(), "image/png"))
    badge_mat = b.add_material("StaffBadge", tex_idx=badge_tex, metallic=0.18, roughness=0.35)
    prims_out.append(b.make_primitive(badge_part, badge_mat))

    # 5. Preserve exact 9-bone skeleton and inverseBindMatrices from girl.glb!
    ibm_raw = read_accessor(g, blob, g["skins"][0]["inverseBindMatrices"]).astype("<f4")
    ibm_acc = b.add_acc(ibm_raw, 5126, "MAT4")

    # Assemble GLTF JSON
    out_nodes = [dict(n) for n in g["nodes"]]
    out_doc = {
        "asset": {
            "version": "2.0",
            "generator": "Intropia / Pipeline/female_staff_npc.py",
            "extras": {
                "title": "Femae_StaffNPC_Intropia (adapted from Indian Teen In Shorts, Female)",
                "author": "Pixel_Monster (https://sketchfab.com/ar.jethin) / Intropia attire adaptation",
                "license": "CC-BY-4.0 (http://creativecommons.org/licenses/by/4.0/)",
                "source": "https://sketchfab.com/3d-models/indian-teen-in-shorts-female-a9e39f6c8e214776a02bfce983ec093f",
                "changes": "Replaced hoodie, shorts, bare legs and sneaker color with Intropia Cafe Staff NPC attire while preserving original head, hair, glasses, hands, shoe mesh and 9-bone rig.",
            },
        },
        "scene": 0,
        "scenes": [{"nodes": [0, 9]}],
        "nodes": out_nodes,
        "skins": [{"joints": list(range(9)), "inverseBindMatrices": ibm_acc}],
        "meshes": [{"name": "Femae_StaffNPC_Intropia", "primitives": prims_out}],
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

    # Stats
    new_tris = sum(len(x["tri"]) for x in [polo_part, neck_part, forearms_part, trousers_part, apron_part, badge_part])
    print(f"Wrote {OUT_GLB} ({total_len / (1024*1024):.2f} MB)")
    print(f"  Added garment tris: {new_tris}")
    print(f"  Polo={len(polo_part['tri'])}, Neck={len(neck_part['tri'])}, Forearms={len(forearms_part['tri'])}, Trousers={len(trousers_part['tri'])}, Apron={len(apron_part['tri'])}, Badge={len(badge_part['tri'])}")
    print(f"  Kept Hands={len(hands_part['tri'])}, ShoeUpper={len(shoe_upper['tri'])}, ShoeSole={len(shoe_sole['tri'])}")


if __name__ == "__main__":
    main()
