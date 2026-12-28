"""Build the controller in its installed orientation: factory base up, +Z facing the room."""
import math
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(Path(__file__).resolve().parent))
from model_geometry import box, cable, cylinder, cut, material, xyz


def rounded_rect(width, depth, radius):
    points = []
    for corner, (x, z) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))):
        for step in range(9):
            angle = (corner + step / 8) * math.pi / 2
            points.append((x * (width / 2 - radius) + radius * math.cos(angle),
                           z * (depth / 2 - radius) + radius * math.sin(angle)))
    return points


def mesh(name, vertices, faces, mat):
    geometry = bpy.data.meshes.new(name)
    geometry.from_pydata([xyz(*point) for point in vertices], [], faces)
    geometry.update()
    normals = bmesh.new()
    normals.from_mesh(geometry)
    bmesh.ops.recalc_face_normals(normals, faces=list(normals.faces))
    normals.to_mesh(geometry)
    normals.free()
    obj = bpy.data.objects.new(name, geometry)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    return obj


def loft(name, sections, mat, hollow=False):
    """Sections are height, width, depth and corner radius."""
    vertices = [(x, y, z) for y, w, d, r in sections for x, z in rounded_rect(w, d, r)]
    rows = len(sections)
    count = len(vertices) // rows
    faces = []
    for row in range(rows if hollow else rows - 1):
        start, end = row * count, ((row + 1) % rows) * count
        for i in range(count):
            j = (i + 1) % count
            faces.append((start + i, start + j, end + j, end + i))
    if not hollow:
        faces.extend((tuple(range(count)), tuple(range((rows - 1) * count, rows * count))))
    obj = mesh(name, vertices, faces, mat)
    for face in obj.data.polygons:
        # Keep long flats and end edges crisp. Smooth the corner strips only.
        if len(face.vertices) == 4:
            face.use_smooth = True
    return obj


def weight_normals(obj):
    bpy.context.view_layer.objects.active = obj
    normal = obj.modifiers.new("Weighted shell normals", "WEIGHTED_NORMAL")
    normal.keep_sharp = True
    bpy.ops.object.modifier_apply(modifier=normal.name)


def packed_texture(name, pixels, *, normal=False):
    height, width = pixels.shape[:2]
    image = bpy.data.images.new(name, width=width, height=height, alpha=False)
    if normal:
        image.colorspace_settings.name = "Non-Color"
    image.pixels.foreach_set(pixels.ravel())
    image.pack()
    return image


def perforation_textures():
    """Bake small vent dimples and the edge seam at the scale of the cover."""
    width, height = 768, 1024
    x, y = np.meshgrid((np.arange(width) + .5) / width * 244 - 122,
                       (np.arange(height) + .5) / height * 340)
    pitch = 3.15
    row = np.floor(y / (pitch * .866))
    dx = (x + (row % 2) * pitch / 2) % pitch - pitch / 2
    dy = y % (pitch * .866) - pitch * .866 / 2
    radius = np.hypot(dx, dy)
    field = (np.abs(x) < 99) & (y > 7) & (y < 333)
    field &= (np.abs(x) > 73) | (y < 16) | (y > 54)
    field &= ((x - 55) ** 2 + (y - 74) ** 2 > 14 ** 2)
    seam = np.exp(-((np.abs(x) - 103) / .55) ** 2) * (y > 55) * (y < 333)
    rim = np.clip((1.29 - radius) * 4.4, 0, 1) * field
    hole = np.clip((.96 - radius) * 5.0, 0, 1) * field
    brushing = np.cos(y * math.pi * 2.3) * .006
    gray = .70 + brushing + rim * (.078 - dy * .12) - hole * .51 - .09 * seam
    coat = np.ones((height, width, 4), dtype=np.float32)
    coat[:, :, :3] = gray[:, :, None] * np.array([.986, 1.0, 1.007])

    depth = rim * .10 - hole * .36 - seam * .14
    slope_y, slope_x = np.gradient(depth, 340 / height, 244 / width)
    length = np.sqrt(1 + slope_x ** 2 + slope_y ** 2)
    relief = np.ones_like(coat)
    relief[:, :, :3] = .5 + .5 * np.stack((-slope_x, -slope_y, np.ones_like(depth)), axis=-1) / length[:, :, None]
    return (packed_texture("Staggered silver grille", coat),
            packed_texture("Vent dimples and cover seam", relief, normal=True))


