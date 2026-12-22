"""Generate the catalog's original, dimensioned meshes with Blender."""
import json
import math
import sys
from pathlib import Path

import bpy

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(Path(__file__).resolve().parent))
from model_geometry import box, cylinder, cut, material

DATA = json.loads((ROOT / "data/device_catalog.json").read_text())
OUT = ROOT / "assets/catalog"
OUT.mkdir(parents=True, exist_ok=True)

BLACK = material("Molded dark polymer", (0.035, 0.047, 0.055), 0.47)
DARK = material("Cavities", (0.009, 0.015, 0.020), 0.68)
GRAPHITE = material("Graphite resin", (0.086, 0.103, 0.111), 0.48)
IVORY = material("Light polymer", (0.71, 0.72, 0.68), 0.48)
STEEL = material("Stainless steel", (0.56, 0.64, 0.68), 0.27, 0.63)
PLATE = material("Galvanized steel", (0.37, 0.45, 0.48), 0.65, 0.32)
BRASS = material("Contact brass", (0.53, 0.32, 0.11), 0.37, 0.60)
COPPER = material("Coil copper", (0.66, 0.25, 0.067), 0.33, 0.54)
RED = material("Red label strip", (0.64, 0.054, 0.038), 0.56)
AMBER = material("Lever orange", (0.94, 0.36, 0.055), 0.39)
GREEN = material("Status green", (0.14, 0.48, 0.27), 0.36)
BLUE = material("Cool indicator", (0.11, 0.35, 0.57), 0.34)
GLASS = material("Smoke polycarbonate", (0.40, 0.57, 0.66), 0.16, 0, 0.22)
LABEL = material("Warm marking strip", (0.78, 0.78, 0.70), 0.56)

def clear():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)

def export(key):
    # Bundle static geometry with shared materials, and keep each model instantiable.
    groups = {}
    for obj in bpy.context.scene.objects:
        groups.setdefault(obj.data.materials[0].name, []).append(obj)
    for mat_name, objects in groups.items():
        bpy.ops.object.select_all(action="DESELECT")
        for obj in objects:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = objects[0]
        if len(objects) > 1:
            bpy.ops.object.join()
        bpy.context.object.name = mat_name
    bpy.ops.export_scene.gltf(filepath=str(OUT / (key + ".glb")), export_format="GLB")
    clear()

def screw(x, y, z, radius):
    top = cylinder((x, y - 0.60, z), radius, 1.2, STEEL, bevel=0.11, sides=12, segments=1)
    cut(top, box((x, y + 0.09, z), (radius * 2.2, 0.93, 0.59), DARK))

def label_plate(x, y, z, w, d, mat=LABEL):
    box((x, y, z), (w, 0.42, d), mat, 0.18, segments=1)

def screw_cell(port, dimensions, sleeve=None):
    """Return the visible sample geometry around the JSON contact and cable opening."""
    x, y, z = port["contact_mm"]
    _, entry_y, entry_z = port["mouth_mm"]
    width, depth = dimensions
    side = 1 if entry_z > z else -1
    face = sleeve or BLACK
    cell = box((x, y - 3.35, z), (width, 8.6, depth), face, 0.29, segments=1)
    rim = min(width, depth) * 0.35
    bolt = rim * 0.78
    cut(cell, cylinder((x, y + 0.22, z), rim, 3.1, DARK, sides=12))
    cut(cell, cylinder((x, entry_y, entry_z - side * 0.94), 1.28, 4.1, DARK, "z", sides=12))
    cylinder((x, y - 1.18, z), rim * 0.89, 0.42, BRASS, sides=12)
    screw(x, y, z, bolt)

def lever_cell(port):
    x, y, z = port["contact_mm"]
    socket = box((x, y - 2.2, z), (6.7, 4.4, 5.8), GRAPHITE, 0.21)
    cut(socket, cylinder((x, y + 0.35, z), 1.47, 3.5, DARK, sides=12))
    cylinder((x, y - 1.43, z), 1.1, 0.37, BRASS, sides=12)
    box((x - 5.0, y + 0.13, z), (3.1, 2.5, 3.7), AMBER, 0.34)

def electrical_base(w, d, height=6):
    box((w / 2, height / 2, d / 2), (w, height, d), BLACK, 0.65)
    box((w / 2, 2.0, d / 2 + 14), (w - 2, 3.8, 7.0), GRAPHITE, 0.42)

def case_from_data(profile, mat):
    x, y, z, w, h, d = profile["case_box_mm"]
    return box((x+w/2, y+h/2, z+d/2), (w, h, d), mat, 0.85)

def vented_shell(w, d, h, body_mat, vent_count, start_z, pitch):
    shell = box((w / 2, 6 + h / 2, d / 2), (w, h, d), body_mat, 1.2)
    for i in range(vent_count):
        z = start_z + i * pitch
        cutter = box((w / 2, 9 + h / 2, z), (w+2, h * 0.42, 1.85), DARK, 0.30)
        cut(shell, cutter)
        box((w / 2, 9 + h / 2, z), (w-4.0, h * 0.39, 1.7), DARK, 0.26)
    return shell

