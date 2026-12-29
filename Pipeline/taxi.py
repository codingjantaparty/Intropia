"""Intropia conversion of solid3DDD's CC BY 4.0 Taxi 2 model. See Play/Vehicle-credits.txt.
Run from the MCV folder with the original GLB at Temp/taxi-source.glb.
"""
from collections import defaultdict
import json
import struct
from pathlib import Path
import numpy as np
import crowd_io as io

io.read("Temp/taxi-source.glb")
g = io.g
src_bin = bytes(io.b)
assert "0b5310fbf2c14b3e807c63f2ee1ca7bf" in g["asset"]["extras"]["source"]

def mat_of(n):
    if "matrix" in n:
        return np.array(n["matrix"], dtype=float).reshape(4, 4).T
    M = np.eye(4, dtype=float)
    s = n.get("scale", [1, 1, 1])
    t = n.get("translation", [0, 0, 0])
    x, y, z, w = n.get("rotation", [0, 0, 0, 1])
    R = np.array([
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w),     2 * (x * z + y * w)],
        [2 * (x * y + z * w),     1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w),     2 * (y * z + x * w),     1 - 2 * (x * x + y * y)],
    ], dtype=float)
    M[:3, :3] = R * np.array(s, dtype=float)
    M[:3, 3] = t
    return M

# Collect world-space primitives grouped by parent node name.
parts_by_node = defaultdict(list)
def walk(idx, parent, owner_name=""):
    n = g["nodes"][idx]
    M = parent @ mat_of(n)
    name = n.get("name", "")
    current = name if name in (
        "lgnWFL_1", "lgnWFR_9", "lgnWRL_8", "lgnWRR_10",
        "signGlass_13", "taxiSignLgn_14", "lgnSteer_2", "lights_11"
    ) else owner_name
    if "mesh" in n:
        mesh = g["meshes"][n["mesh"]]
        for p in mesh["primitives"]:
            attrs = p["attributes"]
            v = io.data(attrs["POSITION"]).astype(np.float32) @ M[:3, :3].T + M[:3, 3]
            nrm = io.data(attrs["NORMAL"]).astype(np.float32) @ M[:3, :3].T
            nrm /= np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-7)
            uv = io.data(attrs["TEXCOORD_0"]).astype(np.float32)
            idx_arr = io.data(p["indices"]).reshape(-1, 3).astype(np.uint32)
            parts_by_node[current or "Body"].append((p["material"], v, nrm, uv, idx_arr))
    for c in n.get("children", []):
        walk(c, M, current)

for root in g["scenes"][g.get("scene", 0)]["nodes"]:
    walk(root, np.eye(4))

# Center horizontally and longitudinally, and place tyres on y=0.
# Mirror X for right-hand drive (matching Dublin, Kamraz and Patrol),
# except the roof TAXI sign so its lettering remains readable.
OFFSET = np.array([0.005, -0.007, -0.130], dtype=np.float32)
NO_MIRROR = {"signGlass_13", "taxiSignLgn_14"}

def xform(v, nrm, f, mirror):
    v = (v + OFFSET).astype(np.float32)
    nrm = nrm.astype(np.float32).copy()
    if mirror:
        v[:, 0] = -v[:, 0]
        nrm[:, 0] = -nrm[:, 0]
        f = f[:, [0, 2, 1]].copy()
    return v, nrm, f

# After X-mirroring, original left wheels become right wheels and vice versa.
WHEEL_MAP = {
    "FrontLeft":  "lgnWFR_9",
    "FrontRight": "lgnWFL_1",
    "RearLeft":   "lgnWRR_10",
    "RearRight":  "lgnWRL_8",
}
WHEEL_SRC = set(WHEEL_MAP.values())
NAMES = ["Body", "FrontLeft", "FrontRight", "RearLeft", "RearRight"]