def silver_case(silver, grille, black):
    body = loft("Rounded silver housing", [
        (8, 219, 384, 23), (14, 236, 397, 27), (29, 244, 405, 30),
        (342, 244, 405, 31), (350, 240, 401, 30),
    ], silver)
    cut(body, box((0, 177, 0), (234, 318, 393), black, 13))
    for sign in (-1, 1):
        cut(body, box((0, 42, sign * 199), (136, 27, 47), black, 13))
    cut(body, box((128, 182, 0), (57, 296, 336), black, 9))
    body.data.materials.append(grille)
    uv = body.data.uv_layers[0] if body.data.uv_layers else body.data.uv_layers.new()
    uv.name = "Grille projection"
    uv.active_render = True
    for face in body.data.polygons:
        # Keep the exposed walls of the handle recesses bare metal.
        if abs(face.normal.y) > .80 and abs(face.center.y) > .193:
            sign = 1 if face.normal.y < 0 else -1
            face.material_index = 1
            for index in face.loop_indices:
                point = body.data.vertices[body.data.loops[index].vertex_index].co
                uv.data[index].uv = (sign * point.x / .244 + .5, (point.z - .008) / .340)
    weight_normals(body)
    chassis = box((0, 174, 0), (204, 310, 359), black, 12)
    # Leave a full-width cavity behind the right opening. The opposite silver shell is solid.
    cut(chassis, box((11, 181, 0), (236, 287, 324), black, 7))
    for x in (-83, 83):
        box((x, 4, 0), (31, 8, 338), black, 3)


def inverted_base_stand(black, metal):
    rim = loft("Inverted base stand", [
        (350, 244, 405, 31), (356, 253, 410, 33), (376, 257, 413, 35),
        (439, 267, 428, 38), (493, 293, 455, 41), (514, 305, 467, 43),
        (518, 300, 462, 42), (518, 271, 430, 34), (510, 266, 425, 32),
        (439, 252, 412, 32), (371, 242, 397, 29), (350, 228, 388, 28),
    ], black, hollow=True)
    for sign in (-1, 1):
        cut(rim, box((0, 414, sign * 213), (186, 64, 80), black, 16))
        cut(rim, box((sign * 137, 424, 0), (76, 80, 339), black, 20))
    weight_normals(rim)
    box((0, 354, 0), (234, 11, 392), black, 4)
    for x in (-111, 111):
        box((x, 365, 0), (10, 12, 334), black, 2)
        for z in (-138, 136):
            slotted_screw(x, 372, z, 3.2, metal, black)
            slotted_screw(x * 1.26, 518, z * 1.29, 3.6, metal, black)


def slotted_screw(x, y, z, radius, head, slot, axis="y"):
    cylinder((x, y, z), radius, 1.4, head, axis, sides=10)
    if axis == "x":
        box((x + .75, y, z), (.1, radius * .29, radius * 1.35), slot)
    else:
        box((x, y + .75, z), (radius * 1.35, .1, radius * .29), slot)


def cable_flag(x, yellow):
    mesh("Folded yellow cable marker", [
        (x - 12, 401, -147), (x + 11, 401, -147),
        (x - 11, 399, -157), (x + 11, 397, -157),
        (x - 12, 389, -167), (x + 12, 384, -172),
        (x - 15, 389, -182), (x + 11, 384, -186),
    ], [(0, 1, 3, 2), (2, 3, 5, 4), (4, 5, 7, 6)], yellow)


def top_assembly(black, metal, plug, rubber, label, yellow):
    box((0, 386, 10), (206, 57, 117), black, 4)
    box((7, 415, 12), (41, .7, 67), label, .6)
    mesh("Warning triangle", [(-7, 415.5, 0), (19, 415.5, 0), (6, 415.5, -24)],
         [(0, 1, 2)], yellow)
    box((6, 415.7, -10), (1.8, .35, 7), black)
    box((6, 415.7, -4), (1.8, .35, 1.8), black)
    for z, width in ((8, 24), (13, 25), (18, 21), (26, 18)):
        box((6, 415.7, z), (width, .2, .55), black)
    for x in (-43, 52):
        box((x, 366, -96), (60, 10, 56), metal, 2)
        box((x, 380, -116), (49, 43, 41), plug, 3)
        box((x, 401, -99), (39, 4, 23), metal, 1.3)
        for offset in (-15, 15):
            slotted_screw(x + offset, 403, -93, 2, metal, black)
        cylinder((x, 390, -149), 11.5, 14, rubber, "z", sides=16)
        for z in (-148, -153, -158):
            cylinder((x, 390, z), 12, 1.4, rubber, "z", sides=14)
        cable_flag(x, yellow)
    cable("Top inner metal handle", [(-56, 394, -117), (-57, 413, -124),
          (-43, 423, -140), (49, 423, -140), (65, 413, -124), (64, 394, -117)], 8, metal)
    box((-52, 373, 125), (33, 43, 38), rubber, 4)
    cable("Front lead", [(-52, 394, 125), (-60, 433, 148), (-84, 426, 197),
          (-121, 363, 229), (-137, 294, 220), (-144, 198, 214), (-152, 22, 168)], 10, rubber)
    for x, sign in ((-43, -1), (52, 1)):
        cable("Rear connector lead", [(x, 390, -156), (x + 10 * sign, 403, -210),
              (x + 63 * sign, 339, -245), (x + 86 * sign, 178, -248),
              (x + 48 * sign, 37, -222), (x + 17 * sign, 10, -216)], 13, rubber)


