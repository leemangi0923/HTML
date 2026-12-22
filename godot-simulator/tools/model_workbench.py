"""Generate original 3D geometry. Run with Blender 4.3 in background mode."""
import json
from pathlib import Path
import bpy

ROOT = Path(__file__).resolve().parents[1]
DATA = json.loads((ROOT / 'data/bench.json').read_text())

def xyz(x, y, z):
    return (x / 1000, -z / 1000, y / 1000)

def material(name, rgb, roughness, metallic=0, alpha=1):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*rgb, alpha)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Base Color'].default_value = (*rgb, alpha)
    shader.inputs['Metallic'].default_value = metallic
    shader.inputs['Roughness'].default_value = roughness
    shader.inputs['Alpha'].default_value = alpha
    return mat

def finish(obj, mat, bevel):
    obj.data.materials.append(mat)
    if bevel:
        modifier = obj.modifiers.new('Edge radius', 'BEVEL')
        modifier.width = bevel / 1000
        modifier.segments = 3
        modifier.harden_normals = True
        bpy.ops.object.modifier_apply(modifier=modifier.name)
        normal = obj.modifiers.new('Weighted normals', 'WEIGHTED_NORMAL')
        bpy.ops.object.modifier_apply(modifier=normal.name)
    return obj

def box(position, dimensions, mat, bevel=0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=xyz(*position))
    obj = bpy.context.object
    obj.dimensions = tuple(abs(v) for v in xyz(*dimensions))
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return finish(obj, mat, bevel)

def cylinder(position, radius, length, mat, axis='y', bevel=0, sides=24):
    bpy.ops.mesh.primitive_cylinder_add(vertices=sides, radius=radius / 1000,
                                      depth=length / 1000, location=xyz(*position))
    obj = bpy.context.object
    if axis != 'y':
        obj.rotation_euler = (0, 1.5707963, 0) if axis == 'x' else (1.5707963, 0, 0)
    for face in obj.data.polygons:
        face.use_smooth = len(face.vertices) == 4
    return finish(obj, mat, bevel)

def cut(target, cutter):
    bpy.context.view_layer.objects.active = target
    modifier = target.modifiers.new('Recess', 'BOOLEAN')
    modifier.object = cutter
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    bpy.data.objects.remove(cutter, do_unlink=True)

def recess_screw(x, y, z, radius=1.75):
    screw = cylinder((x, y - 0.6, z), radius, 1.2, steel, bevel=0.13)
    cut(screw, box((x, y + 0.09, z), (radius * 2.2, 1.0, 0.62), dark))
    return screw

def terminal_cell(x, y, z, terminal, block=False):
    sign = terminal['sign']
    depth = 16.0 if block else 7.1
    width = 7.9 if block else 6.7
    center_z = z + (3.4 * sign if block else 0)
    body = box((x, y - 3.8, center_z), (width, 8.0, depth), abs_dark, 0.26)
    cut(body, cylinder((x, y + 0.2, z), 2.24, 2.6, dark, sides=24))
    mouth_y = terminal['entry_y']
    mouth_z = z + terminal['entry_offset'] * sign
    cut(body, cylinder((x, mouth_y, mouth_z), 1.53, 4.2, dark, 'z', sides=24))
    cylinder((x, y - 1.17, z), 2.17, 0.48, brass)
    recess_screw(x, y - 0.45, z)

def export(name):
    # Merge static pieces by material to keep the number of draw calls low.
    buckets = {}
    for obj in list(bpy.context.scene.objects):
        if obj.type == 'MESH':
            buckets.setdefault(obj.data.materials[0].name, []).append(obj)
    for name_of_mat, objects in buckets.items():
        bpy.ops.object.select_all(action='DESELECT')
        for obj in objects:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = objects[0]
        if len(objects) > 1:
            bpy.ops.object.join()
        bpy.context.object.name = name_of_mat
    bpy.ops.export_scene.gltf(filepath=str(ROOT / 'assets' / f'{name}.glb'),
                              export_format='GLB', export_yup=True)
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)

bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
abs_dark = material('Charcoal ABS', (0.048, 0.055, 0.063), .42)
dark = material('Recess', (0.016, 0.020, 0.023), .72)
ivory = material('Marking strips', (.82, .82, .74), .45)
steel = material('Machined steel', (.61, .66, .71), .29, .76)
galvanized = material('Galvanized plate', (.52, .61, .65), .45, .55)
brass = material('Terminal brass', (.50, .31, .13), .32, .57)
copper = material('Copper winding', (.63, .30, .095), .37, .49)
amber = material('Tool amber', (.92, .42, .06), .38)
glass = material('Smoke polycarbonate', (.46, .56, .64), .18, 0, .23)
duct = material('Duct PVC', (.53, .57, .59), .63)
green = material('Bench mat', (.062, .16, .139), .92)
rubber = material('Skid feet', (.026, .034, .035), .78)
wood = material('Wood', (.34, .18, .08), .55)

