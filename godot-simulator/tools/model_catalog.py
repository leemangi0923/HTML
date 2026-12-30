"""Generate the catalog's original, dimensioned meshes with Blender."""
import json
import math
import sys
from pathlib import Path

import bpy

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(Path(__file__).resolve().parent))
from model_geometry import box, cable, cylinder, cut, group, material, xyz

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
        if obj.name.startswith(("Frame_", "Cover_", "Fuse_", "Insert", "Rocker", "DrillBlank_", "CordPlug", "PlcCover", "PlcFlap",
                                "FrameBlank_", "SheetBlank_", "Junction_", "FrameBolt_", "XtbLid", "TbCover")):
            continue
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

def screw(x, y, z, radius, cross=False):
    top = cylinder((x, y - 0.60, z), radius, 1.2, STEEL, bevel=0.11, sides=12, segments=1)
    cut(top, box((x, y + 0.09, z), (radius * 2.2, 0.93, 0.59), DARK))
    if cross:
        cut(top, box((x, y + 0.09, z), (0.59, 0.93, radius * 1.34), DARK))

def label_plate(x, y, z, w, d, mat=LABEL):
    box((x, y, z), (w, 0.42, d), mat, 0.18, segments=1)

def face_text(value, x, y, z, size, mat=LABEL):
    """Print a short front-face marking on the model's +Y plane."""
    curve = bpy.data.curves.new(value, "FONT")
    curve.body = value
    curve.size = size / 1000
    curve.align_x = "CENTER"
    curve.align_y = "CENTER"
    curve.resolution_u = 3
    curve.materials.append(mat)
    text = bpy.data.objects.new(value, curve)
    bpy.context.collection.objects.link(text)
    text.location = xyz(x, y, z)
    bpy.ops.object.select_all(action="DESELECT")
    text.select_set(True)
    bpy.context.view_layer.objects.active = text
    bpy.ops.object.convert(target="MESH")
    return text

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
    box((w / 2, 16.5, d / 2), (w, 22.5, d - 1), IVORY, 1.25, segments=2)
    box((w / 2, 32, d / 2), (w - .4, 6, 59), IVORY, .9, segments=2)
    front = case_from_data(profile, IVORY)
    for x in (10.45, 24.75):
        cut(front, box((x, 61, 40.7), (10, 8, 23.4), DARK, 1.2, segments=2))
        box((x, 57.6, 40.7), (9.3, 1.0, 22.6), DARK, .45)
    group("Rocker", mcb_rocker, w)

    for port in profile["ports"]:
        x, y, z = port["contact_mm"]
        well = box((x, y -.55, z), (16.8, 2.2, 11.2), IVORY, .7, segments=2)
        cut(well, cylinder((x, y -.55, z), 4.65, 4.4, DARK, sides=24))

    # Shallow molded seams and small circular marks on the case sides.
    for edge in (0.0, w):
        cut(front, box((edge, 43.7, 41), (1.1, 1, 37), DARK, .30, segments=1))
        for z in (22.5, 59.5):
            cut(front, box((edge, 46.8, z), (1.1, 7.0, 1.0), DARK, .3, segments=1))
        for z in (17.5, 64.5):
            cut(front, cylinder((edge, 53.6, z), 1.32, .98, DARK, "x", sides=16))

    label_plate(w / 2, 61.1, 15.75, w - 3, .75, RED)
    label_plate(18.0, 61.12, 19.8, 6.3, 4.5, RED)
    face_text("LS", 18.0, 61.36, 19.85, 3.8)
    face_text("BK63H", 7.1, 61.06, 19.8, 3.0, DARK)
    face_text("C6", 5.2, 61.06, 24.4, 2.7, DARK)
    face_text("LS ELECTRIC", 12.0, 61.06, 58.2, 2.3, GRAPHITE)
    face_text("O", 29.4, 61.06, 58.1, 3.0, DARK)

def mcb_rocker(w):
    for x in (10.45, 24.75):
        rocker = box((x, 60, 41), (8.1, 4.9, 20.4), BLACK, .85, segments=2)
        for z in (34.5, 38, 41.5, 45, 48.5):
            cut(rocker, box((x, 62.35, z), (7.4, .72, .46), DARK, .15, segments=1))
    link = material("BK63H linked rocker handle", (.22, .26, .22), .51)
    box((w / 2, 64.1, 50), (25.9, 5.9, 6.4), link, 1.2, segments=2)

def fuse(profile, w, d):
    resin = material("Fuse holder charcoal polymer", (.044, .052, .056), .53)
    glass = material("Fuse glass tube", (.72, .78, .80), .10, alpha=.20)
    cover = material("Fuse carrier clear polymer", (.66, .71, .74), .16, alpha=.16)
    rim = material("Fuse carrier molded edge", (.61, .65, .67), .21, alpha=.38)
    electrical_base(w, d, 5)
    for index, x in enumerate((9, 27)):
        box((x, 11.65, d / 2), (17.25, 18.3, d - .28), BLACK, .88, segments=2)
        tray = box((x, 25.9, 39.9), (16.65, 15.1, 55.7), resin, .72, segments=2)
        cut(tray, box((x, 32.7, 37.5), (11.75, 14.7, 36.8), DARK, .55, segments=2))
        box((x, 26.24, 37.5), (11.50, 1.37, 35.9), DARK, .48, segments=2)
        for z in (24.55, 50.45):
            fuse_contact_clip(x, z)
        for z in (15.55, 63.56):
            box((x, 33.91, z), (13.28, 1.55, 3.1), GRAPHITE, .40, segments=2)
        face_text("250V 15A", x, 33.50, 60.23, 1.79, LABEL)
        group(f"Fuse_{index}", fuse_insert, x, glass, cover, rim)
    for port in profile["ports"]:
        fuse_terminal(port, resin)


def fuse_contact_clip(x, z):
    box((x, 28.45, z), (8.68, 3.5, 5.78), BRASS, .43, segments=2)
    clip = box((x, 34.0, z), (10.45, 8.75, 4.18), STEEL, .48, segments=2)
    cut(clip, cylinder((x, 35.55, z), 4.45, 6, DARK, "z", sides=20))
    for side in (-1, 1):
        tip = box((x + side * 4.41, 37.87, z), (1.1, .81, 4.02), STEEL, .23)
        tip.rotation_euler.y = side * .18


def fuse_terminal(port, resin):
    x, y, z = port["contact_mm"]
    _, mouth_y, mouth_z = port["mouth_mm"]
    inward = port["insertion_axis"][2]
    for side in (-1, 1):
        box((x + side * 6.27, 24.1, z - .42 * inward),
            (2.0, 11.5, 11.0), resin, .46, segments=2)
    box((x, 24.3, z + 4.64 * inward), (11, 9.30, 1.58), resin, .42, segments=2)
    terminal = box((x, 23.47, mouth_z + 2.49 * inward), (9.8, 5.4, 6.25), STEEL, .49, segments=2)
    cut(terminal, cylinder((x, mouth_y, mouth_z + 2.49 * inward), 1.68, 7.4, DARK, "z", sides=16))
    box((x, 25.40, z), (7.7, .71, 6.04), BRASS, .36, segments=2)
    screw(x, y, z, 2.45, cross=True)
    face_text(port["mark"], x, 29.02, z + 4.64 * inward, 1.69, LABEL)