def side_terminal_row(black, metal, green, label):
    box((115, 279, -24), (10, 38, 246), black, 2)
    for z in range(-136, 93, 21):
        box((124, 285, z), (14, 26, 16), green, 1, segments=1)
        box((131.6, 286, z + 5.3), (.9, 20, 2), label)
        # The wire entry faces down into the bay; the clamp screw faces the observer.
        box((124, 272, z), (9, .8, 9), black)
        box((125, 272, z - 1), (4, .9, 5), metal)
        slotted_screw(131, 282, z - 1.5, 2.45, metal, black, "x")


def lower_service_ports(black, metal, plug, label):
    box((115, 111, -22), (9, 34, 251), black, 1.3)
    for z in (-125, -83, -38, 8, 56):
        box((121, 106, z), (14, 18, 24), plug, 1, segments=1)
        box((128.3, 106, z), (1.4, 12, 16), black)
        box((129.1, 109.5, z), (.5, 2, 10), metal)
    for z in (-83, -38, 8):
        box((132, 106, z), (10, 11, 13), label, 1, segments=1)
    box((132, 106, 56), (10, 11, 13), plug, 1, segments=1)


def service_leads(rubber, blue, braiding):
    for z, offset in ((-83, -21), (-38, -12)):
        cable("Blue service lead", [(-77, 103, z), (-62, 88, z + 2),
              (-39, 63, z + offset), (-15, 49, z + offset - 5)], 3.4, blue)
    cable("Service plug lead", [(-77, 104, 8), (-57, 87, 20), (-16, 64, 38),
          (45, 61, 51), (113, 65, 78), (145, 51, 102), (146, 13, 129)], 8, rubber)
    cable("Service braided loop", [(-77, 106, 56), (-62, 92, 80), (-16, 76, 103),
          (51, 73, 117), (117, 78, 131), (145, 100, 155), (155, 130, 143),
          (155, 127, 111), (161, 96, 113), (168, 21, 176)], 4.5, braiding)


def service_bay_lining(metal, inside, plug, black):
    box((-113.5, 181, 0), (5, 286, 323), inside, 2, segments=1)
    for z in (-163, 163):
        box((3, 181, z), (226, 285, 4), inside, 1, segments=1)
        box((115, 181, z), (8, 285, 5), metal, 1)
        for y in (49, 312):
            slotted_screw(119, y, z, 2.8, plug, black, "x")
    for y in (37, 326):
        box((3, y, 0), (226, 4, 324), inside, 1, segments=1)
        box((114, y, 0), (7, 5, 328), metal, 1)
        for z in (-136, 139):
            box((0, y + (3 if y == 37 else -3), z), (219, 3, 5), metal, 1, segments=1)


def service_face(black, metal, inside, pcb, green, status, amber, plug, rubber, label, blue, braiding):
    service_bay_lining(metal, inside, plug, black)
    inner_start = set(bpy.context.scene.objects)
    box((105, 182, 0), (12, 285, 324), metal, 3)
    box((112, 183, -24), (3, 249, 265), black, 1.5)
    box((115, 181, -23), (3, 238, 253), pcb, 1)
    side_terminal_row(black, metal, green, label)
    box((124, 199, -22), (13, 89, 221), metal, 2.3, segments=2)
    for y in (157, 241):
        box((119, y, -22), (11, 2, 219), metal, .8)
        for z in (-120, 78):
            slotted_screw(130.5, y + (7 if y == 157 else -7), z, 2.8, plug, black, "x")
    lower_service_ports(black, metal, plug, label)
    for y, z, ink in ((292, -151, status), (267, -151, status), (237, -151, amber),
                      (149, 112, status), (127, 112, status), (92, -137, amber)):
        box((121, y, z), (7, 8, 7), black, .6, segments=1)
        box((125, y, z), (1.2, 4.2, 2.8), ink, .45, segments=1)
    # Move the existing terminal layout to the tray against the far side of the cabinet.
    tray_back_x = -109
    for component in set(bpy.context.scene.objects) - inner_start:
        component.location.x += (tray_back_x - 105) / 1000
    service_leads(rubber, blue, braiding)