# Desk, mat and screwdriver.
box((0, -24, 0), (570, 25, 410), wood, 3.2)
box((0, -10.5, 0), (484, 2, 336), green, 2.8)
for x in (-240, 240):
    box((x, -118, 0), (24, 164, 348), abs_dark, 3)
    box((x, -203, 0), (35, 7, 358), rubber, 2)
cylinder((150, -3, 26), 5, 44, abs_dark, 'z', 1.2)
for z in (5, 13, 22, 31, 40, 46):
    cylinder((150, -3, z), 5.2 if z != 46 else 4.1, 2.4, amber, 'z', .5)
cylinder((150, -3, -21), 1.45, 52, steel, 'z', .2)
box((150, -3, -48), (3.0, .75, 5), steel, .2)
export('bench')

# Sheet, DIN rails and open slotted duct.
plate = box((0, -1.4, 0), (241, 2.8, 204), galvanized, .7)
for x in (-112, 112):
    for z in (-93, 93):
        cut(plate, cylinder((x, 0, z), 2.35, 7, dark))
        washer = cylinder((x, .52, z), 3.45, 1.04, steel)
        cut(washer, cylinder((x, .52, z), 2.35, 4, dark))
        box((x, -6.3, z), (12, 6, 11), rubber, .9)
for x, z, width in ((-22, 78, 72), (54, -17, 93)):
    box((x, 2.5, z), (width, 1.3, 30), steel, .4)
    for dz in (-16, 16):
        box((x, 3, z + dz), (width, 2.4, 3.3), steel, .45)
    for xx in range(round(x-width/2)+7, round(x+width/2)-4, 13):
        box((xx, 3.2, z), (6.3, .15, 3.8), dark, .06)
box((-38, 2.0, -28), (18, 4, 112), duct, .45)
for x in (-46.1, -29.9):
    for z in range(-80, 28, 7):
        box((x, 9.7, z), (1.9, 14, 3.65), duct, .58)
        box((x, 16.5, z), (3.3, 1.3, 3.65), duct, .28)
export('panel')

# A short section of TB. Modeled conductors and lead entrances are inside the screw wells.
tx, tz = DATA['terminal_block_origin']
box((tx + 27.8, 6.3, tz + 21), (55.5, 7.5, 43), abs_dark, .55)
for t in DATA['terminal_block']:
    terminal_cell(tx + t['x'], t['screw_y'], tz + t['z'], t, block=True)
for i in range(6):
    px = tx + 6.3 + i * 8.6
    box((px, 12.1, tz + 21), (7.6, 2.3, 9), ivory, .44)
    box((px - 4.3, 13.2, tz + 21), (.76, 4, 38), abs_dark, .23)
export('terminal_block')

# Reusable relay and socket. Side latch, recessed screws, terminals and coil are actual geometry.
box((15.5, 6, 37.5), (31, 8, 75), abs_dark, .85)
for t in DATA['relay']:
    terminal_cell(t['x'], t['screw_y'], t['z'], t)
box((15.5, 12.25, 37.5), (26, 6.8, 40), abs_dark, 1.15)
box((15.5, 16.05, 37.5), (25.4, 1.4, 39.2), ivory, .95)
for x in (5.7, 12.2, 18.7, 25.2):
    box((x, 20, 23), (2.3, 7.6, 1.4), brass, .2)
    box((x, 24, 27.5), (2.3, .85, 8.1), brass, .15)
cylinder((15.5, 23.3, 40.5), 5.7, 16.6, copper, 'x', .6)
for x in (6.2, 24.8):
    cylinder((x, 23.3, 40.5), 6.25, 1.4, dark, 'x', .25)
for i in range(20):
    cylinder((7.8 + i * .8, 23.3, 40.5), 5.76, .32, copper, 'x', .09, sides=20)
for x in (2.7, 28.3):
    box((x, 16.5, 44), (2, 8, 12), abs_dark, .45)
    box((x, 21.3, 44), (2.3, 2.4, 7), steel, .28)
box((15.5, 24, 37.5), (26, 16.1, 39.6), glass, 1.5)
box((15.5, 32.2, 49.7), (22.4, .55, 10.7), ivory, .8)
cylinder((23.5, 32.6, 36.5), 1.4, .8, amber, bevel=.13)
export('relay')
