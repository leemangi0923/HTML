"""Build both Sculta models and bake their printed front panel into the exported GLB."""
import argparse
import io
import json
import struct
import subprocess
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
WIDTH_MM, DEPTH_MM = 130, 60
PIXELS_PER_MM = 28
PRINT_MATERIALS = {"Printed fascia", "Printed service cover", "Printed positioning card"}


def make_print(font_dir):
    scale = PIXELS_PER_MM
    width, height = WIDTH_MM * scale, DEPTH_MM * scale
    rng = np.random.default_rng(302)
    grain = rng.normal(0, 1.65, (height, width, 1)).astype(np.float32)
    pixels = np.array([166, 169, 173], dtype=np.float32) + grain
    pixels[:, 110 * scale:] -= np.array([104, 105, 106])
    x0, x1 = round(3.35 * scale), round(27.75 * scale)
    y0, y1 = round(16.35 * scale), round(43.65 * scale)
    pixels[y0:y1, x0:x1] -= np.array([8, 8, 8])
    image = Image.fromarray(np.clip(pixels, 0, 255).astype(np.uint8))
    art = ImageDraw.Draw(image)
    dark = "#30343a"
    muted = "#51565b"
    white = "#e5e5df"

    def point(x, z):
        return round(x * scale), round((z + DEPTH_MM / 2) * scale)

    def text(x, z, label, size, weight="Regular", fill=dark, anchor="la"):
        font = ImageFont.truetype(font_dir / f"LiberationSans-{weight}.ttf", round(size * scale))
        art.text(point(x, z), label, font=font, fill=fill, anchor=anchor)

    def rectangle(x0, z0, x1, z1, fill):
        art.rectangle([point(x0, z0), point(x1, z1)], fill=fill)

    # Print alignment follows Godot +X to the right and +Z toward the bottom.
    text(30.0, -8.5, "LS", 7.0, "BoldItalic", muted, "ls")
    rectangle(29.95, -6.8, 44.15, -2.75, "#b21e34")
    text(31.0, -3.6, "XGB", 3.75, "Bold", white, "ls")
    text(30.0, 1.0, "XBC-DN32H", 3.95, "Bold", dark, "ls")
    for z, label in [(5.9, "PWR"), (9.5, "RUN"), (13.1, "ERR")]:
        text(33.55, z + 0.78, label, 2.5, "Bold", dark, "ls")

    for z, first in [(-10, 0x00), (-3, 0x08), (5, 0x20), (12, 0x28)]:
        for col in range(8):
            text(57 + col * 3.12, z + 1.05, f"{first + col:02X}", 2.02, "Regular", dark, "ms")
    for z, label in [(-7.0, "IN"), (8.8, "OUT")]:
        rectangle(82.3, z - 1.25, 89.8, z + 1.2, "#666b71")
        text(86.05, z + 0.58, label, 1.8, "Bold", white, "ms")
    text(105.8, -12.8, "DC IN : 24 Vdc, 4 mA", 1.62, fill=muted, anchor="rs")
    text(105.8, 15.36, "TR OUT : 24 Vdc, 0.5 A/P, 2 A/C", 1.52, fill=muted, anchor="rs")
    text(6.3, 0.7, ">  OPEN", 2.54, "Bold", "#64696e", "ls")

    rectangle(110.7, -29.45, 129.25, -26.68, "#23272d")
    text(111.0, -26.98, "XBF-PD02A", 2.72, "Bold", white, "ls")
    for z, label in [(-22.0, "RUN"), (-18.4, "X"), (-14.9, "Y")]:
        rectangle(111.4, z - 0.47, 112.32, z + 0.46, "#232826")
        text(113.0, z + 0.62, label, 1.75, "Bold", "#c3c5be", "ls")
    text(111.3, 22.4, "LINE", 1.62, "Bold", "#b2b4af", "ls")
    text(111.3, 24.55, "DRIVER", 1.62, "Bold", "#b2b4af", "ls")

    stream = io.BytesIO()
    image.resize((2048, 1024), Image.Resampling.LANCZOS).save(stream, format="PNG", optimize=True)
    return stream.getvalue()