def service_cover(silver, metal, black, plug):
    # A removable sheet on the broad +X face. The round lock is near the short rear end
    # in the installed orientation, after the factory enclosure is turned upside down.
    sections = [(118.5, 330, 288, 12), (119.2, 333.4, 293, 11),
                (122.6, 333.4, 293, 11), (123.2, 331.8, 291.4, 11)]
    vertices = [(x, 182 + height, depth) for x, w, h, r in sections
                for depth, height in rounded_rect(w, h, r)]
    count = len(vertices) // len(sections)
    faces = [tuple(range(count)), tuple(range(3 * count, 4 * count))]
    for row in range(len(sections) - 1):
        for i in range(count):
            j = (i + 1) % count
            faces.append((row * count + i, row * count + j,
                          (row + 1) * count + j, (row + 1) * count + i))
    sheet = mesh("Satin keyed access cover", vertices, faces, silver)
    for face in sheet.data.polygons:
        face.use_smooth = len(face.vertices) == 4
    key_y, key_z = 182, -93
    cut(sheet, cylinder((121, key_y, key_z), 4.3, 10, black, "x", sides=20))
    weight_normals(sheet)
    seat = cylinder((123.2, key_y, key_z), 8.1, 1.2, black, "x", sides=20)
    cut(seat, cylinder((123.2, key_y, key_z), 4.4, 5, black, "x", sides=18))
    bezel = cylinder((124.1, key_y, key_z), 7.2, 1.9, metal, "x", .3, sides=20, segments=1)
    cut(bezel, cylinder((124.1, key_y, key_z), 4.5, 5, black, "x", sides=18))
    cylinder((123.85, key_y, key_z), 4.0, .7, plug, "x", sides=18)
    box((124.25, key_y - .3, key_z), (.16, 5.0, 1.5), black, .1, segments=1)
    cylinder((124.25, key_y + 1.55, key_z), 1.35, .18, black, "x", sides=10)


def assembly(name, build, *materials):
    previous = set(bpy.context.scene.objects)
    build(*materials)
    objects = set(bpy.context.scene.objects) - previous
    root = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(root)
    for obj in objects:
        obj.parent = root


def export():
    groups = {}
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH":
            groups.setdefault((obj.parent, tuple(obj.data.materials)), []).append(obj)
    for (_, mats), objects in groups.items():
        bpy.ops.object.select_all(action="DESELECT")
        for obj in objects:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = objects[0]
        if len(objects) > 1:
            bpy.ops.object.join()
            bpy.context.object.name = mats[0].name
    bpy.ops.export_scene.gltf(filepath=str(ROOT / "assets/robot_controller.glb"),
                             export_format="GLB")


def main():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    black = material("Black molded frame", (.032, .033, .035), .49)
    silver = material("Satin silver housing", (.49, .50, .52), .42, .35)
    grille = material("Staggered perforated grille", (.48, .50, .52), .51, .30)
    nodes = grille.node_tree.nodes
    coat, relief = perforation_textures()
    shader = nodes["Principled BSDF"]
    diffuse = nodes.new("ShaderNodeTexImage")
    diffuse.image = coat
    normal_tex = nodes.new("ShaderNodeTexImage")
    normal_tex.image = relief
    normal_map = nodes.new("ShaderNodeNormalMap")
    normal_map.inputs["Strength"].default_value = .77
    links = grille.node_tree.links
    links.new(diffuse.outputs["Color"], shader.inputs["Base Color"])
    links.new(normal_tex.outputs["Color"], normal_map.inputs["Color"])
    links.new(normal_map.outputs["Normal"], shader.inputs["Normal"])
    rubber = material("Dark cable jackets", (.023, .024, .025), .65)
    metal = material("Satin metal shield", (.53, .55, .57), .38, .45)
    inside = material("Satin inner chassis", (.23, .26, .29), .55, .32)
    plug = material("Cast connector shells", (.28, .31, .32), .53, .25)
    label = material("Printed pale tags", (.72, .73, .69), .6)
    yellow = material("Yellow cable tags", (.84, .54, .035), .56)
    pcb = material("Dark green board", (.023, .09, .041), .61)
    green = material("Green terminal blocks", (.095, .31, .15), .47)
    status = material("Green indicator windows", (.14, .60, .025), .36)
    amber = material("Amber indicator windows", (.68, .29, .012), .36)
    for lamp in (status, amber):
        shader = lamp.node_tree.nodes["Principled BSDF"]
        shader.inputs["Emission Color"].default_value = shader.inputs["Base Color"].default_value
        shader.inputs["Emission Strength"].default_value = .7
    wire_blue = material("Muted blue signal jackets", (.02, .10, .24), .59)
    braiding = material("Light braided cable", (.49, .46, .36), .49, .18)
    silver_case(silver, grille, black)
    inverted_base_stand(black, metal)
    top_assembly(black, metal, plug, rubber, label, yellow)
    assembly("ControllerServiceBay", service_face, black, metal, inside, pcb, green, status, amber,
             plug, rubber, label, wire_blue, braiding)
    assembly("ControllerKeyedCover", service_cover, silver, metal, black, plug)
    export()


if __name__ == "__main__":
    main()