def fuse_insert(x, glass, cover, rim):
    cylinder((x, 35.65, 37.5), 3.29, 26.4, glass, "z", .18, sides=24, segments=2)
    for z in (24.68, 50.32):
        cylinder((x, 35.65, z), 3.56, 4.35, STEEL, "z", .31, sides=24, segments=2)
    box((x, 35.65, 37.5), (.43, .51, 22.2), STEEL, .13)
    box((x, 41.68, 40.0), (15.45, .94, 51.4), cover, .43, segments=2)
    for side in (-1, 1):
        box((x + side * 7.17, 40.33, 39.91), (1.08, 3.54, 50.7), rim, .43, segments=2)
        for z in (18.75, 56.2):
            box((x + side * 6.50, 36.81, z), (1.8, 6.5, 3.05), rim, .37, segments=2)
    for z in (15.4, 64.2):
        box((x, 40.90, z), (15.2, 2.4, 2.04), rim, .37, segments=2)
    box((x, 42.11, 61.12), (10.23, .72, 5.22), GRAPHITE, .37, segments=2)
    for z in (56.8, 57.8):
        box((x, 42.38, z), (8.45, .58, .46), rim, .18, segments=2)


def smps_shield(w, hinge_z, inward):
    # Fold the cover back toward the nameplate so both the screw and inlet stay exposed.
    hinge_height = 42.85
    pitch = math.radians(80)
    for along, depth, mat in ((5.9, 11.8, GLASS), (11.55, 0.5, STEEL)):
        y = hinge_height + along * math.sin(pitch)
        z = hinge_z + inward * along * math.cos(pitch)
        cover = box((w / 2, y, z), (43.5, 0.78, depth), mat, 0.3, segments=1)
        cover.rotation_euler.x = -inward * pitch
    for x in (5.6, w - 5.6):
        box((x, 39.6, hinge_z), (4.6, 5.6, 3.9), GRAPHITE, 0.45)
        cylinder((x, hinge_height, hinge_z), 1.42, 4.5, GLASS, "x", 0.22, sides=16)

def smps(profile, w, d):
    housing = material("SPB pale molded casing", (0.59, 0.62, 0.55), 0.52)
    nameplate = material("SPB dark green-gray print", (0.038, 0.060, 0.047), 0.54)
    electrical_base(w, d, 6)

    # A thin molded side shell with three bands of open, recessed ventilation slots.
    shell = box((w / 2, 23, d / 2), (w, 34, d), housing, 1.2, segments=2)
    cut(shell, box((w / 2, 23, d / 2), (w - 3.5, 36, d - 3.5), DARK, 0.7))
    for start, count in ((5.6, 4), (28.4, 12), (80.2, 4)):
        for i in range(count):
            z = start + 2.9 * i
            cut(shell, box((w / 2, 22.8, z), (w + 2, 19.6, 1.2), DARK, 0.37, segments=1))
    for port in profile["ports"]:
        x, y, z = port["mouth_mm"]
        cut(shell, cylinder((x, y, z), 1.61, 5.0, DARK, "z", sides=16))
    box((w / 2, 23, d / 2), (w - 6.2, 30, d - 6.5), DARK, 0.8, segments=2)
    case_from_data(profile, housing)

    for bank in (6.5, d - 6.5):
        box((w / 2, 33.4, bank), (45.2, 4.3, 12.7), GRAPHITE, 0.6)
    for port in profile["ports"]:
        x, y, z = port["contact_mm"]
        plate = box((x, y + 0.97, z), (8.1, 0.35, 8.8), BRASS, 0.16, segments=1)
        cut(plate, cylinder((x, y + 0.97, z), 3.17, 2.5, DARK, sides=16))

    label_plate(w / 2, 59.20, 47.4, 43.0, 61.2, nameplate)
    for port in profile["ports"]:
        x, _, z = port["contact_mm"]
        face_text(port["mark"], x, 59.44, 19.7 if z < d / 2 else 76.0, 2.7)
    face_text("OUTPUT 24VDC", w / 2, 59.44, 24.2, 2.4)
    for z, label, lens in ((31.0, "DC ON", GREEN), (37.3, "DC LOW", GRAPHITE)):
        cylinder((10.5, 59.47, z), 1.8, 1.15, lens, bevel=0.16, sides=16)
        face_text(label, 20.0, 59.44, z, 2.2)
    cylinder((36.8, 59.61, 33.7), 3.75, 1.0, LABEL, bevel=0.15, sides=24)
    cylinder((36.8, 60.03, 33.7), 2.9, 1.1, BLACK, bevel=0.13, sides=24)
    box((36.8, 60.62, 33.7), (0.62, 0.19, 4.4), LABEL, 0.05, segments=1).rotation_euler.z = -0.38
    face_text("V.ADJ", 36.8, 59.44, 40.1, 2.2)
    face_text("AUTONICS", 34.8, 59.44, 47.0, 2.45, AMBER)
    face_text("SPB-120-24", w / 2, 59.44, 53.5, 4.1)
    face_text("POWER SUPPLY", w / 2, 59.44, 59.3, 2.65)
    face_text("INPUT 100-240VAC", w / 2, 59.44, 68.8, 2.35)

    smps_shield(w, 12.35, 1)
    smps_shield(w, d - 12.35, -1)

def plc(profile, w, d):
    slate = material("PLC charcoal housing", (.095, .111, .128), .61)
    fascia = material("PLC silver-gray face", (.51, .56, .59), .45)
    lid = material("PLC graphite cover", (.135, .153, .172), .53)
    electrical_base(w, d, 6)
    shell = box((w / 2, 27.5, d / 2), (w, 43, d), slate, 0.8, segments=2)
    for z in (0, d):
        for x, width in ((14, 22), (42, 29), (71, 24), (94, 15)):
            for y in (15, 20, 25, 30, 35):
                cut(shell, box((x, y, z), (width, 2.6, 4), DARK, .32, segments=1))
        for x in (14, 42, 71, 94):
            box((x, 25, 3.5 if z == 0 else d - 3.5), (14, 25, .35), DARK)
    box((w / 2, 2.0, 30), (24, 3, 15), fascia, .5)
    for x in (1.8, w - 1.8):
        box((x, 55.4, 30), (3.6, 13, d), fascia, .42, segments=2)
    for z in (7.4, 52.6):
        box((w / 2, 49.2, z), (w - 7.2, 10, 13.9), BLACK, .18)
    frame = box((w / 2, 56.4, d / 2), (w - 1.2, 16.2, 32.0), fascia, .40, segments=2)
    cut(frame, box((13.7, 64.8, 29.7), (24, 18, 28), DARK, .45, segments=2))
    # Communications bay behind the small left access flap.
    box((13.7, 56.15, 29.7), (23.3, .6, 27.5), slate, .25)
    usb = box((9, 58.0, 24.5), (7.7, 3, 4.4), STEEL, .45)
    cut(usb, box((9, 59.6, 24.5), (5.8, 2.2, 2.8), DARK, .23))
    for x in (7.1, 8.05, 9, 9.95, 10.9):
        box((x, 58.9, 24.6), (.43, .15, 1.9), BRASS)
    socket = cylinder((17.5, 58.8, 33.1), 5.4, 3.8, BLACK, bevel=.29)
    cut(socket, cylinder((17.5, 60.5, 33.1), 4.25, 3.2, DARK))
    for x, z in ((15.6, 31.4), (17.5, 31.2), (19.4, 31.4), (16.2, 34.5), (18.8, 34.5)):
        cylinder((x, 59.2, z), .41, .9, STEEL, sides=10)
    box((8.8, 57.4, 34.7), (5, 1.7, 2.0), RED, .32)
    group("PlcFlap", plc_flap, fascia)
    for outer in (True, False):
        group("PlcCoverTop" if outer else "PlcCoverBottom", plc_terminal_cover, w, d, outer, lid, slate)
    face_text("LS", 30.3, 64.54, 20.2, 4.4, slate)
    box((32.7, 64.54, 25.3), (12.8, .12, 4.1), RED, .09, segments=1)
    face_text("XGB", 32.7, 64.65, 25.35, 3.1)
    face_text("XBC-DN32H", 37.3, 64.55, 29.45, 3.25, slate)
    for z, caption in ((33.8, "PWR"), (37.5, "RUN"), (41.2, "ERR")):
        box((29.1, 64.53, z), (1.8, .10, 1.8), BLACK, .06)
        face_text(caption, 33.7, 64.55, z, 2.45, slate)
    for z, first in ((20, 0), (26.4, 8), (35.2, 32), (41.6, 40)):
        for col in range(8):
            x = 48 + col * 3.7
            box((x, 64.54, z), (1.55, .09, 1.55), BLACK, .06)
            face_text(f"{first + col:02X}", x, 64.55, z + 2.1, 1.75, slate)
    face_text("IN", 79.5, 64.55, 23.2, 2.6, slate)
    face_text("OUT", 81, 64.55, 38.5, 2.6, slate)

