"""Build optimized runtime Ferris wheel GLB from Game/assets/Amusement_rides/wheel_of_brisbane_ferris_wheel_low-poly_free.glb.

Optimizations & restructuring:
- Strips the 6 MB redundant baked animation ('Scene', 2995 keys x 45 nodes).
- Removes the branded red '7' sponsor logos ('7logo', '7logo.001').
- Re-encodes the 2048x1024 RGB PNG texture to quality-92 JPEG (~10x smaller).
- Rebuilds a clean hierarchy rooted at 'FerrisWheel' (world-space meters, base at y=0):
  - 'Support' + 'HubCase' (static A-frame legs & hub drum)
  - 'WheelHub' centered at exact hub (0, 33.332, 0) containing:
    - 'RimInner', 'Spokes', 'RimOuter'
    - 'Gondola_00' .. 'Gondola_41', each pivoted at its exact hanger pin so rotating
      WheelHub.rotation.z and setting Gondola_i.rotation.z = -WheelHub.rotation.z
      keeps all 42 cabins perfectly upright!
- Writes attribution to Play/Ferris-wheel-credit.txt.
"""

import io
import json
import struct
from pathlib import Path
import numpy as np
from PIL import Image

SRC = Path("Game/assets/Amusement_rides/wheel_of_brisbane_ferris_wheel_low-poly_free.glb")
DST = Path("Game/island/rides/ferris_wheel.glb")
CREDITS = Path("Play/Ferris-wheel-credit.txt")

COMP_DTYPE = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
TYPE_N = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def load_glb(path: Path):
    raw = path.read_bytes()
    magic, ver, _ = struct.unpack_from("<III", raw, 0)
    assert magic == 0x46546C67 and ver == 2
    clen, ctype = struct.unpack_from("<II", raw, 12)
    assert ctype == 0x4E4F534A
    g = json.loads(raw[20 : 20 + clen])
    blen, btype = struct.unpack_from("<II", raw, 20 + clen)
    assert btype == 0x004E4942
    buf = raw[28 + clen : 28 + clen + blen]
    return g, buf


def read_acc(g, buf, idx):
    acc = g["accessors"][idx]
    bv = g["bufferViews"][acc["bufferView"]]
    off = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    cnt = acc["count"]
    dt = np.dtype(COMP_DTYPE[acc["componentType"]])
    n = TYPE_N[acc["type"]]
    st = bv.get("byteStride", 0)
    if st and st != dt.itemsize * n:
        arr = np.frombuffer(buf, dtype=np.uint8, count=cnt * st, offset=off).reshape(cnt, st)
        return arr[:, : n * dt.itemsize].copy().view(dt).reshape(cnt, n)
    return np.frombuffer(buf, dtype=dt, count=cnt * n, offset=off).copy().reshape(cnt, n)


def node_local(n):
    if "matrix" in n:
        return np.array(n["matrix"], dtype=np.float64).reshape(4, 4).T
    t = np.array(n.get("translation", [0, 0, 0]), dtype=np.float64)
    x, y, z, w = n.get("rotation", [0, 0, 0, 1])
    s = np.array(n.get("scale", [1, 1, 1]), dtype=np.float64)
    R = np.array([
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
    ], dtype=np.float64)
    M = np.eye(4)
    M[:3, :3] = R * s[None, :]
    M[:3, 3] = t
    return M


def world_mats(g):
    wm = {}
    def walk(i, pm):
        wm[i] = pm @ node_local(g["nodes"][i])
        for c in g["nodes"][i].get("children", []):
            walk(c, wm[i])
    for r in g["scenes"][0]["nodes"]:
        walk(r, np.eye(4))
    return wm


class GlbWriter:
    def __init__(self):
        self.buf = bytearray()
        self.bvs = []
        self.accs = []

    def _pad4(self):
        rem = len(self.buf) & 3
        if rem:
            self.buf.extend(b"\x00" * (4 - rem))

    def add_bytes(self, data: bytes, target=None) -> int:
        self._pad4()
        off = len(self.buf)
        self.buf.extend(data)
        bv = {"buffer": 0, "byteOffset": off, "byteLength": len(data)}
        if target is not None:
            bv["target"] = target
        self.bvs.append(bv)
        return len(self.bvs) - 1

    def add_acc(self, arr: np.ndarray, acc_type: str, comp_type: int, target=None, minmax=False) -> int:
        bvi = self.add_bytes(arr.tobytes(), target=target)
        acc = {"bufferView": bvi, "componentType": comp_type, "count": int(arr.shape[0]), "type": acc_type}
        if minmax:
            flat = arr.reshape(arr.shape[0], -1)
            acc["min"] = [float(x) for x in flat.min(axis=0)]
            acc["max"] = [float(x) for x in flat.max(axis=0)]
        self.accs.append(acc)
        return len(self.accs) - 1