def mcb(profile, w, d):
    electrical_base(w, d, 6)
    case_from_data(profile, IVORY)
    box((w / 2, 16, d / 2), (w, 23, 68), IVORY, 1.15)
    for x in (8.8, 26.4):
        box((x, 47, 34), (13.4, 24, 30), GRAPHITE, 1)
        box((x, 60, 36), (9.4, 6.2, 15), BLACK, 0.76)
    box((w / 2, 65, 36), (26.4, 4.8, 7.7), GRAPHITE, 1.05)
    label_plate(w/2, 61.3, 59, w - 4, 6, RED)
    label_plate(w/2, 61.3, 20, w - 4, 6)

def fuse(profile, w, d):
    electrical_base(w, d, 5)
    case_from_data(profile, GRAPHITE)
    for x in (9, 27):
        box((x, 18.6, 40), (15, 25, 58), BLACK, 0.85)
        cylinder((x, 35.8, 39), 4.2, 30, GLASS, "z", .25)
        for z in (25.5, 52.5):
            cylinder((x, 35.8, z), 4.6, 4.7, STEEL, "z", .32)
        box((x, 35.8, 39), (0.7, .7, 24), COPPER, .12)
        box((x, 40.0, 61), (12.2, 6.5, 8), IVORY, .54)

def smps(profile, w, d):
    electrical_base(w, d, 6)
    vented_shell(w, 65, 49, IVORY, 12, 10, 4.1).location.y -= 0.015
    # Side slot backing was created with the shell; move those pieces with it.
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH" and obj.data.materials[0] == DARK:
            obj.location.y -= 0.015
    case_from_data(profile, GRAPHITE)
    label_plate(w / 2, 59.7, 47, 37, 46, GRAPHITE)
    label_plate(w / 2, 60.2, 35, 31, 9)
    cylinder((13, 60.2, 57), 1.85, 1.2, GREEN, bevel=0.15)
    cylinder((34, 60.2, 57), 2.5, 1.35, BLACK, bevel=0.15)

def plc(profile, w, d):
    electrical_base(w, d, 6)
    case_from_data(profile, GRAPHITE)
    box((w / 2, 16, d / 2), (w, 20, d - 2), IVORY, 1.15)
    box((w / 2, 39, 48), (w - 2, 9, 46), GRAPHITE, 0.95)
    box((53, 44, 46), (74, 1.05, 27), LABEL, .41)
    box((106, 46.75, 46), (18, 3, 22), BLACK, .54)
    for i in range(16):
        col = i % 8
        row = i // 8
        cylinder((24 + col * 6, 46.0, 39 + row * 7), 1.15, 1.0,
                 GREEN if i in (0, 9) else GRAPHITE, bevel=0.12, sides=12)
    for z in (27, 34, 61, 68):
        for x in (1.1, w - 1.1):
            box((x, 18, z), (2.0, 3.5, 3.7), DARK, .28)

def pos(profile, w, d):
    electrical_base(w, d, 6)
    case_from_data(profile, IVORY)
    label_plate(w / 2, 45.2, 38, 17.4, 18, GRAPHITE)
    for z in (33, 38, 43):
        cylinder((w / 2, 45.8, z), 1.28, 0.92, BLUE, bevel=0.13)
    for z in range(20, 83, 5):
        box((w - 0.15, 22, z), (0.35, 8, 1.9), DARK, 0.1)

def relay(profile, w, d):
    electrical_base(w, d, 6)
    box((w / 2, 13.6, 37.5), (26, 9.0, 40), BLACK, 1.0)
    for x in (6, 12.4, 18.6, 25):
        box((x, 22.4, 24.5), (2.5, 10, 2.1), BRASS, .20)
        box((x, 27.5, 28.6), (2.5, .75, 7.5), BRASS, .14)
    cylinder((15.5, 25, 41), 5.8, 17, COPPER, "x", .45)
    for x in (6.4, 24.6):
        cylinder((x, 25, 41), 6.2, 1.2, GRAPHITE, "x", .27)
    for i in range(16):
        cylinder((8 + i * .96, 25, 41), 5.95, .30, COPPER, "x", .09, sides=16)
    case_from_data(profile, GLASS)
    label_plate(w / 2, 33.2, 48, 21, 9)
    cylinder((23.2, 33.5, 36), 1.32, 1.02, AMBER, bevel=.13)

