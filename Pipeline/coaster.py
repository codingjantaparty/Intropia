"""Build optimized runtime roller coaster GLB from Game/assets/Amusement_rides/roller_coaster.glb.

Keeps all station geometry, supports, stairs, railings, tunnels, detailed 3-car train,
lap bars, textures, and the full 45s 'Take 001' animation intact while:
- Removing the Sketchfab green ground slab ('Box001').
- Replacing the 626 Yellow spine cylinders (28-sided x 6 rings, 207k tris) with
  clean smooth-shaded 10-sided tubes (~12.5k tris).
- Replacing the 1,252 DarkGrey rail cylinders (28-sided x 6 rings, 415k tris) with
  clean smooth-shaded 8-sided tubes (~20k tris).
- Welding duplicate vertices in LightBlue cross-ties into one compact mesh.
- Packing only referenced bufferViews with 4-byte alignment into Game/island/rides/roller_coaster.glb.
"""

import json
import struct
from pathlib import Path
import numpy as np
from scipy.sparse import csr_matrix
from scipy.sparse.csgraph import connected_components

SRC = Path("Game/assets/Amusement_rides/roller_coaster.glb")
DST = Path("Game/island/rides/roller_coaster.glb")
CREDITS = Path("Play/Coaster-credit.txt")

COMP_DTYPE = {
    5120: np.int8,
    5121: np.uint8,
    5122: np.int16,
    5123: np.uint16,
    5125: np.uint32,
    5126: np.float32,
}
TYPE_N = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT2": 4, "MAT3": 9, "MAT4": 16}


def load_glb(path: Path):
    raw = path.read_bytes()
    magic, ver, length = struct.unpack_from("<III", raw, 0)
    assert magic == 0x46546C67 and ver == 2
    clen, ctype = struct.unpack_from("<II", raw, 12)
    assert ctype == 0x4E4F534A
    g = json.loads(raw[20 : 20 + clen])
    blen, btype = struct.unpack_from("<II", raw, 20 + clen)
    assert btype == 0x004E4942
    buf = raw[28 + clen : 28 + clen + blen]
    return g, buf


def read_accessor(g, buf, idx):
    acc = g["accessors"][idx]
    bv = g["bufferViews"][acc["bufferView"]]
    off = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    cnt = acc["count"]
    dt = np.dtype(COMP_DTYPE[acc["componentType"]])
    n = TYPE_N[acc["type"]]
    stride = bv.get("byteStride", 0)
    if stride and stride != dt.itemsize * n:
        arr = np.frombuffer(buf, dtype=np.uint8, count=cnt * stride, offset=off).reshape(cnt, stride)
        return arr[:, : n * dt.itemsize].copy().view(dt).reshape(cnt, n)
    return np.frombuffer(buf, dtype=dt, count=cnt * n, offset=off).copy().reshape(cnt, n)


def read_raw_bv(g, buf, idx):
    bv = g["bufferViews"][idx]
    off = bv.get("byteOffset", 0)
    return buf[off : off + bv["byteLength"]]


def merge_node_meshes(g, buf, node_ids):
    vs, ns, ts = [], [], []
    off = 0
    for nid in node_ids:
        p = g["meshes"][g["nodes"][nid]["mesh"]]["primitives"][0]
        v = read_accessor(g, buf, p["attributes"]["POSITION"]).astype(np.float64)
        n = read_accessor(g, buf, p["attributes"]["NORMAL"]).astype(np.float64)
        t = read_accessor(g, buf, p["indices"]).flatten().reshape(-1, 3).astype(np.int64) + off
        vs.append(v)
        ns.append(n)
        ts.append(t)
        off += len(v)
    return np.vstack(vs), np.vstack(ns), np.vstack(ts)


