"""Intropia conversion of Max (Cool Man by ardhanaputra) and Emily (Biker Female by RustyGREINDER).
Both models are CC BY 4.0. Run from the MCV folder with source GLBs in Temp/.
"""
import json
import struct
from pathlib import Path
import sys
sys.path.insert(0, "Pipeline")
import crowd_io as io

def convert_glb(src_path, out_path, scale=1.0, emily_materials=False, extras=None):
    io.read(src_path)
    g = json.loads(json.dumps(io.g))
    src_bin = bytes(io.b)

    # Drop animations to keep runtime memory and file size small.
    g.pop("animations", None)

    # Convert Emily's legacy KHR_materials_pbrSpecularGlossiness to pbrMetallicRoughness
    # so Godot 4.5 renders every diffuse/normal texture cleanly.
    if emily_materials:
        for m in g.get("materials", []):
            name = m.get("name", "")
            ext = m.pop("extensions", {})
            sg = ext.get("KHR_materials_pbrSpecularGlossiness", {})
            pbr = {
                "baseColorFactor": [0.80, 0.80, 0.80, 1.0],
                "metallicFactor": 0.04 if name in ("Topmat", "Bottommat", "Shoesmat", "Glovemat") else 0.0,
                "roughnessFactor": 0.82 if name in ("Topmat", "Bottommat", "Shoesmat", "Glovemat") else 0.86,
            }
            if "diffuseTexture" in sg:
                pbr["baseColorTexture"] = sg["diffuseTexture"]
            m["pbrMetallicRoughness"] = pbr
            if name in ("Hairmat", "Hatmat", "Glovemat", "Shoesmat", "Bodymat_0"):
                m["alphaMode"] = "MASK"
                m["alphaCutoff"] = 0.45
            else:
                m.pop("alphaMode", None)
            m["doubleSided"] = True
        for key in ("extensionsUsed", "extensionsRequired"):
            if key in g:
                g[key] = [e for e in g[key] if e != "KHR_materials_pbrSpecularGlossiness"]
                if not g[key]:
                    g.pop(key)

    # Cleanly mark glasses doubleSided and keep textures intact for Max.
    if not emily_materials:
        for m in g.get("materials", []):
            if "Glasses" in m.get("name", ""):
                m["doubleSided"] = True
                m.setdefault("pbrMetallicRoughness", {})["roughnessFactor"] = 0.18
                m["pbrMetallicRoughness"]["metallicFactor"] = 0.45

    # Wrap scene roots when scaling so existing Sketchfab FBX/Blender matrices stay exact.
    if abs(scale - 1.0) > 1e-5:
        sc = g["scenes"][g.get("scene", 0)]
        old_roots = sc["nodes"]
        wrapper_idx = len(g["nodes"])
        g["nodes"].append({
            "name": "CharacterRoot",
            "scale": [scale, scale, scale],
            "children": old_roots,
        })
        sc["nodes"] = [wrapper_idx]

    # Collect only bufferViews referenced by accessors or images (drops animation blobs).
    used_bvs = set()
    for acc in g.get("accessors", []):
        if "bufferView" in acc:
            used_bvs.add(acc["bufferView"])
        if "sparse" in acc:
            used_bvs.add(acc["sparse"]["indices"]["bufferView"])
            used_bvs.add(acc["sparse"]["values"]["bufferView"])
    for img in g.get("images", []):
        if "bufferView" in img:
            used_bvs.add(img["bufferView"])

    # Rebuild compact binary buffer and remap bufferView indices.
    new_buf = bytearray()
    new_bvs = []
    bv_map = {}
    for old_i in sorted(used_bvs):
        bv = dict(g["bufferViews"][old_i])
        off = bv.get("byteOffset", 0)
        length = bv["byteLength"]
        pad = (-len(new_buf)) % 4
        if pad:
            new_buf.extend(b"\x00" * pad)
        new_off = len(new_buf)
        new_buf.extend(src_bin[off:off + length])
        bv["buffer"] = 0
        bv["byteOffset"] = new_off
        bv_map[old_i] = len(new_bvs)
        new_bvs.append(bv)

    for acc in g.get("accessors", []):
        if "bufferView" in acc:
            acc["bufferView"] = bv_map[acc["bufferView"]]
        if "sparse" in acc:
            acc["sparse"]["indices"]["bufferView"] = bv_map[acc["sparse"]["indices"]["bufferView"]]
            acc["sparse"]["values"]["bufferView"] = bv_map[acc["sparse"]["values"]["bufferView"]]
    for img in g.get("images", []):
        if "bufferView" in img:
            img["bufferView"] = bv_map[img["bufferView"]]

    # Also drop unused accessors? Safe to keep as-is or trim; keeping avoids remapping risks.
    g["bufferViews"] = new_bvs
    bpad = (-len(new_buf)) % 4
    if bpad:
        new_buf.extend(b"\x00" * bpad)
    g["buffers"] = [{"byteLength": len(new_buf)}]
    if extras:
        g["asset"]["extras"] = extras

    jbytes = json.dumps(g, separators=(",", ":")).encode("utf-8")
    jpad = (-len(jbytes)) % 4
    if jpad:
        jbytes += b" " * jpad

    out = Path(out_path)
    out.parent.mkdir(parents=True, exist_ok=True)
    total = 12 + 8 + len(jbytes) + 8 + len(new_buf)
    with out.open("wb") as fp:
        fp.write(struct.pack("<III", 0x46546C67, 2, total))
        fp.write(struct.pack("<II", len(jbytes), 0x4E4F534A))
        fp.write(jbytes)
        fp.write(struct.pack("<II", len(new_buf), 0x004E4942))
        fp.write(new_buf)
    print(f"Wrote {out} ({total / (1024 * 1024):.2f} MB, scale={scale:.4f})")

convert_glb(
    "Temp/max-source.glb",
    "Game/assets/Characters/male/max.glb",
    scale=1.0,
    emily_materials=False,
    extras={
        "title": "Cool Man (Max)",
        "author": "ardhanaputra / Intropia adaptation",
        "license": "CC BY 4.0",
        "source": "https://skfb.ly/oCXuY",
    },
)
convert_glb(
    "Temp/emily-source.glb",
    "Game/assets/Characters/female/emily.glb",
    scale=1.68 / 3.1805,
    emily_materials=True,
    extras={
        "title": "Biker (Female) (Emily)",
        "author": "RustyGREINDER / Intropia adaptation",
        "license": "CC BY 4.0",
        "source": "https://skfb.ly/6TWXC",
    },
)
