#!/usr/bin/env python3
"""Copy the sci-fi theme's third-party models (all CC0) from asset-staging into the theme.

  python3 -I tools/scifi_art/import_scifi_models.py [path/to/asset-staging]

Writes addons/openui/world3d/themes/scifi/models/: the glTF/glb/OBJ files the theme's
enemies and wares use, with their textures downsized to 512 px JPEG (ORM and emission
256 px) so the repo stays small. Quaternius Sci-Fi Essentials materials also get the pack's
emission map, which the free glTF export leaves out. Nothing in the staging folder is executed:
the glTF JSON is read and rewritten, images go through Pillow.
Then run tools/scifi_art/build_scifi_models.gd to rebuild the wrapper scenes in props/.
"""
import json
import os
import shutil
import struct
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "addons/openui/world3d/themes/scifi/models")

ESS = "quaternius/sci-fi-essentials-kit/glTF"
ESS_TEX = "quaternius/sci-fi-essentials-kit/Textures"
MEGA = "quaternius/modular-sci-fi-megakit/Modular SciFi MegaKit[Standard]"
USK = "quaternius/ultimate-space-kit/glb"
KENNEY = "scifi/kenney-space-kit/Models"

# (staging folder, file stem) for every glTF the theme uses
GLTF = [
    (ESS, "Enemy_EyeDrone"), (ESS, "Enemy_QuadShell"), (MEGA + "/glTF/Aliens", "Alien_Scolitex"),
    (ESS, "Gun_Rifle"), (ESS, "Gun_Sniper"), (ESS, "Gun_Revolver"),
    (ESS, "Prop_Mine"), (ESS, "Prop_HealthPack_Tube"), (ESS, "Prop_Chest"),
    (ESS, "Prop_Ammo_Small"), (ESS, "Prop_Crate"),
    (MEGA + "/glTF/Props", "Prop_AccessPoint"),
    # the bay around the holo-table (scifi_dressing.gd)
    (MEGA + "/glTF/Walls", "WallAstra_Straight"), (MEGA + "/glTF/Walls", "WallBand_Straight"),
    (MEGA + "/glTF/Columns", "Column_Pipes"), (MEGA + "/glTF/Columns", "Column_Astra"),
    (MEGA + "/glTF/Props", "Prop_Computer"), (MEGA + "/glTF/Props", "Prop_Barrel_Large"),
    (ESS, "Prop_Crate_Large"), (ESS, "Prop_Shelves_WideTall"),
    (ESS, "Prop_Locker"), (ESS, "Prop_Barrel1"),
]
GLB = [(USK, "PickupJar"), (USK, "Mech_3"), ("quaternius/poly-pizza-scifi", "Crystal__pf5lzmgr2J", "Crystal")]
OBJ = [(KENNEY, "laserSabel")]
# texture name -> emission map shipped beside the free export (Textures/), added to the material
EMISSION = {
    "T_Props_Batch2_BaseColor": "T_Props_Batch2_Emissive",
    "T_Guns_Batch1_BaseColor": "T_Guns_Batch1_Emissive",
    "T_Guns_Batch2_BaseColor": "T_Guns_Batch2_Emissive",
    "T_Enemies_BaseColor_png": "T_Enemies_Emissive",
    "T_Enemies_Large_BaseColor": "T_Enemies_Large_Emissive",
    "T_Trim_01_BaseColor": "T_Trim_01_Emissive",
    "T_Trim_01_BaseColor_Red": "T_Trim_01_Emissive",
    "T_PaddedWall_BaseColor": "T_PaddingWall_Emissive",
}
SMALL = ("_ORM", "_Emissive")


def find_texture(staging, folder, name):
    for candidate in (os.path.join(staging, folder, name), os.path.join(staging, MEGA, "Textures", name),
                      os.path.join(staging, ESS_TEX, name)):
        if os.path.isfile(candidate):
            return candidate
    raise FileNotFoundError(name)


def convert_image(src, stem):
    """Downsize one texture into OUT as JPEG; returns the new file name."""
    size = 256 if stem.endswith(SMALL) else 512
    out_name = stem + ".jpg"
    out_path = os.path.join(OUT, out_name)
    if not os.path.exists(out_path):
        with Image.open(src) as img:
            img = img.convert("RGB")
            img.thumbnail((size, size), Image.LANCZOS)
            img.save(out_path, "JPEG", quality=88, optimize=True)
    return out_name


