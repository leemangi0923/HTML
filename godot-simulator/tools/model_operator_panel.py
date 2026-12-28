"""Build the installed operator panel from the web drawing and photo records.

All dimensions are in mm. Drawing X goes right, Y goes down, and depth
is positive in front of the plate. The GLB origin is the plate center.
"""
import math
import sys
from pathlib import Path

import bmesh
import bpy

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from model_geometry import box, cut, cylinder, group, material, xyz

WIDTH, HEIGHT = 375, 270
CUT = (32.5, 20.75, 228.5, 158.5)
FIXINGS = ((12.5, 50), (12.5, 150), (281, 50), (281, 150))
CONTROLS = (
    ("h1", 40, 230, "lamp", "white", "WL1"),
    ("h2", 100, 230, "lamp", "white", "WL2"),
    ("h3", 160, 230, "lamp", "red", "RL"),
    ("h4", 220, 230, "lamp", "green", "GL"),
    ("h5", 280, 230, "lamp", "amber", "YL"),
    ("h6", 344.25, 230, "emergency", "red", "EMS"),
    ("v1", 344.25, 30, "push", "green", "PB1"),
    ("v2", 344.25, 80, "push", "red", "PB0"),
    ("v3", 344.25, 130, "selector", "black", "SS"),
    ("v4", 344.25, 180, "buzzer", "cream", "BZ"),
)
CX, CY = CUT[0] + CUT[2] / 2, CUT[1] + CUT[3] / 2


def position(x, y, depth):
    return (x - WIDTH / 2, HEIGHT / 2 - y, depth)


def block(x, y, depth, w, h, t, mat, edge=0):
    return box(position(x, y, depth), (w, h, t), mat, edge, segments=2)


def round_piece(x, y, depth, radius, thickness, mat, edge=0, axis="z"):
    return cylinder(position(x, y, depth), radius, thickness, mat, axis, edge,
                    sides=24, segments=2)


def section_mesh(x, y, profile, mat, hollow=False, knurl=False):
    steps = 72 if knurl else 32
    vertices = []
    for depth, radius in profile:
        for step in range(steps):
            angle = math.tau * step / steps
            r = radius - (.42 if knurl and step % 3 == 0 and radius > 15 else 0)
            vertices.append(xyz(*position(x + r * math.cos(angle),
                                          y + r * math.sin(angle), depth)))
    faces = []
    for level in range(len(profile) if hollow else len(profile) - 1):
        start = level * steps
        end = (level + 1) % len(profile) * steps
        for step in range(steps):
            n = (step + 1) % steps
            faces.append((start + step, start + n, end + n, end + step))
    if not hollow:
        faces.extend((tuple(range(steps)), tuple(range(len(vertices) - steps, len(vertices)))))
    geo = bpy.data.meshes.new("Turned section")
    geo.from_pydata(vertices, [], faces)
    geo.update()
    bm = bmesh.new()
    bm.from_mesh(geo)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(geo)
    bm.free()
    for face in geo.polygons:
        face.use_smooth = not knurl and len(face.vertices) == 4
    obj = bpy.data.objects.new("Turned section", geo)
    bpy.context.collection.objects.link(obj)
    geo.materials.append(mat)
    return obj


def text(x, y, depth, value, size, mat, back=False):
    data = bpy.data.curves.new(value, "FONT")
    data.body = value
    data.size = size / 1000
    data.align_x = "CENTER"
    data.align_y = "CENTER"
    obj = bpy.data.objects.new(value, data)
    bpy.context.collection.objects.link(obj)
    obj.location = xyz(*position(x, y, depth))
    obj.rotation_euler = (math.pi / 2, 0, math.pi if back else 0)
    data.materials.append(mat)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.convert(target="MESH")


def sheet(m):
    plate = block(WIDTH / 2, HEIGHT / 2, -1.6, WIDTH, HEIGHT, 3.2, m["plate"], .75)
    cut(plate, block(CX, CY, -1.6, *CUT[2:], 9, m["black"]))
    for x, y in FIXINGS:
        cut(plate, cylinder(position(x, y, -1.6), 3.5, 9, m["black"], "z", sides=24))
    for _, x, y, *_ in CONTROLS:
        cut(plate, cylinder(position(x, y, -1.6), 12.5, 9, m["black"], "z", sides=48))