# Compute wheel centers after mirroring/centering.
centers = [np.zeros(3, dtype=np.float32)]
wheel_radii = []
for out_name in NAMES[1:]:
    src_name = WHEEL_MAP[out_name]
    pts = []
    for mat_i, v, nrm, uv, f in parts_by_node[src_name]:
        vt, _, _ = xform(v, nrm, f, mirror=True)
        pts.append(vt)
    all_v = np.vstack(pts)
    mn, mx = all_v.min(0), all_v.max(0)
    ctr = (mn + mx) * 0.5
    centers.append(ctr)
    wheel_radii.append((out_name, np.round(ctr, 4).tolist(), round(float((mx[1] - mn[1]) * 0.5), 4)))

print("Wheel centers & radii:", wheel_radii)

# Measure steering wheel, headlights, and taillights after transform.
for key in ("lgnSteer_2", "lights_11"):
    for mat_i, v, nrm, uv, f in parts_by_node[key]:
        vt, _, _ = xform(v, nrm, f, mirror=True)
        mname = g["materials"][mat_i]["name"]
        print(f"Marker {key} ({mname}): min={np.round(vt.min(0),3).tolist()} max={np.round(vt.max(0),3).tolist()} ctr={np.round((vt.min(0)+vt.max(0))*0.5,3).tolist()}")

# Group output primitives by (target_node_index, material_index).
groups = [defaultdict(list) for _ in NAMES]
body_pts = []
for src_name, plist in parts_by_node.items():
    if src_name in WHEEL_SRC:
        out_idx = NAMES.index(next(k for k, v in WHEEL_MAP.items() if v == src_name))
        mirror = True
    else:
        out_idx = 0
        mirror = src_name not in NO_MIRROR
    for mat_i, v, nrm, uv, f in plist:
        vt, nt, ft = xform(v, nrm, f, mirror=mirror)
        if out_idx == 0:
            body_pts.append(vt)
        vt = vt - centers[out_idx]
        groups[out_idx][mat_i].append((vt, nt, uv, ft))

all_body = np.vstack(body_pts)
print("Body bounds:", np.round(all_body.min(0), 4).tolist(), "to", np.round(all_body.max(0), 4).tolist())

# Start a fresh binary buffer preserving only the image bufferViews from source.
out_buf = bytearray()
out_bvs = []
out_accs = []

def add_bv(raw_bytes, target=None):
    pad = (-len(out_buf)) % 4
    if pad:
        out_buf.extend(b"\x00" * pad)
    off = len(out_buf)
    out_buf.extend(raw_bytes)
    bv = {"buffer": 0, "byteOffset": off, "byteLength": len(raw_bytes)}
    if target is not None:
        bv["target"] = target
    out_bvs.append(bv)
    return len(out_bvs) - 1

def add_acc(arr, kind, comp_type=5126, target=34962):
    arr = np.ascontiguousarray(arr)
    bv = add_bv(arr.tobytes(), target=target)
    acc = {"bufferView": bv, "componentType": comp_type, "count": len(arr), "type": kind}
    if kind == "VEC3":
        acc["min"] = arr.min(0).astype(float).tolist()
        acc["max"] = arr.max(0).astype(float).tolist()
    out_accs.append(acc)
    return len(out_accs) - 1

# Copy images verbatim into the new GLB buffer.
out_images = []
for img in g.get("images", []):
    src_bv = g["bufferViews"][img["bufferView"]]
    off = src_bv.get("byteOffset", 0)
    raw = src_bin[off:off + src_bv["byteLength"]]
    new_bv = add_bv(raw)
    new_img = {"bufferView": new_bv, "mimeType": img["mimeType"]}
    if "name" in img:
        new_img["name"] = img["name"]
    out_images.append(new_img)

