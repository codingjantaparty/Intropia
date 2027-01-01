"""Rig Game/assets/NPCs/Cafe/male_c_cafestaff.glb with the 9-bone Intropia skeleton.

Preserves all 14 materials, 11 embedded textures, UVs, normals, and geometry of the
original Blender-exported Counter Barista model while:
  - Baking local node transforms (buttons, shoelaces) into mesh space
  - Merging the 37 separate mesh nodes into 1 skinned mesh (14 material primitives,
    fewer draw calls on GL Compatibility)
  - Weighting vertices cleanly by original part name + measured arm/leg joints
  - Matching female_cafestaff.glb / Actors.walk() joint indices 0..8:
      Root(0), LeftUpLeg(1), LeftLeg(2), LeftArm(3), LeftForeArm(4),
      RightUpLeg(5), RightLeg(6), RightArm(7), RightForeArm(8)

Reads backup from scratch if present so re-runs are deterministic.
"""
from pathlib import Path
import json
import struct
import numpy as np

ROOT = Path(r"c:\Users\yash7\Desktop\Intropia")
BACKUP_GLB = Path(r"C:\Users\yash7\.gemini\antigravity\brain\88a6690a-4a3d-43cb-a103-a1068c2290e6\scratch\male_c_cafestaff_orig.glb")
OUT_GLB = ROOT / "Game/assets/NPCs/Cafe/male_c_cafestaff.glb"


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


def read_acc(g, blob, idx):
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


def quat_to_mat3(q):
    x, y, z, w = q
    return np.array([
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
    ], dtype=np.float64)


def node_matrix(nd):
    if "matrix" in nd:
        return np.array(nd["matrix"], dtype=np.float64).reshape(4, 4).T
    M = np.eye(4, dtype=np.float64)
    R = quat_to_mat3(nd["rotation"]) if "rotation" in nd else np.eye(3, dtype=np.float64)
    S = np.diag(nd.get("scale", [1.0, 1.0, 1.0]))
    M[:3, :3] = R @ S
    M[:3, 3] = nd.get("translation", [0.0, 0.0, 0.0])
    return M


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def pack_weights(pairs):
    n = pairs[0][1].shape[0]
    w_all = np.zeros((n, 9), dtype=np.float32)
    idx = np.arange(n)
    for j_arr, w_arr in pairs:
        np.add.at(w_all, (idx, j_arr.astype(np.int32)), np.maximum(w_arr, 0.0).astype(np.float32))
    order = np.argsort(-w_all, axis=1)[:, :4]
    vals = np.take_along_axis(w_all, order, axis=1)
    s = vals.sum(axis=1, keepdims=True)
    zero_mask = (s[:, 0] <= 1e-6)
    vals[zero_mask] = [1.0, 0.0, 0.0, 0.0]
    order[zero_mask] = [0, 0, 0, 0]
    s = np.maximum(vals.sum(axis=1, keepdims=True), 1e-6)
    return order.astype(np.uint8), (vals / s).astype(np.float32)