def simplify_cylinders(g, buf, node_ids, sides: int, cap_ends: bool = False):
    v, n, t = merge_node_meshes(g, buf, node_ids)
    # Weld by rounded position (0.001 in 1A_track space = ~0.0007 m real scale!)
    q = np.round(v * 1000.0).astype(np.int64)
    _, first_idx, inv = np.unique(q, axis=0, return_index=True, return_inverse=True)
    wt = inv[t]
    wv = v[first_idx]
    nv = len(wv)
    rows = np.concatenate([wt[:, 0], wt[:, 1], wt[:, 2]])
    cols = np.concatenate([wt[:, 1], wt[:, 2], wt[:, 0]])
    ncomp, labels = connected_components(
        csr_matrix((np.ones(len(rows), dtype=np.int8), (rows, cols)), shape=(nv, nv)),
        directed=False,
    )
    sizes = np.bincount(labels)
    assert np.all(sizes == 168), f"Unexpected component sizes: {np.unique(sizes)}"

    out_v, out_n, out_t = [], [], []
    ang = np.linspace(0.0, 2.0 * np.pi, sides, endpoint=False)
    ca, sa = np.cos(ang), np.sin(ang)
    max_r_err = 0.0
    max_len_err = 0.0

    for cid in range(ncomp):
        pts = wv[labels == cid]
        center = pts.mean(axis=0)
        rel = pts - center
        w, eig = np.linalg.eigh(rel.T @ rel)
        axis = eig[:, 2]
        axis /= np.linalg.norm(axis)
        proj_a = rel @ axis
        t0, t1 = proj_a.min(), proj_a.max()
        # Use radial distance of all cylinder-wall points (outer 80th-100th percentile)
        rad_vec = rel - proj_a[:, None] * axis[None, :]
        r_all = np.linalg.norm(rad_vec, axis=1)
        r = float(np.percentile(r_all, 85))
        # Check residual on wall vertices (middle axial range)
        mid_mask = (proj_a > t0 + 0.05 * (t1 - t0)) & (proj_a < t1 - 0.05 * (t1 - t0))
        if mid_mask.any():
            max_r_err = max(max_r_err, float(np.abs(r_all[mid_mask] - r).max()))
        max_len_err = max(max_len_err, float(0.0))

        # Orthonormal frame (u, w_vec, axis) with right-handed det = +1
        u = eig[:, 0]
        u = u - np.dot(u, axis) * axis
        u /= np.linalg.norm(u)
        w_vec = np.cross(axis, u)

        # Slightly extend by 0.015 along axis so curved rail joints stay completely seamless
        p0 = center + axis * (t0 - 0.015)
        p1 = center + axis * (t1 + 0.015)

        normals = ca[:, None] * u[None, :] + sa[:, None] * w_vec[None, :]
        ring0 = p0[None, :] + normals * r
        ring1 = p1[None, :] + normals * r

        base = len(out_v) * sides * 2 if False else cid * sides * 2
        out_v.append(ring0)
        out_v.append(ring1)
        out_n.append(normals)
        out_n.append(normals)

        tris = []
        for k in range(sides):
            kn = (k + 1) % sides
            a, b = base + k, base + kn
            c, d = base + sides + k, base + sides + kn
            # Check outward winding: (ring0[k], ring0[kn], ring1[kn]) -> cross(u_tan, axis) = outward!
            # u_tan = ring0[kn] - ring0[k] (~ +w_vec at k=0), axis = +axis; w_vec x axis = +u (outward)!
            tris.append((a, b, d))
            tris.append((a, d, c))
        out_t.append(np.array(tris, dtype=np.uint32))

    fv = np.vstack(out_v).astype(np.float32)
    fn = np.vstack(out_n).astype(np.float32)
    ft = np.vstack(out_t).astype(np.uint32)
    # Sanity check outward normal sign on first cylinder
    v0, v1, v2 = fv[ft[0, 0]], fv[ft[0, 1]], fv[ft[0, 2]]
    gn = np.cross(v1 - v0, v2 - v0)
    dot = float(np.dot(gn, fn[ft[0, 0]]))
    assert dot > 0.0, f"Inward winding detected! dot={dot}"
    print(f"  Cylinders: {ncomp} comps ({len(t)} -> {len(ft)} tris, max_r_err={max_r_err:.5f}, winding_dot={dot:.4f})")
    return fv, fn, ft


def weld_static_mesh(g, buf, node_ids):
    v, n, t = merge_node_meshes(g, buf, node_ids)
    # Deduplicate by rounded pos + rounded normal so crisp creases stay crisp
    key = np.hstack([np.round(v * 2000.0).astype(np.int64), np.round(n * 20.0).astype(np.int64)])
    _, first_idx, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    wt = inv[t]
    keep = (wt[:, 0] != wt[:, 1]) & (wt[:, 1] != wt[:, 2]) & (wt[:, 0] != wt[:, 2])
    wt = wt[keep].astype(np.uint32)
    fv = v[first_idx].astype(np.float32)
    fn = n[first_idx].astype(np.float32)
    print(f"  Welded: {len(v)} -> {len(fv)} verts, {len(t)} -> {len(wt)} tris")
    return fv, fn, wt