def screw(x, y, depth, m, radius=2.3):
    head = round_piece(x, y, depth, radius, 1.1, m["steel"], .12)
    cut(head, block(x, y, depth - .53, radius * 2.15, .55, .65, m["black"]))


def port_frame(x, y, depth, w, t, m, edge=1):
    # The connector mouth points down toward the plate's lower edge.
    body = block(x, y, depth, w, 6, t, m["steel"], edge)
    cut(body, block(x, y + 1.7, depth, w - 2.3, 7, t - 2.3, m["black"], .4))
    block(x, y - 1.78, depth, w - 2.4, .5, t - 2.4, m["black"], .15)


def touch_panel(m):
    block(CX, CY, 4.2, 244.5, 174.5, 8.4, m["black"], 3.1)
    block(CX, CY - 1, 8.5, 216, 145, 1.2, m["glass"], .8)
    text(CX, 181, 8.52, "LS ELECTRIC", 3.8, m["paper"])
    block(CX, CY, -3.7, 235, 165, 2, m["case"], 1)
    for x in (CX - 111, CX + 111):
        for y in (24, 175):
            screw(x, y, -5, m, 2.1)

    lower = block(CX, 98, -16, 223, 143, 22, m["case"], 2.1)
    roof = block(CX, 83, -32, 217, 119, 21, m["case"], 2.3)
    # Left-looking-from-behind vent slots, battened by two molded bridges.
    for i in range(8):
        for y, length in ((47, 28), (79, 26), (113, 32)):
            cut(roof, block(237 - i * 7, y, -43.0, 3.25, length, 7.5, m["black"], .8))
    block(212.5, 80, -39.1, 60, 104, .8, m["dark"], .35)
    for i in range(13):
        block(173 - i * 3.1, 42, -44, 1.15, 24, 3.4, m["case"], .27)
    for i in range(9):
        block(125 - i * 3.2, 81, -44, 1.15, 103, 3.4, m["case"], .27)
    cut(roof, block(148, 99, -43, 47, 63, 9, m["black"], 1.9))
    block(148, 100, -39.8, 41, 54, 2.0, m["case"], 1.2)
    block(148, 72.5, -41, 14, 4.6, 3, m["dark"], .7)
    text(148, 100, -40.85, "Battery", 3, m["paper"], back=True)

    cut(roof, block(66, 101, -41.7, 43, 53, 14, m["black"], 2))
    block(66, 103, -35.8, 33, 40, 2.6, m["dark"], .8)
    text(66, 103, -37.15, "CF card", 3.3, m["paper"], back=True)
    block(66, 44, -42.7, 45, 24, .6, m["paper"], .28)
    text(66, 39, -43.03, "iXP2-0800D", 4.1, m["ink"], back=True)
    text(66, 48, -43.03, "LS ELECTRIC  DC 24V", 2.7, m["ink"], back=True)

    cut(lower, block(203, 155, -23, 88, 26, 11, m["dark"], 1.2))
    for i, x in enumerate((241, 233.5, 226, 213, 206.4, 199.8, 193.2, 186.6, 180)):
        block(x, 156, -22, 6.0, 12, 7.4, m["terminal"], .5)
        screw(x, 155, -26.2, m, 1.8)
        block(x, 160, -26.0, 3.0, 2.9, .5, m["dark"], .27)
        if i < 3:
            text(x, 166, -23.55, ("+", "-", "FG")[i], 2.5, m["paper"], back=True)
    for x, w, t, name in ((151, 23, 13, "RS-232C"), (124, 17, 13, "LAN0"),
                          (101, 17, 13, "LAN1"), (79, 13, 7, "USB"), (60, 13, 7, "HDMI")):
        port_frame(x, 171, -15, w, t, m)
        text(x, 162, -27.1, name, 2.9, m["paper"], back=True)
    port_frame(79, 171, -23, 13, 6.7, m)
    audio = round_piece(45, 171, -16, 4.6, 6, m["steel"], .55, axis="y")
    cut(audio, round_piece(45, 173, -16, 2.9, 6, m["black"], axis="y"))