def pad(data, byte=b"\0"):
    return data + byte * (-len(data) % 4)


def apply_print(source, target, printed_image):
    content = source.read_bytes()
    magic, version, length, json_size, chunk_type = struct.unpack_from("<4sIII4s", content)
    if (magic, version, length, chunk_type) != (b"glTF", 2, len(content), b"JSON"):
        raise ValueError(f"Unexpected Sculta GLB header: {source}")
    document = json.loads(content[20:20 + json_size])
    data = bytearray(content[28 + json_size:])
    views = document["bufferViews"]
    accessors = document["accessors"]

    def append_view(chunk, target_type=None):
        data.extend(b"\0" * (-len(data) % 4))
        view = {"buffer": 0, "byteOffset": len(data), "byteLength": len(chunk)}
        if target_type is not None:
            view["target"] = target_type
        views.append(view)
        data.extend(chunk)
        return len(views) - 1

    atlas = append_view(printed_image)
    document["images"] = [{"name": "PLC face print", "bufferView": atlas, "mimeType": "image/png"}]
    document["samplers"] = [{"magFilter": 9729, "minFilter": 9987, "wrapS": 33071, "wrapT": 33071}]
    document["textures"] = [{"sampler": 0, "source": 0}]
    for material in document["materials"]:
        if material["name"] in PRINT_MATERIALS:
            material["pbrMetallicRoughness"]["baseColorTexture"] = {"index": 0}
            material["pbrMetallicRoughness"]["baseColorFactor"] = [1, 1, 1, 1]

    found = set()
    for mesh in document["meshes"]:
        for primitive in mesh["primitives"]:
            material = document["materials"][primitive["material"]]["name"]
            if material not in PRINT_MATERIALS:
                continue
            found.add(material)
            attrs = primitive["attributes"]
            positions = accessors[attrs["POSITION"]]
            view = views[positions["bufferView"]]
            start = view.get("byteOffset", 0) + positions.get("byteOffset", 0)
            stride = view.get("byteStride", 12)
            uv = bytearray()
            for index in range(positions["count"]):
                x, _, z = struct.unpack_from("<3f", data, start + stride * index)
                uv.extend(struct.pack("<2f", x * 1000 / WIDTH_MM, z * 1000 / DEPTH_MM + 0.5))
            attrs["TEXCOORD_0"] = len(accessors)
            accessors.append({
                "bufferView": append_view(uv, 34962), "componentType": 5126,
                "count": positions["count"], "type": "VEC2"
            })
    if found != PRINT_MATERIALS:
        raise ValueError(f"Missing Sculta print surfaces: {PRINT_MATERIALS - found}")

    binary = pad(bytes(data))
    document["buffers"][0]["byteLength"] = len(binary)
    encoded = pad(json.dumps(document, separators=(",", ":")).encode(), b" ")
    chunks = struct.pack("<I4s", len(encoded), b"JSON") + encoded
    chunks += struct.pack("<I4s", len(binary), b"BIN\0") + binary
    target.write_bytes(struct.pack("<4sII", b"glTF", 2, len(chunks) + 12) + chunks)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cli", type=Path, default=Path("/workspace/sculta/bin/sculta.mjs"))
    parser.add_argument("--font-dir", type=Path, default=Path("/usr/share/fonts/truetype/liberation"))
    args = parser.parse_args()
    code = (HERE / "plc_set.sculta").read_text(encoding="utf-8")
    image = make_print(args.font_dir)

    with tempfile.TemporaryDirectory(dir=HERE) as work_dir:
        raw = Path(work_dir) / "sculta.glb"
        for mode, script in [("closed", code), ("open", code.replace("lid_open = 0", "lid_open = 1", 1))]:
            print(f"{mode} covers", flush=True)
            subprocess.run(
                ["node", args.cli, "eval", "--strict", "--critique", "--profile", "visual",
                 "--scene", "--out", raw, "-"],
                input=script, text=True, check=True,
            )
            apply_print(raw, HERE / f"plc_{mode}.glb", image)


if __name__ == "__main__":
    main()