class GlbWriter:
    def __init__(self):
        self.buf = bytearray()
        self.buffer_views = []
        self.accessors = []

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
        self.buffer_views.append(bv)
        return len(self.buffer_views) - 1

    def add_accessor(self, arr: np.ndarray, acc_type: str, comp_type: int, target=None, include_minmax=False) -> int:
        bvi = self.add_bytes(arr.tobytes(), target=target)
        acc = {
            "bufferView": bvi,
            "componentType": comp_type,
            "count": int(arr.shape[0]),
            "type": acc_type,
        }
        if include_minmax:
            flat = arr.reshape(arr.shape[0], -1)
            acc["min"] = [float(x) for x in flat.min(axis=0)]
            acc["max"] = [float(x) for x in flat.max(axis=0)]
        self.accessors.append(acc)
        return len(self.accessors) - 1


def main():
    g, buf = load_glb(SRC)
    print(f"Source: {SRC} ({SRC.stat().st_size/1024/1024:.2f} MB)")

    print("Optimizing Yellow spine...")
    y_v, y_n, y_t = simplify_cylinders(g, buf, [31, 32, 33], sides=10)
    print("Optimizing DarkGrey rails...")
    d_v, d_n, d_t = simplify_cylinders(g, buf, [34, 35, 36, 37, 38], sides=8)
    print("Welding LightBlue cross-ties...")
    lb_v, lb_n, lb_t = weld_static_mesh(g, buf, [39, 40])

    # Nodes to keep (drop Box001 [68, 69] and merged extra track chunks [32,33,35,36,37,38,40])
    drop_nodes = {68, 69, 32, 33, 35, 36, 37, 38, 40}
    replaced_nodes = {
        31: ("1A_track_Yellow", 3, (y_v, y_n, y_t), False),
        34: ("1A_track_DarkGrey", 4, (d_v, d_n, d_t), False),
        39: ("1A_track_LightBlue", 5, (lb_v, lb_n, lb_t), True),
    }

    w = GlbWriter()

    # Copy images (drop unused ground material 6 below)
    new_images = []
    for im in g["images"]:
        data = read_raw_bv(g, buf, im["bufferView"])
        bvi = w.add_bytes(data)
        entry = {"bufferView": bvi, "mimeType": im["mimeType"]}
        if "name" in im:
            entry["name"] = im["name"]
        new_images.append(entry)

    # Copy materials 0..5 (drop ground material 6)
    new_mats = []
    for i in range(6):
        m = json.loads(json.dumps(g["materials"][i]))
        if i in (3, 4):  # Yellow / DarkGrey closed outward-wound tubes
            m["doubleSided"] = False
        new_mats.append(m)

    # Remap node indices cleanly
    kept_old_nodes = [i for i in range(len(g["nodes"])) if i not in drop_nodes]
    node_remap = {old_i: new_i for new_i, old_i in enumerate(kept_old_nodes)}

    # Copy meshes (only those referenced by kept nodes)
    new_meshes = []
    mesh_for_new_node = {}

    def add_simple_mesh(name, mat_idx, v, n, t):
        pos_acc = w.add_accessor(v, "VEC3", 5126, target=34962, include_minmax=True)
        nrm_acc = w.add_accessor(n, "VEC3", 5126, target=34962)
        idx_acc = w.add_accessor(t.reshape(-1, 1), "SCALAR", 5125, target=34963, include_minmax=True)
        mid = len(new_meshes)
        new_meshes.append({
            "name": name,
            "primitives": [{
                "attributes": {"POSITION": pos_acc, "NORMAL": nrm_acc},
                "indices": idx_acc,
                "material": mat_idx,
            }],
        })
        return mid

    for old_i in kept_old_nodes:
        nd = g["nodes"][old_i]
        if old_i in replaced_nodes:
            mname, mat_idx, (v, n, t), _ds = replaced_nodes[old_i]
            mesh_for_new_node[node_remap[old_i]] = add_simple_mesh(mname, mat_idx, v, n, t)
        elif "mesh" in nd:
            old_m = g["meshes"][nd["mesh"]]
            new_prims = []
            for p in old_m["primitives"]:
                new_attrs = {}
                for k, aid in p["attributes"].items():
                    arr = read_accessor(g, buf, aid)
                    acc_orig = g["accessors"][aid]
                    new_attrs[k] = w.add_accessor(
                        arr,
                        acc_orig["type"],
                        acc_orig["componentType"],
                        target=34962,
                        include_minmax=(k == "POSITION"),
                    )
                np_dict = {"attributes": new_attrs, "material": p["material"]}
                if "indices" in p:
                    i_arr = read_accessor(g, buf, p["indices"])
                    i_orig = g["accessors"][p["indices"]]
                    np_dict["indices"] = w.add_accessor(
                        i_arr, "SCALAR", i_orig["componentType"], target=34963, include_minmax=True
                    )
                new_prims.append(np_dict)
            mid = len(new_meshes)
            new_meshes.append({"name": old_m.get("name", ""), "primitives": new_prims})
            mesh_for_new_node[node_remap[old_i]] = mid

    # Build remapped nodes
    new_nodes = []
    for old_i in kept_old_nodes:
        nd = json.loads(json.dumps(g["nodes"][old_i]))
        if "children" in nd:
            nd["children"] = [node_remap[c] for c in nd["children"] if c not in drop_nodes]
            if not nd["children"]:
                del nd["children"]
        new_i = node_remap[old_i]
        if new_i in mesh_for_new_node:
            nd["mesh"] = mesh_for_new_node[new_i]
        elif "mesh" in nd:
            del nd["mesh"]
        if old_i in replaced_nodes:
            nd["name"] = replaced_nodes[old_i][0]
        new_nodes.append(nd)

    # Copy animations with remapped node targets
    new_anims = []
    for anim in g.get("animations", []):
        new_samplers = []
        new_channels = []
        for ch in anim["channels"]:
            old_tgt = ch["target"]["node"]
            if old_tgt in drop_nodes:
                continue
            samp = anim["samplers"][ch["sampler"]]
            in_arr = read_accessor(g, buf, samp["input"])
            out_arr = read_accessor(g, buf, samp["output"])
            in_orig = g["accessors"][samp["input"]]
            out_orig = g["accessors"][samp["output"]]
            in_acc = w.add_accessor(in_arr, in_orig["type"], in_orig["componentType"], include_minmax=True)
            out_acc = w.add_accessor(out_arr, out_orig["type"], out_orig["componentType"])
            sidx = len(new_samplers)
            new_samplers.append({
                "input": in_acc,
                "output": out_acc,
                "interpolation": samp.get("interpolation", "LINEAR"),
            })
            new_channels.append({
                "sampler": sidx,
                "target": {"node": node_remap[old_tgt], "path": ch["target"]["path"]},
            })
        new_anims.append({
            "name": anim.get("name", "Take 001"),
            "samplers": new_samplers,
            "channels": new_channels,
        })

    out_g = {
        "asset": {
            "version": "2.0",
            "generator": "Intropia Pipeline/coaster.py",
            "extras": g["asset"].get("extras", {}),
        },
        "scene": 0,
        "scenes": [{"name": "RollerCoaster", "nodes": [node_remap[r] for r in g["scenes"][0]["nodes"]]}],
        "nodes": new_nodes,
        "meshes": new_meshes,
        "materials": new_mats,
        "textures": g.get("textures", []),
        "samplers": g.get("samplers", []),
        "images": new_images,
        "animations": new_anims,
        "accessors": w.accessors,
        "bufferViews": w.buffer_views,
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

    # Count output triangles
    out_tris = 0
    for nd in new_nodes:
        if "mesh" not in nd:
            continue
        for p in new_meshes[nd["mesh"]]["primitives"]:
            out_tris += out_g["accessors"][p["indices"]]["count"] // 3
    print(f"Wrote {DST} ({DST.stat().st_size/1024/1024:.2f} MB), total_tris={out_tris:,}, nodes={len(new_nodes)}, meshes={len(new_meshes)}")

    extras = g["asset"].get("extras", {})
    credit_text = (
        "Roller Coaster adaptation for Intropia (ground slab removed, track rails simplified to smooth tubular prisms, runtime asset exported under Game/island/rides/roller_coaster.glb).\n\n"
        f"{extras.get('title', 'Roller Coaster')}\n"
        f"{extras.get('author', '')}\n"
        f"{extras.get('source', '')}\n"
        f"{extras.get('license', '')}\n"
    )
    CREDITS.write_text(credit_text, encoding="utf-8")
    print(f"Wrote {CREDITS}")


if __name__ == "__main__":
    main()