def extract_prim_world(g, buf, wm, node_idx):
    p = g["meshes"][g["nodes"][node_idx]["mesh"]]["primitives"][0]
    M = wm[node_idx]
    v = read_acc(g, buf, p["attributes"]["POSITION"]).astype(np.float64)
    v = v @ M[:3, :3].T + M[:3, 3]
    n = read_acc(g, buf, p["attributes"]["NORMAL"]).astype(np.float64)
    nM = np.linalg.inv(M[:3, :3]).T
    n = n @ nM.T
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    uv = read_acc(g, buf, p["attributes"]["TEXCOORD_0"]).astype(np.float32)
    idx = read_acc(g, buf, p["indices"]).flatten().astype(np.uint32)
    return v, n, uv, idx


def main():
    g, buf = load_glb(SRC)
    wm = world_mats(g)
    nodes = g["nodes"]
    print(f"Source: {SRC} ({SRC.stat().st_size/1024/1024:.2f} MB)")

    def find_mesh_node(prefix):
        hits = [i for i, n in enumerate(nodes) if n.get("name") == prefix + "_wheel_of_brisbane_0"]
        assert len(hits) == 1, f"Expected 1 node for {prefix}, got {hits}"
        return hits[0]

    # Exact hub pivot (center of Circle & Pipe)
    c_v, _, _, _ = extract_prim_world(g, buf, wm, find_mesh_node("Circle"))
    hub = ((c_v.min(axis=0) + c_v.max(axis=0)) * 0.5).astype(np.float64)
    hub[0] = 0.0
    hub[2] = 0.0
    print(f"Hub pivot: {np.round(hub, 4)}")

    # Re-encode PNG -> JPEG q92 (texture is pure RGB, no alpha)
    im_meta = g["images"][0]
    bv = g["bufferViews"][im_meta["bufferView"]]
    raw_img = buf[bv.get("byteOffset", 0) : bv.get("byteOffset", 0) + bv["byteLength"]]
    pil_img = Image.open(io.BytesIO(raw_img)).convert("RGB")
    jpg_io = io.BytesIO()
    pil_img.save(jpg_io, format="JPEG", quality=92, optimize=True)
    jpg_bytes = jpg_io.getvalue()
    print(f"Texture: {len(raw_img)/1024:.1f} KB PNG -> {len(jpg_bytes)/1024:.1f} KB JPEG ({pil_img.size})")

    w = GlbWriter()
    img_bv = w.add_bytes(jpg_bytes)

    out_nodes = []
    out_meshes = []

    def add_mesh_node(name, v, n, uv, idx, translation=None):
        v32 = v.astype(np.float32)
        n32 = n.astype(np.float32)
        pos_acc = w.add_acc(v32, "VEC3", 5126, target=34962, minmax=True)
        nrm_acc = w.add_acc(n32, "VEC3", 5126, target=34962)
        uv_acc = w.add_acc(uv.astype(np.float32), "VEC2", 5126, target=34962)
        idx_acc = w.add_acc(idx.reshape(-1, 1), "SCALAR", 5125, target=34963, minmax=True)
        mid = len(out_meshes)
        out_meshes.append({
            "name": name,
            "primitives": [{
                "attributes": {"POSITION": pos_acc, "NORMAL": nrm_acc, "TEXCOORD_0": uv_acc},
                "indices": idx_acc,
                "material": 0,
            }],
        })
        nd = {"name": name, "mesh": mid}
        if translation is not None:
            nd["translation"] = [float(x) for x in translation]
        nid = len(out_nodes)
        out_nodes.append(nd)
        return nid

    # Reserve root node 0
    out_nodes.append({"name": "FerrisWheel", "children": []})
    # Static parts
    static_ids = []
    for src_name, dst_name in [("Support", "Support"), ("Circle", "HubCase")]:
        v, n, uv, idx = extract_prim_world(g, buf, wm, find_mesh_node(src_name))
        # Print Support leg clusters at y=0.85 scaled by 0.90
        if src_name == "Support":
            vs = v * 0.90
            ts = idx.reshape(-1, 3)
            v0, v1, v2 = vs[ts[:, 0]], vs[ts[:, 1]], vs[ts[:, 2]]
            hit = (np.minimum(np.minimum(v0[:, 1], v1[:, 1]), v2[:, 1]) <= 0.85) & (
                np.maximum(np.maximum(v0[:, 1], v1[:, 1]), v2[:, 1]) >= 0.85
            )
            pts = ((v0[hit] + v1[hit] + v2[hit]) / 3.0)[:, [0, 2]]
            used = np.zeros(len(pts), dtype=bool)
            legs = []
            for k in range(len(pts)):
                if used[k]:
                    continue
                d2 = ((pts - pts[k]) ** 2).sum(axis=1)
                m = (~used) & (d2 < 1.2 ** 2)
                c = pts[m].mean(axis=0)
                legs.append((round(float(c[0]), 2), round(float(c[1]), 2)))
                used[m] = True
            print(f"FERRIS_LEGS ({len(legs)}): {legs}")
        static_ids.append(add_mesh_node(dst_name, v, n, uv, idx))

    # WheelHub node centered at hub
    hub_children = []
    for src_name, dst_name in [("Circle.003", "RimCenter"), ("Pipe", "RimOuter"), ("Pipe.007", "Spokes")]:
        v, n, uv, idx = extract_prim_world(g, buf, wm, find_mesh_node(src_name))
        hub_children.append(add_mesh_node(dst_name, v - hub, n, uv, idx))

    # 42 Gondolas, each pivoted at its exact top hanger pin relative to hub
    g_nodes = sorted(
        [i for i, n in enumerate(nodes) if n.get("name", "").startswith("Pla_k52m5y_") and n.get("name", "").endswith("_wheel_of_brisbane_0")],
        key=lambda i: nodes[i]["name"],
    )
    assert len(g_nodes) == 42, f"Expected 42 gondolas, got {len(g_nodes)}"
    gondola_sizes = []
    for gi, ni in enumerate(g_nodes):
        v, n, uv, idx = extract_prim_world(g, buf, wm, ni)
        mn, mx = v.min(axis=0), v.max(axis=0)
        pin = np.array([(mn[0] + mx[0]) * 0.5, mx[1], (mn[2] + mx[2]) * 0.5], dtype=np.float64)
        rel_pos = pin - hub
        hub_children.append(add_mesh_node(f"Gondola_{gi:02d}", v - pin, n, uv, idx, translation=rel_pos))
        if gi == 0:
            gondola_sizes.append(np.round(mx - mn, 3).tolist())
    print(f"Gondolas: {len(g_nodes)}, size={gondola_sizes[0]}")

    hub_nid = len(out_nodes)
    out_nodes.append({
        "name": "WheelHub",
        "translation": [float(x) for x in hub],
        "children": hub_children,
    })
    out_nodes[0]["children"] = static_ids + [hub_nid]

    # Single PBR material with clean doubleSided=True (glass cabins/truss)
    mat = json.loads(json.dumps(g["materials"][0]))
    mat["doubleSided"] = True
    out_g = {
        "asset": {
            "version": "2.0",
            "generator": "Intropia Pipeline/ferris.py",
            "extras": g["asset"].get("extras", {}),
        },
        "scene": 0,
        "scenes": [{"name": "FerrisWheel", "nodes": [0]}],
        "nodes": out_nodes,
        "meshes": out_meshes,
        "materials": [mat],
        "textures": [{"sampler": 0, "source": 0}],
        "samplers": g.get("samplers", [{"magFilter": 9729, "minFilter": 9987}]),
        "images": [{"bufferView": img_bv, "mimeType": "image/jpeg", "name": "ferris_wheel"}],
        "accessors": w.accs,
        "bufferViews": w.bvs,
        "buffers": [{"byteLength": len(w.buf)}],
    }

    w._pad4()
    out_g["buffers"][0]["byteLength"] = len(w.buf)
    jbytes = json.dumps(out_g, separators=(",", ":")).encode("utf-8")
    while len(jbytes) & 3:
        jbytes += b" "
    total_len = 12 + 8 + len(jbytes) + 8 + len(w.buf)

    DST.parent.mkdir(parents=True, exist_ok=True)
    with open(DST, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total_len))
        f.write(struct.pack("<II", len(jbytes), 0x4E4F534A))
        f.write(jbytes)
        f.write(struct.pack("<II", len(w.buf), 0x004E4942))
        f.write(w.buf)

    tris = sum(out_g["accessors"][m["primitives"][0]["indices"]]["count"] // 3 for m in out_meshes)
    print(f"Wrote {DST} ({DST.stat().st_size/1024/1024:.2f} MB), tris={tris:,}, nodes={len(out_nodes)}")

    ex = g["asset"].get("extras", {})
    CREDITS.write_text(
        "Ferris Wheel adaptation for Intropia (sponsor logos removed, baked animation stripped for procedural rotation, texture re-encoded to JPEG, saved under Game/island/rides/ferris_wheel.glb).\n\n"
        f"{ex.get('title', 'Wheel Of Brisbane Ferris Wheel (Low-Poly) [FREE]')}\n"
        f"{ex.get('author', '')}\n"
        f"{ex.get('source', '')}\n"
        f"{ex.get('license', '')}\n",
        encoding="utf-8",
    )
    print(f"Wrote {CREDITS}")


if __name__ == "__main__":
    main()