def plc_terminal_cover(w, d, outer, lid, slate):
    z = 6.9 if outer else d - 6.9
    edge = 0 if outer else d
    box((w / 2, 63.6, z), (w - .6, 2.8, 13.8), lid, .50, segments=2)
    for x in (3, w - 3):
        box((x, 61.5, z), (1.8, 4.3, 12.5), lid, .23)
    for offset in (3.6, 9.4):
        box((w / 2, 61.8, edge + (offset if outer else -offset)), (w - 10, .8, .85), slate, .16)
    face_text("▼" if outer else "▲", w / 2, 65, z, 3.1, slate)

def plc_flap(fascia):
    box((13.7, 63.8, 29.7), (23.6, 1.4, 27.5), fascia, .4)
    box((24.2, 64.5, 29.7), (.45, .15, 20), GRAPHITE, .06)
    for z in (18.9, 40.5):
        box((22.6, 64.52, z), (4.1, .18, .55), GRAPHITE, .09)
    face_text("> OPEN", 11.3, 64.56, 30, 2.55, GRAPHITE)

def pos(profile, w, d):
    casing = material("Positioning card charcoal shell", (.080, .095, .108), .61)
    connector = material("Positioning card deep connector", (.024, .030, .035), .50)
    body = box((w / 2, 31, d / 2), (w, 62, d), casing, .56, segments=2)
    cut(body, box((13.1, 61.2, 30), (11.2, 9.1, 43), DARK, .55, segments=2))
    for z in range(13, 42, 4):
        cut(body, box((w, 32, z), (3.5, 19, 2.25), DARK, .30, segments=1))
        box((w - 2, 32, z), (.25, 18.3, 1.8), DARK)
    box((13.1, 56.85, 30), (10.4, 1.3, 42.2), connector, .36)
    for x in (8.8, 17.4):
        box((x, 60.5, 30), (1.15, 5.4, 42), connector, .22)
    for index in range(20):
        z = 11.0 + index * 2
        for x in (11.2, 14.75):
            box((x, 58.5, z), (1.9, 1.7, .47), STEEL, .13, segments=1)
    for z in (3.8, d - 3.8):
        box((13.5, 62.5, z), (12.7, 5, 7.2), connector, .46, segments=2)
        for offset in (-1.8, -.6, .6, 1.8):
            box((13.5, 64.82, z + offset), (10.6, .36, .45), casing, .09)
    face_text("XBF-PD02A", 9.1, 62.03, 7.2, 2.25)
    for z, caption in ((12.5, "RUN"), (16.2, "X"), (19.9, "Y")):
        box((2.2, 62.20, z), (1.12, .37, 1.15), GRAPHITE, .09)
        face_text(caption, 4.8, 62.03, z, 1.45)
    box((19.85, 25, 14), (.28, 21, 16.5), LABEL, .20)
    for y, length in ((20, 9), (22.3, 11), (26, 7.7), (31, 12)):
        box((20, y, 14), (.035, .24, length), GRAPHITE)
    box((w / 2, 1.25, 30), (14, 2.5, 12), GRAPHITE, .45)

RELAY_PIN_ROWS = ((27, (8, 13.5, 19, 24.5)), (34, (8, 13.5, 19, 24.5)),
                  (41, (8, 13.5, 19, 24.5)), (48, (8, 24.5)))


def relay(profile, w, d):
    socket = material("Relay socket molded charcoal", (.049, .062, .070), .55)
    terminal_ink = material("Relay yellow terminal print", (.83, .57, .080), .65)
    electrical_base(w, d, 5.8)
    base = box((w / 2, 13.1, 37.5), (26, 8, 40), socket, .85, segments=2)
    cut(base, box((w / 2, 16.9, 37.5), (23.7, 9.3, 35.9), DARK, .63, segments=2))
    tray = box((w / 2, 13.12, 37.5), (23.35, 2.2, 35.5), GRAPHITE, .51, segments=2)
    for z, row in RELAY_PIN_ROWS:
        for x in row:
            cut(tray, box((x, 13.12, z), (1.72, 4.1, 3.34), DARK, .22, segments=2))
            box((x + .66, 12.75, z), (.32, 1.48, 2.55), BRASS, .10, segments=1)
    cut(tray, cylinder((w / 2, 13.12, 52.5), 1.55, 4.1, DARK, sides=16))
    face_text("KH-RS-14M", w / 2, 14.25, 22.25, 2.1)
    for x in (2.42, w - 2.42):
        for z in (19.35, 55.65):
            box((x, 16.55, z), (2.05, 3.05, 4.6), socket, .4, segments=2)

    for port in profile["ports"]:
        relay_terminal(port, socket, terminal_ink)
    group("Insert", relay_insert, w)


def relay_terminal(port, socket, ink):
    x, screw_y, z = port["contact_mm"]
    _, mouth_y, mouth_z = port["mouth_mm"]
    inward = port["insertion_axis"][2]
    for side in (-1, 1):
        box((x + side * 3.10, 10.30, z - .22 * inward),
            (.88, 7.58, 7.62), socket, .28, segments=2)
    box((x, 10.65, z + 3.23 * inward), (5.45, 6.65, 1.05), socket, .27, segments=2)
    clamp = box((x, 9.47, z - 1.45 * inward), (4.75, 4.75, 4.9), STEEL, .36, segments=2)
    cut(clamp, cylinder((x, mouth_y, z - 1.45 * inward), 1.23, 5.55, DARK, "z", sides=14))
    box((x, 11.26, z), (4.25, .61, 4.75), BRASS, .31, segments=2)
    screw(x, screw_y, z, 1.56, cross=True)
    face_text(port["mark"], x, 14.02, z + 3.22 * inward, 1.51, ink)