def skin_part(name: str, pos: np.ndarray):
    x, y, z = pos[:, 0], pos[:, 1], pos[:, 2]
    n = len(pos)
    zr = np.zeros(n, dtype=np.int32)
    jlh, jlk = np.full(n, 1, dtype=np.int32), np.full(n, 2, dtype=np.int32)
    jla, jlf = np.full(n, 3, dtype=np.int32), np.full(n, 4, dtype=np.int32)
    jrh, jrk = np.full(n, 5, dtype=np.int32), np.full(n, 6, dtype=np.int32)
    jra, jrf = np.full(n, 7, dtype=np.int32), np.full(n, 8, dtype=np.int32)
    ones = np.ones(n, dtype=np.float32)

    if name in ("FlatCap_Crown", "FlatCap_Brim", "Shirt_Collar", "Shirt_Placket", "Name_Badge",
                "Apron_Strap_R", "Apron_Strap_L", "Apron_WaistTie", "Apron_Bow_Knot",
                "Apron_BowLoop_R", "Apron_BowLoop_L", "Apron_Tail_R", "Apron_Tail_L",
                "Side_Towel", "Trousers_Pelvis") or name.startswith("Shirt_Btn_"):
        return pack_weights([(zr, ones)])
    if name == "Shirt_Torso":
        w_la = smoothstep(0.165, 0.225, x) * smoothstep(1.26, 1.38, y) * smoothstep(1.465, 1.39, y) * 0.45
        w_ra = smoothstep(0.165, 0.225, -x) * smoothstep(1.26, 1.38, y) * smoothstep(1.465, 1.39, y) * 0.45
        return pack_weights([(zr, np.maximum(0.0, 1.0 - w_la - w_ra)), (jla, w_la), (jra, w_ra)])
    if name == "Shirt_Sleeve_left":
        # Smooth blend from shoulder into upper arm so lowering A-pose keeps armpit & cap intact.
        w_arm = smoothstep(0.150, 0.240, x) * (0.45 + 0.55 * smoothstep(1.46, 1.36, y))
        return pack_weights([(zr, 1.0 - w_arm), (jla, w_arm)])
    if name == "Shirt_Sleeve_right":
        w_arm = smoothstep(0.150, 0.240, -x) * (0.45 + 0.55 * smoothstep(1.46, 1.36, y))
        return pack_weights([(zr, 1.0 - w_arm), (jra, w_arm)])
    if name == "Shirt_Cuff_left":
        return pack_weights([(jla, ones)])
    if name == "Shirt_Cuff_right":
        return pack_weights([(jra, ones)])
    if name == "Trousers_Leg_L":
        w_k = smoothstep(0.47, 0.36, y)
        return pack_weights([(jlh, 1.0 - w_k), (jlk, w_k)])
    if name == "Trousers_Leg_R":
        w_k = smoothstep(0.47, 0.36, y)
        return pack_weights([(jrh, 1.0 - w_k), (jrk, w_k)])
    if name.startswith("Shoe_") and "_L" in name:
        return pack_weights([(jlk, ones)])
    if name.startswith("Shoe_") and "_R" in name:
        return pack_weights([(jrk, ones)])
    if name in ("Apron_Main", "Apron_Pocket"):
        w_sk = smoothstep(0.86, 0.48, y) * 0.45
        sl = smoothstep(-0.09, 0.09, x)
        return pack_weights([(zr, 1.0 - w_sk), (jlh, w_sk * sl), (jrh, w_sk * (1.0 - sl))])
    if name == "Male_Body":
        # Hands reach down to y=0.821 at |x|>=0.403 (24 cm gap outside thighs at |x|<=0.184).
        # Capture the entire arm/hand/fingertip volume down to y=0.72 so no fingertip stays on Root.
        is_arm_l = ((x > 0.24) & (y > 0.72) & (y < 1.46)) | ((x > 0.175) & (y >= 1.24) & (y < 1.46))
        is_arm_r = ((x < -0.24) & (y > 0.72) & (y < 1.46)) | ((x < -0.175) & (y >= 1.24) & (y < 1.46))
        is_arm = is_arm_l | is_arm_r
        is_leg = (y < 0.80) & (~is_arm)
        w_sh_l = smoothstep(0.175, 0.240, x) * is_arm_l.astype(np.float32)
        w_sh_r = smoothstep(0.175, 0.240, -x) * is_arm_r.astype(np.float32)
        w_fore = smoothstep(1.205, 1.125, y)
        w_leg_k = smoothstep(0.47, 0.36, y)
        sl = smoothstep(-0.04, 0.04, x)
        w_torso = np.maximum(0.0, 1.0 - w_sh_l - w_sh_r - is_leg.astype(np.float32))
        return pack_weights([
            (zr, w_torso),
            (jla, w_sh_l * (1.0 - w_fore)),
            (jlf, w_sh_l * w_fore),
            (jra, w_sh_r * (1.0 - w_fore)),
            (jrf, w_sh_r * w_fore),
            (jlh, is_leg.astype(np.float32) * sl * (1.0 - w_leg_k)),
            (jlk, is_leg.astype(np.float32) * sl * w_leg_k),
            (jrh, is_leg.astype(np.float32) * (1.0 - sl) * (1.0 - w_leg_k)),
            (jrk, is_leg.astype(np.float32) * (1.0 - sl) * w_leg_k),
        ])
    return pack_weights([(zr, ones)])