def timer(profile, w, d):
    electrical_base(w, d, 7)
    case_from_data(profile, BLACK)
    box((w / 2, 40.2, d / 2), (30, 7, 43), IVORY, 1.05)
    cylinder((w / 2, 45, 37.2), 11.5, 3.0, GRAPHITE, bevel=.41)
    cylinder((w / 2, 48.5, 37.2), 7.0, 5.4, IVORY, bevel=.70)
    box((w / 2 + 2.7, 51.4, 37.2), (4.3, .55, 1.05), DARK, .2)
    for i in range(11):
        angle = math.radians(29 + 28 * i)
        x = w / 2 + math.cos(angle) * 9.8
        z = 37.2 + math.sin(angle) * 9.8
        cylinder((x, 46.65, z), .43, .5, LABEL, sides=10)
    cylinder((9.4, 44.2, 20), 1.45, 1.0, RED, bevel=.12)

def xtb(profile, w, d):
    electrical_base(w, d, 5)
    case_from_data(profile, GRAPHITE)
    for x in (10, w / 2, w - 10):
        box((x, 23, 8.2), (14, 17.8, 12.5), BLACK, .75)
        case = box((x, 33.4, 8.2), (12.4, 4.3, 8.0), STEEL, .47)
        cut(case, box((x, 34.7, 8.2), (9.9, 3.5, 5.8), DARK, .36))
    label_plate(w / 2, 7.9, d - 2, w - 4, 3)

def tb(profile, w, d):
    electrical_base(w, d, 6)
    for i in range(40):
        x = 6.3 + i * 8.6
        box((x - 4.14, 9.25, 21), (.75, 17.0, 40.3), BLACK, .20, segments=1)
        label_plate(x, 15.23, 21, 7.3, 8.0)
        box((x, 7.5, 21), (7.6, 14.7, 10.0), GRAPHITE, .31, segments=1)
    box((w - 3.6, 9.5, 21), (1.05, 17, 40.3), BLACK, .23)

def servo(profile, w, d):
    electrical_base(w, d, 5)
    vented_shell(w, d, 42.5, GRAPHITE, 22, 13.5, 5.8)
    case_from_data(profile, BLACK)
    box((17.0, 50.1, 94.5), (7.8, 5.6, 130.5), BLACK, .31)
    box((14, 52, 22), (23, 8, 25), BLACK, .65)
    label_plate(14, 56.25, 19, 18, 10, BLUE)
    for x in (8, 13, 18):
        cylinder((x, 56.5, 29), 1.4, 1.0, RED, bevel=.10)
    for z in (43, 70, 67 + 25, 116):
        if z in (70, 92):
            length = 12
        else:
            length = 8
        shell = box((39, 62, z), (17.3, 4.4, length), STEEL, .71)
        cut(shell, box((39, 63.5, z), (11.8, 3.7, length - 2.6), DARK, .48))
    label_plate(37, 61.3, 135, 16, 14)

def panel():
    width, depth = DATA["panel_mm"]
    sheet = box((width/2, -1.6, depth/2), (width, 3.2, depth), PLATE, 1.5)
    for x in (12, width - 12):
        for z in (12, depth - 12):
            cut(sheet, cylinder((x, -1.6, z), 4.3, 7.0, DARK, sides=20))
    for frame in DATA["frames"]:
        x, z, w, d = (frame[key] for key in ("x", "y", "w", "h"))
        cx, cz = x + w / 2, z + d / 2
        if frame["type"] == "duct":
            box((cx, 1.3, cz), (w, 2.6, d), IVORY, .42)
            length = max(w, d)
            for offset in range(6, int(length) - 4, 14):
                for side in (0, 1):
                    at = (x + offset, 10, z + 2 + side*(d-4)) if w > d else (x + 2 + side*(w-4), 10, z + offset)
                    box(at, (8.4, 17.4, 3) if w > d else (3, 17.4, 8.4), IVORY, .42, segments=1)
        else:
            box((cx, 1.8, cz), (w, 3.6, d), STEEL, .42)
            for side in (4, d - 4):
                box((cx, 4.7, z + side), (w, 4.0, 5), STEEL, .60)
            for offset in range(16, int(w)-8, 28):
                box((x+offset, 3.65, cz), (13, .15, 4.3), GRAPHITE, .07)

BUILD = {"mcb": mcb, "fuse": fuse, "smps": smps, "plc": plc, "pos": pos,
         "relay": relay, "timer": timer, "xtb40": xtb, "xtb50": xtb, "tb": tb, "servo": servo}

only = set(sys.argv[sys.argv.index("--") + 1:]) if "--" in sys.argv else set()
if only - (set(BUILD) | {"panel"}):
    raise ValueError("Unknown catalog model in Blender arguments")
clear()
for key, definition in DATA["types"].items():
    if only and key not in only:
        continue
    BUILD[key](definition, *definition["outline_mm"])
    for port in definition["ports"]:
        if port["tool"] == "lever":
            lever_cell(port)
        else:
            screw_cell(port, definition["cell_mm"], IVORY if key == "mcb" else None)
    export(key)
if not only or "panel" in only:
    panel()
    export("panel")