def relay_insert(w):
    transparent = material("Relay clear polycarbonate", (.67, .74, .76), .13, alpha=.19)
    edge = material("Relay clear case rim", (.59, .68, .71), .19, alpha=.34)
    coil_bobbin = material("Relay ivory coil bobbin", (.66, .57, .44), .51)
    center = w / 2
    box((center, 18.15, 37.5), (25.9, 2.5, 38.75), BLACK, .72, segments=2)
    for z, row in RELAY_PIN_ROWS:
        for x in row:
            box((x, 15.27, z), (.68, 4.40, 2.06), BRASS, .13, segments=2)
    cylinder((center, 15.43, 52.5), 1.02, 4, GRAPHITE, bevel=.12, sides=12)
    shell = box((center, 25.88, 37.5), (26.5, 14.86, 39.4), transparent, 1.0, segments=3)
    cut(shell, box((center, 23.32, 37.5), (24.95, 18.15, 37.8), DARK, .65, segments=2))
    for x in (2.36, w - 2.36):
        box((x, 19.42, 37.5), (1.0, 1.09, 35.25), edge, .32)
        for z in (21.38, 53.68):
            box((x, 22.10, z), (1.15, 4.8, 2.1), edge, .4, segments=2)
    box((center, 24.30, 24.75), (22.8, 9.14, 9.55), GRAPHITE, .62, segments=2)
    for x in (6.7, 12.55, 18.4, 24.25):
        box((x, 25.0, 25.55), (2.2, 6.81, 7.22), BRASS, .22, segments=2)
        leaf = box((x, 28.94, 26.0), (1.64, .51, 6.57), BRASS, .17)
        leaf.rotation_euler.x = .19
        cylinder((x, 29.55, 28), .72, .65, STEEL, bevel=.12, sides=12)
    cylinder((center, 24.75, 37.45), 5.65, 17.6, COPPER, "x", .33)
    for side in (-1, 1):
        cylinder((center + side * 9.25, 24.75, 37.45), 6.15, 1.44,
                 coil_bobbin, "x", .32, sides=20, segments=2)
    for turn in range(18):
        cylinder((center + (turn - 8.5) * .91, 24.75, 37.45), 5.73, .40,
                 COPPER, "x", .09, sides=16, segments=1)
    box((center, 25.2, 47.25), (20.5, 6.35, 5.45), PLATE, .47)
    label_plate(center, 33.28, 49.95, 23.25, 12.85)
    face_text("KACON", center, 33.52, 45.93, 2.45, GRAPHITE)
    face_text("HR705-4PL", center, 33.52, 49.5, 2.35, DARK)
    face_text("DC24V", 11.0, 33.52, 53.89, 2.0, DARK)
    cylinder((5.45, 32.85, 53.70), .93, .94, RED, bevel=.13, sides=14)


def timer_pin_centers(w, d):
    for index in range(8):
        angle = math.radians(22.5 + 45 * index)
        yield w / 2 + 6.2 * math.sin(angle), d / 2 - 6.2 * math.cos(angle)


def timer(profile, w, d):
    clip = material("Timer blue retaining clip", (.037, .192, .46), .39)
    ink = material("Timer yellow terminal markings", (.79, .56, .083), .63)
    electrical_base(w, d, 6.7)
    box((w / 2, 9.1, d / 2), (w - 1, 6.1, 51.5), GRAPHITE, .85, segments=2)
    ring = cylinder((w / 2, 13.8, d / 2), 11.45, 8.6, BLACK, bevel=.44, sides=32, segments=2)
    cut(ring, cylinder((w / 2, 16.25, d / 2), 9.54, 8.10, DARK, sides=32))
    socket = cylinder((w / 2, 14.05, d / 2), 9.40, 2.95, GRAPHITE, bevel=.28, sides=32)
    for x, z in timer_pin_centers(w, d):
        cut(socket, cylinder((x, 14.05, z), 1.06, 4.3, DARK, sides=14))
        box((x + .70, 13.24, z), (.35, 1.04, 1.28), BRASS, .11, segments=1)
    cut(socket, cylinder((w / 2, 14.05, d / 2), 2.35, 4.3, DARK, sides=20))
    cut(socket, box((w / 2, 14.05, d / 2 - 2.42), (1.25, 4.3, 2.35), DARK, .12))
    face_text("KH-TDR-R8", w / 2, 12.24, 52.0, 2.30)
    for x in (2.03, w - 2.03):
        box((x, 11.25, d / 2), (3.66, 10.25, 11.4), clip, .56, segments=2)
        box((x, 16.66, d / 2), (3.66, 1.35, 12.55), clip, .37, segments=2)
        for z in (d / 2 - 3.1, d / 2, d / 2 + 3.1):
            box((x, 17.40, z), (2.94, .49, .7), clip, .17, segments=1)
    for port in profile["ports"]:
        timer_terminal(port, ink)
    group("Insert", timer_insert, w, d)


def timer_terminal(port, ink):
    x, screw_y, z = port["contact_mm"]
    _, mouth_y, mouth_z = port["mouth_mm"]
    inward = port["insertion_axis"][2]
    for side in (-1, 1):
        box((x + side * 4.12, 11.0, z - .2 * inward),
            (1.02, 9.05, 10.6), BLACK, .31, segments=2)
    box((x, 11.44, z + 4.58 * inward), (7.35, 7.9, 1.18), GRAPHITE, .32, segments=2)
    saddle = box((x, 11.36, mouth_z + 2.7 * inward), (6.63, 5.70, 6.15), STEEL, .4, segments=2)
    cut(saddle, cylinder((x, mouth_y, mouth_z + 2.7 * inward), 1.44, 6.9, DARK, "z", sides=14))
    box((x, 13.42, z), (5.70, .71, 5.8), BRASS, .25, segments=2)
    screw(x, screw_y, z, 1.84, cross=True)
    face_text(port["mark"], x, 15.41, z + 4.58 * inward, 1.50, ink)


def timer_insert(w, d):
    beige = material("Timer warm beige mold", (.63, .57, .44), .53)
    navy = material("Timer navy face ink", (.066, .129, .209), .58)
    red_lens = material("Timer UP red lens", (.43, .014, .033), .23)
    green_lens = material("Timer ON green lens", (.029, .25, .090), .25)
    center = w / 2
    depth = d / 2
    box((center, 19.1, depth), (30.85, 2.5, 43.5), BLACK, .74, segments=2)
    for x, z in timer_pin_centers(w, d):
        cylinder((x, 15.99, z), .57, 4.46, BRASS, bevel=.13, sides=12)
    cylinder((center, 15.99, depth), 1.73, 4.46, GRAPHITE, bevel=.18, sides=16)
    box((center, 16.05, depth - 1.99), (.78, 4.33, .9), GRAPHITE, .10)
    box((center, 29.55, depth), (34.3, 20.2, 44.6), beige, 1.42, segments=3)
    box((center, 39.05, depth), (37.3, 2.2, 48.3), GRAPHITE, .81, segments=2)
    box((center, 41.3, depth), (37.3, 3.1, 48.3), IVORY, 1.08, segments=3)

    face_text("nux", 9.0, 42.88, 16.75, 3.0, navy)
    face_text("HANYOUNG", 9.0, 42.88, 19.56, 1.52, navy)
    for z, mark, lens in ((15.81, "UP", red_lens), (19.60, "ON", green_lens)):
        cylinder((30.10, 42.94, z), 1.42, .36, GRAPHITE, bevel=.13, sides=16)
        cylinder((30.10, 43.20, z), 1.02, .43, lens, bevel=.18, sides=16)
        face_text(mark, 34.06, 42.88, z, 1.54, DARK)
    face_text("T38N", 8.45, 42.88, 53.57, 2.53, DARK)
    face_text("TIMER", 8.35, 42.88, 57.15, 1.67, DARK)
    box((33.4, 42.94, 54.19), (3.85, .45, 5.5), GRAPHITE, .32, segments=2)
    box((33.4, 43.40, 52.78), (2.40, .62, 1.61), IVORY, .22, segments=2)
    for index, unit in enumerate(("s", "m", "h")):
        face_text(unit, 36.57, 42.88, 52.78 + index * 1.48, 1.17, DARK)
    face_text("10 RANGE", 32.9, 42.88, 58.25, 1.18, DARK)
    timer_dial(center, 36.6)