def main():
    src = BACKUP_GLB if BACKUP_GLB.exists() else OUT_GLB
    g, blob = read_glb(src)

    # Group geometry by material index (preserving every original material/texture verbatim).
    buckets = {}
    for nd in g["nodes"]:
        if "mesh" not in nd:
            continue
        nm = nd.get("name", "")
        M = node_matrix(nd)
        R = M[:3, :3]
        Nmat = np.linalg.inv(R).T
        mesh = g["meshes"][nd["mesh"]]
        for prim in mesh["primitives"]:
            mi = prim["material"]
            pos_raw = read_acc(g, blob, prim["attributes"]["POSITION"]).astype(np.float64)
            pos = ((M @ np.hstack([pos_raw, np.ones((len(pos_raw), 1))]).T).T[:, :3]).astype(np.float32)
            nrm_raw = read_acc(g, blob, prim["attributes"]["NORMAL"]).astype(np.float64)
            nrm = (Nmat @ nrm_raw.T).T
            nrm /= np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-9)
            nrm = nrm.astype(np.float32)
            has_uv = "TEXCOORD_0" in prim["attributes"]
            uv = read_acc(g, blob, prim["attributes"]["TEXCOORD_0"]).astype(np.float32) if has_uv else np.zeros((len(pos), 2), dtype=np.float32)
            tri = read_acc(g, blob, prim["indices"]).reshape(-1, 3).astype(np.uint32)
            if np.linalg.det(R) < 0:
                tri = tri[:, [0, 2, 1]]
            j, w = skin_part(nm, pos)
            b = buckets.setdefault(mi, {"pos": [], "nrm": [], "uv": [], "j": [], "w": [], "tri": [], "off": 0, "has_uv": has_uv})
            b["pos"].append(pos)
            b["nrm"].append(nrm)
            b["uv"].append(uv)
            b["j"].append(j)
            b["w"].append(w)
            b["tri"].append(tri + b["off"])
            b["off"] += len(pos)
            b["has_uv"] = b["has_uv"] or has_uv

    buf = bytearray()
    bvs = []
    accs = []

    def add_bytes(data: bytes, target=None):
        while len(buf) % 4 != 0:
            buf.append(0)
        off = len(buf)
        buf.extend(data)
        bv = {"buffer": 0, "byteOffset": off, "byteLength": len(data)}
        if target is not None:
            bv["target"] = target
        i = len(bvs)
        bvs.append(bv)
        return i

    def add_acc(arr, comp_type, atype, target=None, minmax=False):
        arr = np.ascontiguousarray(arr)
        bv = add_bytes(arr.tobytes(), target=target)
        a = {"bufferView": bv, "componentType": comp_type, "count": int(arr.shape[0]), "type": atype}
        if minmax:
            a["min"] = np.min(arr, axis=0).astype(float).tolist()
            a["max"] = np.max(arr, axis=0).astype(float).tolist()
        i = len(accs)
        accs.append(a)
        return i

    # Copy embedded images verbatim so all 11 textures remain identical.
    images = []
    for im in g.get("images", []):
        src_bv = g["bufferViews"][im["bufferView"]]
        off = src_bv.get("byteOffset", 0)
        raw_img = blob[off : off + src_bv["byteLength"]]
        new_bv = add_bytes(raw_img)
        new_im = {"bufferView": new_bv, "mimeType": im.get("mimeType", "image/png")}
        if "name" in im:
            new_im["name"] = im["name"]
        images.append(new_im)

    prims = []
    total_tris = 0
    for mi in sorted(buckets.keys()):
        bk = buckets[mi]
        pos = np.concatenate(bk["pos"], 0).astype("<f4")
        nrm = np.concatenate(bk["nrm"], 0).astype("<f4")
        uv = np.concatenate(bk["uv"], 0).astype("<f4")
        jj = np.concatenate(bk["j"], 0).astype(np.uint8)
        ww = np.concatenate(bk["w"], 0).astype("<f4")
        tri = np.concatenate(bk["tri"], 0).astype("<u4")
        total_tris += len(tri)
        attrs = {
            "POSITION": add_acc(pos, 5126, "VEC3", target=34962, minmax=True),
            "NORMAL": add_acc(nrm, 5126, "VEC3", target=34962),
            "JOINTS_0": add_acc(jj, 5121, "VEC4", target=34962),
            "WEIGHTS_0": add_acc(ww, 5126, "VEC4", target=34962),
        }
        if bk["has_uv"]:
            attrs["TEXCOORD_0"] = add_acc(uv, 5126, "VEC2", target=34962)
        ind = add_acc(tri.reshape(-1), 5125, "SCALAR", target=34963)
        prims.append({"attributes": attrs, "indices": ind, "material": int(mi), "mode": 4})

    # Measured joint centers for male_c_cafestaff.glb (metres, Y-up, facing +Z, A-pose).
    joints_world = {
        0: np.array([0.0, 0.0, 0.0], dtype=np.float32),
        1: np.array([0.120, 0.785, -0.036], dtype=np.float32),
        2: np.array([0.146, 0.415, -0.052], dtype=np.float32),
        3: np.array([0.214, 1.392, -0.060], dtype=np.float32),
        4: np.array([0.320, 1.162, -0.042], dtype=np.float32),
        5: np.array([-0.120, 0.785, -0.036], dtype=np.float32),
        6: np.array([-0.146, 0.415, -0.052], dtype=np.float32),
        7: np.array([-0.214, 1.392, -0.060], dtype=np.float32),
        8: np.array([-0.320, 1.162, -0.042], dtype=np.float32),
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
        ibms.append(m.T.reshape(-1))
    ibm_acc = add_acc(np.stack(ibms, axis=0).astype("<f4"), 5126, "MAT4")

    nodes = [{"name": "male_c_cafestaff", "mesh": 0, "skin": 0}]
    for ji in range(9):
        par = j_parent[ji]
        rel = joints_world[ji] if par < 0 else (joints_world[ji] - joints_world[par])
        nd = {"name": j_names[ji], "translation": [float(v) for v in rel]}
        if j_children[ji]:
            nd["children"] = j_children[ji]
        nodes.append(nd)

    while len(buf) % 4 != 0:
        buf.append(0)
    out_doc = {
        "asset": {"version": "2.0", "generator": "Intropia / Pipeline/rig_male_c_cafestaff.py"},
        "scene": 0,
        "scenes": [{"nodes": [1, 0]}],
        "nodes": nodes,
        "skins": [{"name": "Armature", "joints": list(range(1, 10)), "skeleton": 1, "inverseBindMatrices": ibm_acc}],
        "meshes": [{"name": "male_c_cafestaff", "primitives": prims}],
        "materials": g["materials"],
        "textures": g.get("textures", []),
        "images": images,
        "samplers": g.get("samplers", [{"magFilter": 9729, "minFilter": 9987, "wrapS": 10497, "wrapT": 10497}]),
        "accessors": accs,
        "bufferViews": bvs,
        "buffers": [{"byteLength": len(buf)}],
    }
    jbytes = json.dumps(out_doc, separators=(",", ":")).encode("utf-8")
    while len(jbytes) % 4 != 0:
        jbytes += b" "
    total_len = 12 + 8 + len(jbytes) + 8 + len(buf)
    with OUT_GLB.open("wb") as fp:
        fp.write(struct.pack("<III", 0x46546C67, 2, total_len))
        fp.write(struct.pack("<II", len(jbytes), 0x4E4F534A))
        fp.write(jbytes)
        fp.write(struct.pack("<II", len(buf), 0x004E4942))
        fp.write(buf)
    print(f"Wrote {OUT_GLB} ({total_len / 1024:.1f} KB), prims={len(prims)}, tris={total_tris}, imgs={len(images)}")


if __name__ == "__main__":
    main()
