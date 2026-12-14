#!/usr/bin/env python3
"""Drop the animation clips nothing plays from a .glb, in place, and compact its binary buffer.

The KayKit character and skeleton rigs ship with 76-95 clips each (about 2 MB of keyframes per
file). The world addon plays only a handful of them; the rest made up most of the addon's size.
Meshes, skins, nodes, materials and the embedded texture are copied byte for byte; only the
animations not in --keep and the accessors / buffer views only they used are removed.

    python3 tools/strip_glb_animations.py --keep Idle,Hit_A file.glb [more.glb ...]

Which clips the addon plays, and why, is listed in docs/SIZE.md.
"""
import argparse
import json
import struct
import sys

GLB_MAGIC = 0x46546C67
CHUNK_JSON = 0x4E4F534A
CHUNK_BIN = 0x004E4942


def read_glb(path):
    data = open(path, "rb").read()
    magic, version, _length = struct.unpack_from("<III", data, 0)
    if magic != GLB_MAGIC or version != 2:
        sys.exit(f"{path}: not a glTF 2.0 binary")
    offset, doc, binary = 12, None, b""
    while offset < len(data):
        size, kind = struct.unpack_from("<II", data, offset)
        chunk = data[offset + 8: offset + 8 + size]
        if kind == CHUNK_JSON:
            doc = json.loads(chunk)
        elif kind == CHUNK_BIN:
            binary = chunk
        offset += 8 + size
    return doc, binary


def write_glb(path, doc, binary):
    text = json.dumps(doc, separators=(",", ":")).encode("utf-8")
    text += b" " * (-len(text) % 4)
    binary += b"\0" * (-len(binary) % 4)
    total = 12 + 8 + len(text) + (8 + len(binary) if binary else 0)
    out = struct.pack("<III", GLB_MAGIC, 2, total) + struct.pack("<II", len(text), CHUNK_JSON) + text
    if binary:
        out += struct.pack("<II", len(binary), CHUNK_BIN) + binary
    open(path, "wb").write(out)


def strip(doc, binary, keep):
    names = [a.get("name", "") for a in doc.get("animations", [])]
    missing = sorted(set(keep) - set(names))
    doc["animations"] = [a for a in doc.get("animations", []) if a.get("name") in keep]
    if not doc["animations"]:
        del doc["animations"]

    # Accessors still in use: mesh primitives (attributes, indices, morph targets), skins, kept clips.
    used_acc = set()
    for mesh in doc.get("meshes", []):
        for prim in mesh["primitives"]:
            used_acc.update(prim["attributes"].values())
            if "indices" in prim:
                used_acc.add(prim["indices"])
            for target in prim.get("targets", []):
                used_acc.update(target.values())
    for skin in doc.get("skins", []):
        if "inverseBindMatrices" in skin:
            used_acc.add(skin["inverseBindMatrices"])
    for anim in doc.get("animations", []):
        for sampler in anim["samplers"]:
            used_acc.update((sampler["input"], sampler["output"]))

    acc_map = {old: new for new, old in enumerate(sorted(used_acc))}
    accessors = [doc["accessors"][old] for old in sorted(used_acc)]

    used_bv = set()
    for acc in accessors:
        if "bufferView" in acc:
            used_bv.add(acc["bufferView"])
        sparse = acc.get("sparse")
        if sparse:
            used_bv.update((sparse["indices"]["bufferView"], sparse["values"]["bufferView"]))
    for image in doc.get("images", []):
        if "bufferView" in image:
            used_bv.add(image["bufferView"])

    # Copy the kept buffer views into a fresh buffer, each start aligned to 4 bytes.
    bv_map, views, packed = {}, [], bytearray()
    for new, old in enumerate(sorted(used_bv)):
        view = dict(doc["bufferViews"][old])
        start = view.get("byteOffset", 0)
        packed += b"\0" * (-len(packed) % 4)
        view["byteOffset"] = len(packed)
        packed += binary[start: start + view["byteLength"]]
        bv_map[old] = new
        views.append(view)

    for acc in accessors:
        if "bufferView" in acc:
            acc["bufferView"] = bv_map[acc["bufferView"]]
        sparse = acc.get("sparse")
        if sparse:
            sparse["indices"]["bufferView"] = bv_map[sparse["indices"]["bufferView"]]
            sparse["values"]["bufferView"] = bv_map[sparse["values"]["bufferView"]]
    for image in doc.get("images", []):
        if "bufferView" in image:
            image["bufferView"] = bv_map[image["bufferView"]]
    for mesh in doc.get("meshes", []):
        for prim in mesh["primitives"]:
            prim["attributes"] = {k: acc_map[v] for k, v in prim["attributes"].items()}
            if "indices" in prim:
                prim["indices"] = acc_map[prim["indices"]]
            if "targets" in prim:
                prim["targets"] = [{k: acc_map[v] for k, v in t.items()} for t in prim["targets"]]
    for skin in doc.get("skins", []):
        if "inverseBindMatrices" in skin:
            skin["inverseBindMatrices"] = acc_map[skin["inverseBindMatrices"]]
    for anim in doc.get("animations", []):
        for sampler in anim["samplers"]:
            sampler["input"] = acc_map[sampler["input"]]
            sampler["output"] = acc_map[sampler["output"]]

    doc["accessors"] = accessors
    doc["bufferViews"] = views
    packed += b"\0" * (-len(packed) % 4)
    doc["buffers"] = [{"byteLength": len(packed)}]
    return bytes(packed), len(names), missing


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--keep", required=True, help="comma-separated clip names to keep")
    parser.add_argument("files", nargs="+")
    args = parser.parse_args()
    keep = {name.strip() for name in args.keep.split(",") if name.strip()}
    for path in args.files:
        doc, binary = read_glb(path)
        if len(doc.get("buffers", [])) > 1 or any("uri" in b for b in doc.get("buffers", [])):
            sys.exit(f"{path}: expects one embedded buffer")
        binary, clips, missing = strip(doc, binary, keep)
        write_glb(path, doc, binary)
        kept = [a["name"] for a in doc.get("animations", [])]
        print(f"{path}: {clips} clips -> {len(kept)} ({', '.join(kept)}); not in file: {', '.join(missing) or '-'}")


if __name__ == "__main__":
    main()
