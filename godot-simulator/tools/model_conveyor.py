"""Model the conveyor from the web task layout, in millimeters."""
import math
import sys
from pathlib import Path

import bmesh
import bpy

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from model_geometry import box, cable, cut, cylinder, group, material, xyz

# The 500 mm belt runs along X, and the motor and sensors are on its -Z side.
BELT_LENGTH = 500
BELT_WIDTH = 50
ROLLER_HEIGHT = 36
ROLLER_RADIUS = 15
ROLLER_X = BELT_LENGTH / 2 - ROLLER_RADIUS
SENSOR_X = (-BELT_LENGTH / 2 + 160, -BELT_LENGTH / 2 + 340)


def frame(m):
    for side in (-1, 1):
        z = side * 31.5
        box((0, 33, z), (518, 24, 7), m["aluminum"], .9, segments=2)
        for y in (24, 42):
            box((0, y, z + side * 3), (504, 4, 2), m["aluminum"], .55)
        box((0, 33, z + side * 3.57), (506, 2.2, .16), m["shadow"])
        for x in (-242, -193, 193, 242):
            cylinder((x, 33, z + side * 4.15), 2.5, 1.8, m["fastener"], "z", sides=8)

    box((0, 45, 0), (468, 3.2, 54), m["aluminum"], .75)
    for x in (-193, 193):
        box((x, 18.8, 0), (27, 8.4, 71), m["aluminum"], 1.1, segments=2)
        for z in (-27, 27):
            box((x, 9.5, z), (19, 11, 16), m["aluminum"], 1)
            box((x, 2, z), (24, 4, 18), m["rubber"], 1, segments=2)
    for x in (-249.5, 249.5):
        for z in (-30.4, 30.4):
            box((x, 33, z), (17.5, 23, 7.6), m["gray"], 1.3, segments=2)


def belt(m):
    vertices = []
    segments = 20
    for radius in (ROLLER_RADIUS, ROLLER_RADIUS - 1.7):
        for z in (-BELT_WIDTH / 2, BELT_WIDTH / 2):
            for side in (1, -1):
                for step in range(segments + 1):
                    angle = math.pi * (step / segments - .5)
                    x = side * (ROLLER_X + radius * math.cos(angle))
                    y = ROLLER_HEIGHT + side * radius * math.sin(angle)
                    vertices.append(xyz(x, y, z))
    stride = 2 * (segments + 1)
    faces = []
    for i in range(stride):
        n = (i + 1) % stride
        faces.extend(((i, n, stride + n, stride + i),
                      (2 * stride + i, 3 * stride + i, 3 * stride + n, 2 * stride + n),
                      (i, 2 * stride + i, 2 * stride + n, n),
                      (stride + i, stride + n, 3 * stride + n, 3 * stride + i)))
    geo = bpy.data.meshes.new("Continuous belt")
    geo.from_pydata(vertices, [], faces)
    geo.update()
    normals = bmesh.new()
    normals.from_mesh(geo)
    bmesh.ops.recalc_face_normals(normals, faces=list(normals.faces))
    normals.to_mesh(geo)
    normals.free()
    for index, face in enumerate(geo.polygons):
        face.use_smooth = index % 4 in (0, 1)
    obj = bpy.data.objects.new("Continuous belt", geo)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(m["belt"])
    box((-143, 51.02, 0), (.62, .07, 47.8), m["seam"], .025, segments=1)


def roller(x, m):
    drum = cylinder((x, ROLLER_HEIGHT, 0), 12.9, 55, m["aluminum"], "z", .65, sides=28)
    for side in (-1, 1):
        cylinder((x, ROLLER_HEIGHT, side * 28.5), 7, 3, m["gray"], "z", .42, sides=16)
    cylinder((x, ROLLER_HEIGHT, 0), 3.7, 82, m["fastener"], "z", .44, sides=16)
    # Use the drum centre as the roller pivot.
    drum.name = "A_Drum"


def motor(m):
    x = -ROLLER_X
    box((x, 36, -50), (49, 47, 29), m["gray"], 2.3)
    box((x, 34.5, -38.5), (53, 49, 4.5), m["aluminum"], 1.2)
    for dx in (-19, 19):
        for y in (18, 53):
            cylinder((x + dx, y, -65.2), 2.65, 2.5, m["fastener"], "z", sides=8)
    cylinder((x, 36, -84.5), 21.8, 41, m["motor"], "z", 1.8, sides=32)
    for z in (-68, -101):
        cylinder((x, 36, z), 23.4, 4.2, m["motor"], "z", .85, sides=28)
    cylinder((x, 36, -108.0), 19, 8, m["motor"], "z", 2, sides=28)
    for i in range(12):
        angle = math.tau * i / 12
        fin = box((x + 22.1 * math.sin(angle), 36 + 22.1 * math.cos(angle), -84.5),
                  (2.1, 3.1, 27), m["motor"], .35, segments=1)
        fin.rotation_euler.y = angle
    box((x + 4, 56, -86), (20, 4, 24), m["plate"], 1.15)
    box((x + 4, 57.9, -86), (15, .24, 19), m["label"], .38)
    cylinder((x, 36, -113), 7.8, 7, m["rubber"], "z", 1, sides=16)