def import_gltf(staging, folder, stem):
    src = os.path.join(staging, folder, stem + ".gltf")
    with open(src, encoding="utf-8") as f:
        doc = json.load(f)
    renamed = {}
    for image in doc.get("images", []):
        uri = image.get("uri", "")
        if uri.startswith("data:") or not uri:
            continue
        name = os.path.splitext(os.path.basename(uri))[0]
        image["uri"] = convert_image(find_texture(staging, folder, os.path.basename(uri)), name)
        image.pop("mimeType", None)
        renamed[len(renamed)] = name
    # emission maps: one more image + texture per material whose base colour has one
    images = doc.get("images", [])
    textures = doc.get("textures", [])
    for material in doc.get("materials", []):
        base = material.get("pbrMetallicRoughness", {}).get("baseColorTexture")
        if base is None or "emissiveTexture" in material:
            continue
        source = textures[base["index"]]["source"]
        base_name = os.path.splitext(images[source]["uri"])[0]
        emissive = EMISSION.get(base_name)
        if emissive is None:
            continue
        images.append({"uri": convert_image(find_texture(staging, ESS_TEX, emissive + ".png"), emissive)})
        textures.append({"sampler": textures[base["index"]].get("sampler", 0), "source": len(images) - 1})
        material["emissiveTexture"] = {"index": len(textures) - 1}
        material["emissiveFactor"] = [1.0, 1.0, 1.0]
    for buffer in doc.get("buffers", []):
        uri = buffer.get("uri", "")
        if uri and not uri.startswith("data:"):
            shutil.copyfile(os.path.join(staging, folder, uri), os.path.join(OUT, uri))
    with open(os.path.join(OUT, stem + ".gltf"), "w", encoding="utf-8") as f:
        json.dump(doc, f, separators=(",", ":"))


def copy_glb(src, dst):
    """Copy a .glb without the lights some exports carry (KHR_lights_punctual suns)."""
    with open(src, "rb") as f:
        data = f.read()
    magic, version, _ = struct.unpack("<4sII", data[:12])
    json_len, json_type = struct.unpack("<II", data[12:20])
    doc = json.loads(data[20:20 + json_len])
    rest = data[20 + json_len:]
    for node in doc.get("nodes", []):
        node.get("extensions", {}).pop("KHR_lights_punctual", None)
        if "extensions" in node and not node["extensions"]:
            del node["extensions"]
    doc.get("extensions", {}).pop("KHR_lights_punctual", None)
    if "extensions" in doc and not doc["extensions"]:
        del doc["extensions"]
    for key in ("extensionsUsed", "extensionsRequired"):
        if key in doc:
            doc[key] = [e for e in doc[key] if e != "KHR_lights_punctual"]
            if not doc[key]:
                del doc[key]
    chunk = json.dumps(doc, separators=(",", ":")).encode("utf-8")
    chunk += b" " * ((4 - len(chunk) % 4) % 4)
    body = struct.pack("<II", len(chunk), json_type) + chunk + rest
    with open(dst, "wb") as f:
        f.write(struct.pack("<4sII", magic, version, 12 + len(body)) + body)


def main():
    staging = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "..", "asset-staging")
    if not os.path.isdir(staging):
        staging = os.path.join(ROOT, "..", "..", "asset-staging")
    os.makedirs(OUT, exist_ok=True)
    for folder, stem in GLTF:
        import_gltf(staging, folder, stem)
    for entry in GLB:
        folder, stem = entry[0], entry[1]
        name = entry[2] if len(entry) > 2 else stem
        copy_glb(os.path.join(staging, folder, stem + ".glb"), os.path.join(OUT, name + ".glb"))
    for folder, stem in OBJ:
        for ext in (".obj", ".mtl"):
            shutil.copyfile(os.path.join(staging, folder, stem + ext), os.path.join(OUT, stem + ext))
    total = sum(os.path.getsize(os.path.join(OUT, f)) for f in os.listdir(OUT))
    print("imported %d files, %.1f MB" % (len(os.listdir(OUT)), total / 1e6))


if __name__ == "__main__":
    main()