# Copy textures & samplers, and rename key materials so shared car code handles lights & glass.
RENAME_MAT = {
    "glass": "Windows",
    "headlight": "DRLs",
    "tailight": "RedMain",
}
out_mats = []
for m in g["materials"]:
    mc = json.loads(json.dumps(m))
    old = mc["name"]
    if old in RENAME_MAT:
        mc["name"] = RENAME_MAT[old]
    if old == "glass":
        mc["alphaMode"] = "BLEND"
        mc["doubleSided"] = True
    if old in ("body", "parts", "undercar"):
        mc["doubleSided"] = True
    # Slight roughness tweak on yellow taxi paint so it catches evening light nicely.
    if old == "body":
        mc["pbrMetallicRoughness"]["roughnessFactor"] = 0.48
        mc["pbrMetallicRoughness"]["metallicFactor"] = 0.18
    out_mats.append(mc)

out_meshes = []
out_nodes = []
for k, batches in enumerate(groups):
    out_nodes.append({
        "mesh": k,
        "name": NAMES[k],
        "translation": [float(c) for c in centers[k]],
    })
    prims = []
    for mat_i, batch in batches.items():
        vs = np.vstack([b[0] for b in batch]).astype(np.float32)
        ns = np.vstack([b[1] for b in batch]).astype(np.float32)
        uvs = np.vstack([b[2] for b in batch]).astype(np.float32)
        starts = np.cumsum([0] + [len(b[0]) for b in batch[:-1]])
        fs = np.vstack([b[3] + s for b, s in zip(batch, starts)]).astype(np.uint32)
        idx_type = 5123 if len(vs) < 65536 else 5125
        idx_arr = fs.ravel().astype(np.uint16 if idx_type == 5123 else np.uint32)
        prims.append({
            "attributes": {
                "POSITION": add_acc(vs, "VEC3", 5126, 34962),
                "NORMAL": add_acc(ns, "VEC3", 5126, 34962),
                "TEXCOORD_0": add_acc(uvs, "VEC2", 5126, 34962),
            },
            "indices": add_acc(idx_arr, "SCALAR", idx_type, 34963),
            "material": mat_i,
        })
    out_meshes.append({"name": NAMES[k], "primitives": prims})
    tri_count = sum(out_accs[p["indices"]]["count"] // 3 for p in prims)
    print(f"Node {NAMES[k]}: {len(prims)} prims, {tri_count} tris")

out_json = {
    "asset": {
        "version": "2.0",
        "extras": {
            "title": "Taxi 2",
            "author": "solid3DDD / Intropia adaptation",
            "license": "CC BY 4.0",
            "source": "https://skfb.ly/oCtSB",
        },
    },
    "scene": 0,
    "scenes": [{"nodes": list(range(len(NAMES)))}],
    "nodes": out_nodes,
    "meshes": out_meshes,
    "materials": out_mats,
    "textures": g.get("textures", []),
    "samplers": g.get("samplers", []),
    "images": out_images,
    "bufferViews": out_bvs,
    "accessors": out_accs,
    "buffers": [{"byteLength": len(out_buf)}],
}

# Align BIN chunk to 4 bytes before finalizing JSON byteLength.
bpad = (-len(out_buf)) % 4
if bpad:
    out_buf.extend(b"\x00" * bpad)
out_json["buffers"][0]["byteLength"] = len(out_buf)

# Align JSON chunk to 4 bytes and write GLB.
jbytes = json.dumps(out_json, separators=(",", ":")).encode("utf-8")
jpad = (-len(jbytes)) % 4
if jpad:
    jbytes += b" " * jpad

total_len = 12 + 8 + len(jbytes) + 8 + len(out_buf)
out_path = Path("Game/vehicles/taxi.glb")
with out_path.open("wb") as fp:
    fp.write(struct.pack("<III", 0x46546C67, 2, total_len))
    fp.write(struct.pack("<II", len(jbytes), 0x4E4F534A))
    fp.write(jbytes)
    fp.write(struct.pack("<II", len(out_buf), 0x004E4942))
    fp.write(out_buf)

print(f"Wrote {out_path} ({total_len / (1024 * 1024):.2f} MB)")