def control(x, y, kind, color, m):
    block(x, y, -9, 27, 27, 10, m["black"], 1.5)
    round_piece(x, y, 0, 12.2, 13, m["black"], .6)
    section_mesh(x, y, [(3, 12.8), (4.5, 14.9), (8.8, 14.8), (9.1, 12.1)],
                 m["black"])
    if kind == "lamp":
        section_mesh(x, y, [(8.75, 12.5), (11.5, 12.6), (14, 11.8),
                            (16.2, 10), (17.4, 7.4), (18, 2.5)], m[color])
    elif kind == "push":
        round_piece(x, y, 10.7, 11.8, 4.5, m[color], 1.2)
    elif kind == "selector":
        round_piece(x, y, 9.4, 11.8, 2.4, m["black"], .8)
        block(x, y, 14, 6.8, 21, 9, m["black"], 1.9)
        block(x, y - 4.5, 18.62, 1.05, 8, .22, m["paper"], .1)
    elif kind == "buzzer":
        cap = block(x, y, 10.3, 21.6, 21.6, 3.2, m[color], 1.7)
        for i in range(8):
            a = i * math.tau / 8
            cut(cap, round_piece(x + 7.8 * math.cos(a), y + 7.8 * math.sin(a),
                                  11, 1.1, 4.5, m["dark"]))
        round_piece(x, y, 10.8, 3.0, 2.8, m["cream"], .8)
    else:
        round_piece(x, y, 11.2, 8.8, 6, m["cream"], 1.0)

    colors = ("black",) if kind in {"lamp", "buzzer"} else ("contact red", "contact blue")
    for i, base_color in enumerate(colors):
        bx = x if len(colors) == 1 else x - 6.75 + i * 13.5
        block(bx, y, -20.0, 12.7 if len(colors) == 2 else 24, 23.5, 12.5, m[base_color], .85)
        for by in (y - 6.5, y + 6.5):
            block(bx, by, -26.2, 8.3, 6.6, 2.4, m["dark"], .57)
            screw(bx, by, -27.5, m, 1.85)


def ring(x, y, m):
    section_mesh(x, y, [(4.2, 12.9), (4.2, 14.85), (4.75, 15.7), (8.45, 15.7),
                        (9.05, 14.95), (9.05, 12.9)], m["steel"], hollow=True, knurl=True)


def emergency_cap(x, y, m):
    section_mesh(x, y, [(13.2, 9.5), (15, 12.2), (17, 17.2), (20.8, 19.7),
                        (23.4, 18.5), (24.2, 14.7), (24.5, 2.8)], m["red"])


def labels(m):
    for _, x, y, _, _, symbol in CONTROLS:
        block(x, y + 19, .16, 23, 6.4, .31, m["paper"], .25)
        text(x, y + 19, .34, symbol, 4.15, m["ink"])
    block(CX, 198, .16, 29, 7.5, .31, m["paper"], .25)
    text(CX, 198, .34, "HMI", 4.8, m["ink"])


def main():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    m = {name: material(name, color, roughness, metal) for name, color, roughness, metal in (
        ("plate", (.53, .56, .58), .5, .36),
        ("steel", (.75, .77, .78), .35, .57),
        ("black", (.017, .021, .023), .42, 0),
        ("dark", (.007, .009, .011), .68, 0),
        ("glass", (.016, .023, .031), .23, .12),
        ("case", (.105, .12, .122), .56, 0),
        ("paper", (.81, .81, .74), .71, 0),
        ("ink", (.015, .02, .02), .81, 0),
        ("white", (.84, .85, .80), .22, 0),
        ("red", (.67, .026, .032), .26, 0),
        ("green", (.031, .40, .096), .27, 0),
        ("amber", (.88, .45, .014), .24, 0),
        ("cream", (.69, .67, .53), .46, 0),
        ("terminal", (.12, .36, .102), .5, 0),
        ("contact red", (.39, .043, .044), .52, 0),
        ("contact blue", (.043, .18, .38), .52, 0),
    )}
    group("Sheet", sheet, m)
    group("TouchPanel", touch_panel, m)
    group("Labels", labels, m)
    for hole, x, y, kind, color, _ in CONTROLS:
        group("Body_" + hole, control, x, y, kind, color, m)
        group("Ring_" + hole, ring, x, y, m)
        if kind == "emergency":
            group("EmergencyCap", emergency_cap, x, y, m)
    bpy.ops.export_scene.gltf(filepath=str(HERE.parent / "assets/operator_panel.glb"),
                             export_format="GLB")


if __name__ == "__main__":
    main()