def top_text(name, x, y, z, content, size, mat):
    data = bpy.data.curves.new(name, "FONT")
    data.body = content
    data.align_x = "CENTER"
    data.align_y = "CENTER"
    data.size = size / 1000
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    obj.location = xyz(x, y, z)
    data.materials.append(mat)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.convert(target="MESH")


def sensor(x, identifier, m):
    # The lens faces across the belt at the nominal 160/340 mm positions.
    box((x, 44, -40), (30, 7, 17), m["aluminum"], .9)
    box((x, 50, -53), (30, 3.2, 34), m["aluminum"], .9)
    for dx in (-12, 12):
        cylinder((x + dx, 52.2, -54), 2.0, 1.6, m["fastener"], sides=10)
    housing = box((x, 64, -60), (20, 24, 32), m["black"], 1.25)
    cut(housing, box((x, 63.5, -44.7), (15, 10, 3.5), m["shadow"], 1))
    box((x, 63.5, -45.8), (14.1, 9.15, .75), m["lens"], .9)
    for dx in (-3.2, 3.2):
        cylinder((x + dx, 63.5, -45.21), 2.7, .85, m["optic"], "z", .4, sides=20)
    cylinder((x + 6, 76.15, -67), 1.45, 1.3, m["indicator"], bevel=.25, sides=14)
    box((x, 76.12, -58), (15, .27, 15), m["label"], .6)
    top_text("Manufacturer", x, 76.3, -61, "Autonics", 2.2, m["black"])
    top_text("Sensor series", x, 76.3, -57, "BRP100", 2.4, m["black"])
    box((x, 77.2, -53.3), (9, 1.2, .8), m["label"], .2)
    top_text("Sensor ID", x, 76.3, -52.3, identifier, 3.4, m["black"])
    cylinder((x, 63, -79), 3.1, 7, m["rubber"], "z", .6, sides=14)


def harness(m):
    left, right = SENSOR_X
    cable("S1 cable", [(left, 63, -81), (left - 3, 59, -88),
          (left - 15, 42, -94), (-140, 29, -94), (-184, 15, -96)], 3.1, m["rubber"])
    cable("S2 cable", [(right, 63, -81), (right - 5, 51, -93),
          (right - 19, 30, -95), (0, 25, -93), (-119, 23, -98),
          (-185, 15, -99)], 3.1, m["rubber"])
    cable("Sensor sleeve", [(-182, 15, -97.5), (-192, 12, -104),
          (-181, 7.5, -114), (-143, 4.5, -119)], 5.1, m["rubber"])
    cable("Motor lead", [(-ROLLER_X, 36, -114), (-ROLLER_X, 31, -120),
          (-228, 18, -125), (-210, 6.5, -122), (-165, 4.5, -119)], 4.5, m["rubber"])
    for x in (SENSOR_X[0] - 22, SENSOR_X[1] - 22):
        box((x, 25.6, -65), (5.5, 5.4, 63), m["gray"], .8)
        box((x, 27, -93.5), (8, 8, 10), m["rubber"], 1.05)


def main():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    m = {name: material(name, color, roughness, metal) for name, color, roughness, metal in (
        ("aluminum", (.56, .58, .60), .45, .55),
        ("gray", (.24, .27, .30), .48, .40),
        ("fastener", (.68, .69, .70), .34, .70),
        ("shadow", (.024, .028, .030), .67, 0),
        ("rubber", (.022, .026, .024), .76, 0),
        ("motor", (.068, .075, .079), .43, .19),
        ("plate", (.19, .22, .23), .46, .29),
        ("label", (.73, .75, .73), .75, .02),
        ("black", (.025, .028, .030), .55, 0),
        ("belt", (.018, .151, .043), .71, 0),
        ("seam", (.012, .115, .032), .76, 0),
        ("lens", (.24, .013, .019), .27, .05),
        ("optic", (.38, .032, .025), .23, .08),
        ("indicator", (.25, .113, .014), .36, 0),
    )}
    group("Frame", frame, m)
    group("Belt", belt, m)
    group("DriveRoller", roller, -ROLLER_X, m)
    group("IdlerRoller", roller, ROLLER_X, m)
    group("Gearmotor", motor, m)
    for x, identifier in zip(SENSOR_X, ("S1", "S2")):
        group(identifier, sensor, x, identifier, m)
    group("Harness", harness, m)
    bpy.ops.export_scene.gltf(filepath=str(HERE.parent / "assets/conveyor.glb"),
                             export_format="GLB")


if __name__ == "__main__":
    main()