def timer_dial(x, z):
    indicator = material("Timer red pointer", (.68, .024, .030), .43)
    cylinder((x, 43.55, z), 13.65, 1.64, STEEL, bevel=.27, sides=48)
    for index in range(36):
        timer_tick(x, z, math.tau * index / 36, 13.33, 1.34, .52, 43.94, GRAPHITE)
    cylinder((x, 44.50, z), 11.89, .8, GRAPHITE, bevel=.21, sides=48, segments=2)
    for index in range(21):
        angle = math.radians(-135 + 270 * index / 20)
        is_whole_second = index % 2 == 0
        timer_tick(x, z, angle, 10.85, 1.78 if is_whole_second else .93, .23, 44.94, LABEL)
        if is_whole_second:
            face_text(str(index // 2), x + 8.24 * math.sin(angle), 44.93,
                      z - 8.24 * math.cos(angle), 1.65, LABEL)
    timer_tick(x, z, math.radians(-135), 7.80, 6.67, .56, 45.10, indicator)
    cylinder((x, 46.17, z), 4.53, 3.17, IVORY, bevel=.66, sides=28, segments=2)
    timer_tick(x, z, math.radians(-135), 2.32, 2.78, .46, 47.78, GRAPHITE)


def timer_tick(x, z, angle, radius, length, width, y, mat):
    tick = box((x + radius * math.sin(angle), y, z - radius * math.cos(angle)),
               (width, .22, length), mat)
    tick.rotation_euler.z = -angle


def xtb(profile, w, d):
    resin = material("XTB molded ivory", (.67, .70, .61), .53)
    wells = material("XTB recessed terminal resin", (.37, .43, .34), .55)
    yellow = material("XTB yellow rail latch", (.97, .64, .038), .41)
    print_ink = material("XTB blue print", (.019, .16, .42), .55)

    box((w / 2, 3.8, d / 2), (w, 7.6, d), resin, 1.15)
    connector_deck = box((w / 2, 10.35, 7.4), (w - 1, 6, 14.8), resin, 1)
    for x in (11, w - 11):
        cut(connector_deck, box((x, 10.5, 7.3), (4.5, 7, 7), DARK, 2, segments=4))
        box((x, 7.9, 7.3), (4.35, .3, 6.9), wells, 1.9)
    box((w / 2, 8.35, 29), (w - 3.2, 2.7, 28.9), wells, .7)
    for x in (1.1, w - 1.1):
        box((x, 8.95, 29), (2.2, 6.8, 28.9), resin, .5)

    columns = len(profile["ports"]) // 2
    xtb_socket(w, columns, 74 if columns == 20 else 89, resin)
    face_text("IOLINK", 12, 13.37, 2.55, 2.6, print_ink)
    label_plate(w - 10.5, 13.4, 2.65, 16.8, 4.8, RED)
    face_text("XTB-%dH" % (columns * 2), w - 10.5, 13.63, 2.65, 2.35)

    box((w / 2, 2.2, d - .35), (16.2, 4.1, 7.9), yellow, .8)
    for rib in range(-6, 7):
        box((w / 2 + rib * 1.08, 4.36, d + 1.28), (.42, .47, 3.8), yellow, .15)
    for x in (5.1, w - 5.1):
        cylinder((x, 16.5, 14.6), 1.22, 4.6, resin, "x", .15, sides=12)
    for port in profile["ports"]:
        xtb_terminal(port, resin, wells)
    group("XtbLid", xtb_lid, profile, w)


def xtb_socket(w, columns, width, resin):
    socket = box((w / 2, 15.25, 7.25), (width, 7.5, 10.6), BLACK, .66, segments=2)
    cut(socket, box((w / 2, 17.85, 7.25), (width - 3, 6.0, 7.3), DARK, .35))
    box((w / 2, 14.92, 7.25), (width - 3.2, .28, 7.1), DARK, .25)
    for i in range(columns):
        x = w / 2 - width / 2 + 3 + i * (width - 6) / (columns - 1)
        for z in (5.5, 8.75):
            box((x, 15.85, z), (.64, 1.8, 1.72), BRASS, .12, segments=1)
    for x in (w / 2 - width / 2 + .5, w / 2 + width / 2 - .5):
        ear = box((x, 16.25, 7.25), (3.8, 6.2, 12.1), GRAPHITE, .6)
        cut(ear, box((x, 18.8, 7.25), (1.9, 3.2, 5.4), DARK, .29))
    box((w / 2, 16.6, 11.05), (4.9, 3, 1.9), resin, .20)


def xtb_terminal(port, resin, wells):
    x, y, z = port["contact_mm"]
    _, entry_y, entry_z = port["mouth_mm"]
    barrier = box((x, 11.1, z - .65), (6.35, 8.2, 10.8), resin, .46, segments=2)
    cut(barrier, box((x, 14.0, z - .95), (4.92, 5.6, 6.4), DARK, .30, segments=2))
    cut(barrier, box((x, entry_y, entry_z + .42), (3.05, 2.6, 4.3), DARK, .44, segments=2))
    box((x, 11.4, z - .85), (4.6, .62, 6.0), wells, .30)
    box((x, 11.97, z - .15), (4.0, .6, 4.7), STEEL, .22)
    screw(x, y, z, 1.73, cross=True)


def xtb_lid(profile, w):
    box((w / 2, 16.65, 28.9), (w - 4.5, .88, 28.6), GLASS, .33, segments=2)
    for z in (14.95, 42.85):
        box((w / 2, 16.65, z), (w - 4.5, 1.65, 1.2), GLASS, .37)
    for x in (2.9, w - 2.9):
        box((x, 16.65, 29), (1.25, 1.65, 27.8), GLASS, .35)
    box((w / 2, 16.65, 28.7), (w - 8, 1.13, 17.5), LABEL, .18)
    box((w / 2, 17.24, 28.7), (w - 8.4, .04, .15), GRAPHITE)
    box((w / 2, 16.05, 28.7), (w - 8.4, .04, .15), GRAPHITE)
    for port in profile["ports"]:
        x, _, z = port["contact_mm"]
        paper_z = 24.4 if z < 30 else 33
        if x > 8.2:
            for face_y in (17.24, 16.05):
                box((x - 3.5, face_y, paper_z), (.13, .04, 7.9), GRAPHITE)
        face_text(port["key"], x, 17.27, paper_z, 2.4, DARK)
        inner = face_text(port["key"], x, 16.02, paper_z, 2.4, DARK)
        inner.rotation_euler.x = math.pi


XTB50_NOTES = {
    "B2": "Z0", "B5": "FR-", "B6": "RP-", "B9": "-", "B10": "-", "B12": "-", "B25": "+",
    "A3": "/Z0", "A5": "FR+", "A6": "RP+", "A10": "-", "A24": "-",
}


def xtb50(profile, w, d):
    resin = material("XTB50 warm gray molding", (.55, .54, .49), .57)
    recess = material("XTB50 recessed gray", (.29, .28, .25), .66)
    latch = material("XTB50 yellow DIN release", (.94, .49, .014), .38)
    clear_lid = material("XTB50 clear cover", (.72, .73, .75), .15, alpha=.20)
    ink = material("XTB50 label ink", (.165, .156, .143), .72)

    box((w / 2, 3.9, d / 2), (w, 7.8, d), resin, 1.05, segments=2)
    # The single connector pocket interrupts the rear shoulders and opens toward the terminals.
    deck = box((w / 2, 13.25, 8.1), (w - 1, 12.5, 16.2), resin, .95, segments=2)
    cut(deck, box((w / 2, 16.6, 10.2), (83, 16, 17.6), DARK, 2.4, segments=2))
    for x in (11, w - 11):
        cut(deck, cylinder((x, 18.1, 11.1), 2.6, 6.6, DARK, sides=18))
        box((x, 15, 11.1), (4.5, .27, 4.7), recess, .9)
    face_text("XTB-50H", 24, 19.53, 4.1, 2.5, ink)

    for x in (1.45, w - 1.45):
        box((x, 10.4, 22.2), (2.9, 19.2, 43), resin, .8, segments=2)
        cylinder((x, 20.2, 3.5), 1.15, 3.4, resin, "x", .16, sides=14)
    for z in (22, 36):
        box((w / 2, 9.05, z - 1.75), (w - 4.7, 3, 10.9), resin, .44)
        box((w / 2, 12.2, z - 5.45), (w - 4.7, 7.9, 1.6), resin, .28, segments=2)
    box((w / 2, 5.65, 42.4), (w - 2.7, 5.1, 2.8), resin, .65)
    for port in profile["ports"]:
        xtb50_terminal(port, resin, recess)

    xtb50_socket(w)
    release = box((w / 2, 3.1, d + .65), (24.2, 5.6, 6.1), latch, .9, segments=2)
    cut(release, box((w / 2, 5.7, d - .5), (7, 2.3, 3.7), DARK, .46))
    for rib in range(-13, 14):
        box((w / 2 + rib * .83, 2.0, d + 3.62), (.35, 2.9, .61), latch, .12, segments=1)
    group("XtbLid", xtb50_lid, profile, w, clear_lid, ink)


def xtb50_terminal(port, resin, recess):
    x, y, z = port["contact_mm"]
    box((x, 10.68, z - .6), (5.8, .55, 7.9), recess, .34, segments=1)
    box((x + 3.32, 12.25, z - .9), (.89, 7.6, 9.5), resin, .31, segments=2)
    box((x, 11.4, z + .3), (4.63, 1.4, 5.5), STEEL, .39, segments=2)
    screw(x, y, z, 1.98, cross=True)


def xtb50_socket(w):
    box((w / 2, 11.25, 8.2), (75.7, 3.6, 9.4), BLACK, .6)
    for z in (4.15, 12.35):
        box((w / 2, 14.3, z), (75.7, 5.2, 1.1), BLACK, .29, segments=2)
    # Two shallow dividers create the three visible banks inside the same connector.
    for column in range(25):
        for z in (6.7, 9.6):
            box((w / 2 + (column - 12) * 2.65, 13.7, z),
                (.6, 1.9, 1.35), BRASS, .12, segments=1)
    for x in (w / 2 - 11.93, w / 2 + 11.93):
        box((x, 14.3, 8.25), (.75, 4.5, 7.25), GRAPHITE, .12)
    for side in (-1, 1):
        x = w / 2 + side * 38.3
        ear = box((x, 16.2, 8.9), (3.9, 9.0, 11.4), GRAPHITE, .59, segments=2)
        ear.rotation_euler.y = side * .18
        for inset in (-.85, 0, .85):
            grip = box((x + side * 1.05 + inset, 20.65, 9.2), (.30, .55, 8.6), BLACK, .11)
            grip.rotation_euler.y = side * .18


def xtb50_lid(profile, w, clear_lid, ink):
    box((w / 2, 20.2, 27.45), (w - 4, 1.1, 28.1), clear_lid, .48, segments=2)
    for z in (13.8, 41.15):
        box((w / 2, 20.2, z), (w - 4.3, 1.84, 1.32), clear_lid, .41, segments=2)
        for fraction in (.045, .27, .5, .73, .955):
            box((w * fraction, 21.01, z), (5.3, 1.15, 2.4), clear_lid, .32)
    for x in (2.65, w - 2.65):
        box((x, 20.2, 27.45), (1.45, 1.84, 27.85), clear_lid, .42)
    for x, label, label_mat in ((8.6, "IOLINK", BLUE), (w - 8.6, "XTB", RED)):
        arm = box((x, 20.2, 8.8), (13.2, 2.18, 13.9), clear_lid, .76, segments=2)
        cut(arm, cylinder((x, 20.2, 3.5), .99, 15, DARK, "x", sides=14))
        cylinder((x, 20.2, 3.5), .91, 12.5, STEEL, "x", .10, sides=14)
        if label == "XTB":
            label_plate(x, 21.38, 7.65, 10.2, 5.4, label_mat)
            label_mat = LABEL
        face_text(label, x, 21.64, 7.65, 2.58, label_mat)

    # The ruled white insert has handwritten notes outside and pin numbers inside.
    box((w / 2, 20.23, 27.5), (w - 7.4, .22, 24.95), LABEL, .15, segments=1)
    for face_y in (20.36, 20.10):
        box((w / 2, face_y, 27.45), (w - 7.7, .033, .16), ink)
    for port in profile["ports"]:
        x, _, z = port["contact_mm"]
        outer_z, inner_z = (21.1, 33.8) if z < 30 else (33.8, 21.1)
        if x - 3.5 > 3.85:
            for face_y, paper_z in ((20.36, outer_z), (20.10, inner_z)):
                box((x - 3.5, face_y, paper_z), (.11, .033, 12.45), ink)
        if port["key"] in XTB50_NOTES:
            note = face_text(XTB50_NOTES[port["key"]], x, 20.383, outer_z, 2.53, ink)
            note.rotation_euler.z = math.radians(4 if int(port["key"][1:]) % 2 else -5)
        inner = face_text(port["key"], x, 20.07, inner_z, 2.27, ink)
        inner.rotation_euler.x = math.pi


def tb(profile, w, d):
    resin = material("TB charcoal insulation", (.031, .038, .042), .54)
    seat = material("TB recessed phenolic", (.018, .023, .026), .67)
    paper = material("TB ivory marker paper", (.79, .79, .73), .72)
    box((w / 2, 3.1, d / 2), (w, 6.2, d), resin, .74, segments=2)
    box((w / 2, 7.55, d / 2), (w - 2.4, 4.8, d - 1.1), seat, .48, segments=2)
    box((w / 2, 11.72, d / 2), (w - 3, 6.8, 11.4), resin, .54, segments=2)

    for port in profile["ports"]:
        tb_terminal(port)
        if not port["key"].endswith(".t"):
            continue
        number = port["key"].split(".")[0]
        x = port["contact_mm"][0]
        box((x - 4.3, 12.8, d / 2), (.91, 9.8, d - 1.9), resin, .28, segments=2)
        box((x, 15.41, d / 2), (7.36, .54, 10.55), paper, .21, segments=2)
        if port["mark"] == port["key"]:
            face_text(number, x, 15.70, d / 2, 3.15, DARK)
        else:
            face_text(number, x, 15.70, 18.42, 2.06, GRAPHITE)
            face_text(port["mark"], x, 15.70, 22.76, 3.18, DARK)
    box((w - 2, 12.8, d / 2), (.91, 9.8, d - 1.9), resin, .28, segments=2)
    for x in (1, w - 1):
        box((x, 10.05, d / 2), (2, 14.7, d - 1.05), resin, .47, segments=2)
        box((x, 20.8, d / 2), (2, 7.1, 11.4), resin, .42, segments=2)
    group("TbCover", tb_cover, w, d)


def tb_terminal(port):
    x, screw_y, z = port["contact_mm"]
    _, mouth_y, mouth_z = port["mouth_mm"]
    inward = port["insertion_axis"][2]
    throat_z = mouth_z + 2.75 * inward
    box((x, 10.2, throat_z), (5.9, .97, 6.6), BRASS, .24, segments=2)
    clamp = box((x, 12.5, throat_z), (5.6, 4.25, 6.0), STEEL, .37, segments=2)
    cut(clamp, cylinder((x, mouth_y, throat_z), 1.56, 6.6, DARK, "z", sides=14))
    box((x, 14.08, z + inward * .52), (5.45, .76, 7.15), STEEL, .35, segments=2)
    screw(x, screw_y, z, 1.94, cross=True)


def tb_cover(w, d):
    shield = material("TB transparent cover", (.64, .69, .73), .15, alpha=.17)
    edge = material("TB cover molded edges", (.52, .62, .67), .23, alpha=.38)
    box((w / 2, 28.7, d / 2), (w + 1.45, 1.45, d - .2), shield, .49, segments=2)
    for z in (1, d - 1):
        box((w / 2, 27.7, z), (w + 1.2, 2.7, 1.6), edge, .46, segments=2)
    for x in (.8, w - .8):
        box((x, 27.3, d / 2), (2.05, 3.9, d - .2), edge, .49, segments=2)
        box((x, 25.6, d / 2), (2.9, 1.5, 8.5), edge, .36, segments=2)


def servo_shell(w, d, housing):
    electrical_base(w, d, 5)
    shell = box((w / 2, 26.9, d / 2), (w, 43.8, d), housing, 1.05)
    for start, count in ((8, 6), (43, 4), (114, 7)):
        for z in range(start, start + count * 5, 5):
            cut(shell, box((w / 2, 27.0, z), (w + 2, 32, 1.8), DARK, .33, segments=1))
            box((w / 2, 27.0, z), (w - 4.4, 31.6, 1.72), DARK, .24, segments=1)
    # The photographed left side has a cream rating label between the vent banks.
    box((0, 27.0, 85.0), (.48, 30, 40), LABEL, .18, segments=1)
    box((-.25, 27.0, 67.1), (.12, 29, 2.4), RED, .07, segments=1)
    for z in range(72, 101, 4):
        box((-.25, 27.0, z), (.13, 23.0, .32), GRAPHITE)
    for x in range(5, 46, 5):
        cut(shell, box((x, 28, .8), (2.0, 28, 3.0), DARK, .3, segments=1))
        box((x, 28, 2.08), (1.8, 27.7, .28), DARK)
    for x in range(4, 38, 3):
        box((x, 49.5, 156.8), (1.12, 3.8, 5.1), STEEL, .22, segments=1)


def servo_socket(panel, x, z, size, opening, rim, mark, surface_y=61.0, mark_x=44.0):
    width, length = size
    open_width, open_length = opening
    shell = box((x, surface_y + .35, z), (width, 2.2, length), rim, .55, segments=2)
    cut(shell, box((x, surface_y + .75, z), (open_width, 3.2, open_length), DARK, .45, segments=2))
    cut(panel, box((x, surface_y, z), (open_width, 3.9, open_length), DARK, .42, segments=2))
    box((x, surface_y - 1.55, z), (open_width - .1, .2, open_length - .12), DARK)
    face_text(mark, mark_x, surface_y + .05, z, 1.48)


def servo(profile, w, d):
    housing = material("L7S slate housing", (.116, .159, .18), .51)
    window = material("L7S unlit display", (.008, .013, .015), .25)
    servo_shell(w, d, housing)
    face = case_from_data(profile, housing)
    cut(face, box((w - 10.5, 60, 21.0), (25, 8.4, 40), DARK))
    panel = box((25, 57.2, 15.8), (48, 8.8, 30.2), BLACK, .84)
    cut(panel, box((25.2, 62.0, 16.5), (34.3, 3.5, 12.6), DARK, .34, segments=2))
    label_plate(25.2, 60.65, 16.5, 34.1, 12.4, window)
    face_text("LS", 7.1, 61.65, 7.0, 3.8)
    face_text("L7S", 42.2, 61.65, 6.6, 2.55)
    face_text("OPEN", 39.5, 61.65, 27.5, 1.39)
    screw(25.0, 62.1, 5.4, 2.2)

    status = box((25, 52.5, 35.7), (48.2, 7.8, 9.6), housing, .45)
    cylinder((8.1, 56.42, 34.6), 1.57, .45, STEEL, bevel=.08, sides=14)
    cylinder((8.1, 56.69, 34.6), 1.19, .46, DARK, bevel=.14, sides=14)
    face_text("CHARGE", 8.0, 56.44, 37.5, 1.46)
    for x in (20.3, 27.4):
        for side in (-1, 1):
            stroke = box((x + side * 1.11, 56.50, 34.95), (.22, .17, 4.5), LABEL)
            stroke.rotation_euler.z = side * .50
        box((x, 56.50, 37.0), (4.1, .17, .22), LABEL)
        face_text("!", x, 56.61, 35.55, 1.78)
    servo_socket(status, 41.7, 36.9, (5.0, 6.5), (2.7, 4.45), STEEL, "USB", 56.4, 46.7)

    # Continuous connector beds surround the separate, data-driven wire cells.
    for z, length in ((78.05, 75.1), (140, 24.0)):
        box((14.35, 50.25, z), (16.2, 5.7, length), BLACK, .57, segments=2)
        for x in (6.65, 21.98):
            box((x, 53.9, z), (.74, 2.2, length - .8), GRAPHITE, .22, segments=1)
        for dz in (-length / 2 + 1.9, length / 2 - 1.9):
            screw(14.35, 53.85, z + dz, .96)
    label_plate(13.9, 53.3, 122.4, 18.6, 7.8, GRAPHITE)

    for z, mark in ((49.5, "CN4"), (62.5, "CN3")):
        servo_socket(face, 33.6, z, (12.4, 11.0), (9.8, 8.3), GRAPHITE, mark)
        for pin in range(8):
            box((29.45 + pin * 1.18, 59.8, z - 2.45), (.33, .24, 2.3), BRASS, .08, segments=1)
        box((33.6, 60.0, z + 3.05), (3.8, .8, 1.74), BLACK, .21, segments=1)
    for z, length, rows, mark in ((90, 39.5, 14, "CN1"), (131, 25.6, 8, "CN2")):
        socket_length = length - 10.3
        servo_socket(face, 33.7, z, (13.25, length), (8.1, socket_length), STEEL, mark)
        for end in (-1, 1):
            screw(33.7, 62.68, z + end * (length / 2 - 2.6), 1.45)
        for pin in range(rows):
            along = z - socket_length / 2 + 1.0 + pin * ((socket_length - 2.5) / (rows - 1))
            for x in (31.9, 35.4):
                cylinder((x, 59.8, along), .29, .43, BRASS, sides=8)
    screw(25.0, 53.05, 154.4, 2.2)

def panel():
    width, depth = DATA["panel_mm"]
    sheet = box((width/2, -1.6, depth/2), (width, 3.2, depth), PLATE, 1.5)
    for x in (12, width - 12):
        for z in (12, depth - 12):
            cut(sheet, cylinder((x, -1.6, z), 4.3, 7.0, DARK, sides=20))
    for index, (x, z) in enumerate(((640, 66), (640, 214))):
        cut(sheet, cylinder((x, -1.6, z), 2.4, 7.0, DARK, sides=20))
        blank = cylinder((x, -1.6, z), 2.43, 3.2, PLATE, sides=20)
        blank.name = f"DrillBlank_{index}"
    for index, frame in enumerate(DATA["frames"]):
        points = frame_drill_points(frame)
        group(f"Frame_{index}", panel_frame, frame, index, points)
        height = 2.6 if frame["type"] == "duct" else 3.6
        mat = IVORY if frame["type"] == "duct" else STEEL
        for hole, (x, z) in enumerate(points):
            key = index * 3 + hole
            cut(sheet, cylinder((x, -1.6, z), 2.2, 7.0, PLATE, sides=16))
            cylinder((x, -1.6, z), 2.22, 3.2, PLATE, sides=16).name = f"SheetBlank_{key}"
            cylinder((x, height / 2, z), 2.22, height, mat, sides=16).name = f"FrameBlank_{key}"
            group(f"FrameBolt_{key}", screw, x, height + 1.25, z, 3.25)
        if frame["type"] == "duct":
            x, z, w, d = (frame[key] for key in ("x", "y", "w", "h"))
            cover = box((x + w / 2, 19.8, z + d / 2), (w, 2.2, d), IVORY, .7)
            cover.name = f"Cover_{index}"
    for side in range(2):
        for row, frame in enumerate(DATA["frames"][2:6]):
            group(f"Junction_{row * 2 + side}", junction_wall, side, frame)

def frame_drill_points(frame):
    x, z, w, d = (frame[key] for key in ("x", "y", "w", "h"))
    if w > d:
        return [(x + offset, z + d / 2) for offset in (30, w / 2, w - 30)]
    return [(x + w / 2, z + offset) for offset in (30, d / 2, d - 30)]

def junction_wall(side, frame):
    x, z, w, d = (DATA["frames"][side][key] for key in ("x", "y", "w", "h"))
    inner = x + (w - 2 if side == 0 else 2)
    for offset in range(6, int(d) - 4, 14):
        if frame["y"] <= z + offset < frame["y"] + frame["h"]:
            box((inner, 10, z + offset), (3, 17.4, 8.4), IVORY, .42, segments=1)

def panel_frame(frame, index, points):
    x, z, w, d = (frame[key] for key in ("x", "y", "w", "h"))
    cx, cz = x + w / 2, z + d / 2
    if frame["type"] == "duct":
        base = box((cx, 1.3, cz), (w, 2.6, d), IVORY, .42)
        for offset in range(6, int(max(w, d)) - 4, 14):
            for side in (0, 1):
                if index < 2 and side != index and any(
                        other["y"] <= z + offset < other["y"] + other["h"] for other in DATA["frames"][2:6]):
                    continue
                at = (x + offset, 10, z + 2 + side*(d-4)) if w > d else (x + 2 + side*(w-4), 10, z + offset)
                box(at, (8.4, 17.4, 3) if w > d else (3, 17.4, 8.4), IVORY, .42, segments=1)
    else:
        base = box((cx, 1.8, cz), (w, 3.6, d), STEEL, .42)
        for side in (4, d - 4):
            box((cx, 4.7, z + side), (w, 4.0, 5), STEEL, .60)
        for offset in range(16, int(w)-8, 28):
            if all(abs(x + offset - px) > 9 for px, _ in points):
                box((x+offset, 3.65, cz), (13, .15, 4.3), GRAPHITE, .07)
    for x, z in points:
        cut(base, cylinder((x, 1.6, z), 2.2, 7.0, base.data.materials[0], sides=16))

def power_cord():
    rubber = material("Cable rubber", (.016, .022, .022), .68)
    tape = material("Cable wrap", (.079, .074, .055), .7)
    points = [(95, 12, 16), (47, 12, 18), (-12, 11, 54), (-101, 10, 45),
              (-118, 10, -15), (-71, 9, -52), (15, 8, -42), (43, 8, 1),
              (-9, 7, 40), (-84, 7, 37), (-104, 7, -13), (-66, 6, -39),
              (-18, 6, -30), (28, 6, -61), (54, 5, -69)]
    cable("Folded cable", points, 6.5, rubber)
    box((-98, 9, 29), (20, 12, 9), tape, 1.0)
    group("CordPlug", cord_plug, rubber)
    for z, mat in ((-82, COPPER), (-69, BLUE), (-56, GREEN)):
        cable("Insulated branch", [(52, 5, -69), (71, 4.5, z), (96, 3.5, z)], 2.3, mat)
        cylinder((98.5, 3.5, z), 1.1, 5, BRASS, "x", .12, sides=12)

def cord_plug(rubber):
    box((101, 15, 16), (45, 26, 32), rubber, 4)
    for z in (8, 24):
        cylinder((123, 11, z), 2.15, 17, STEEL, "x", .25, sides=16)

BUILD = {"mcb": mcb, "fuse": fuse, "smps": smps, "plc": plc, "pos": pos,
         "relay": relay, "timer": timer, "xtb40": xtb, "xtb50": xtb50, "tb": tb, "servo": servo}

only = set(sys.argv[sys.argv.index("--") + 1:]) if "--" in sys.argv else set()
if only - (set(BUILD) | {"panel", "power_cord"}):
    raise ValueError("Unknown catalog model in Blender arguments")
clear()
for key, definition in DATA["types"].items():
    if only and key not in only:
        continue
    BUILD[key](definition, *definition["outline_mm"])
    for port in ([] if key in {"fuse", "relay", "timer", "xtb40", "xtb50", "tb"} else definition["ports"]):
        if port["tool"] == "lever":
            lever_cell(port)
        else:
            screw_cell(port, definition["cell_mm"], IVORY if key == "mcb" else None)
    export(key)
if not only or "panel" in only:
    panel()
    export("panel")
if not only or "power_cord" in only:
    power_cord()
    export("power_cord")
