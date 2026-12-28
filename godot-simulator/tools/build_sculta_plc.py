"""Adapt the printed Sculta PLC set for the live panel and its wiring anchors.

Run with Blender's Python after building the closed comparison asset.
"""

import json
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parent
sys.path.insert(0, str(HERE))
from model_geometry import box, cut, cylinder, xyz


def join(name, parts):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in parts:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts) > 1:
        bpy.ops.object.join()
    result = bpy.context.object
    result.name = name
    return result


def model_root(name, parts):
    root = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(root)
    for part in parts:
        part.parent = root
    return root


def lowered(obj, bottom, current_top, target_top):
    """Lower a terminal channel wall toward its unchanged mounting plane."""
    scale = (target_top - bottom) / (current_top - bottom)
    start = Vector(xyz(0, bottom, 0))
    obj.matrix_world = (Matrix.Translation(start)
                        @ Matrix.Diagonal((1, 1, scale, 1))
                        @ Matrix.Translation(-start) @ obj.matrix_world)


def terminal_cells(profile, mat, cavity):
    parts = []
    prototypes = {}
    width, depth = profile["cell_mm"]
    for port in profile["ports"]:
        x, y, z = port["contact_mm"]
        _, mouth_y, mouth_z = port["mouth_mm"]
        side = 1 if mouth_z > z else -1
        if side not in prototypes:
            terminal = box((0, -3.55, 0), (width, 4.6, depth), mat, .35, segments=2)
            bore = cylinder((0, mouth_y - y, mouth_z - z - side * .45),
                            1.2, 3.4, cavity, "z", sides=16)
            cut(terminal, bore)
            prototypes[side] = terminal
        template = prototypes[side]
        cell = template.copy()
        bpy.context.collection.objects.link(cell)
        cell.location = template.location + Vector(xyz(x, y, z))
        parts.append(cell)
    for template in prototypes.values():
        bpy.data.objects.remove(template, do_unlink=True)
    return parts


def communication_bay(housing, cavity, nickel, brass):
    parts = [box((15.55, 58.35, 30), (23.75, .5, 26.85), housing, .32)]
    usb = box((10.2, 59.65, 24), (7.8, 2.7, 4.3), nickel, .37)
    cut(usb, box((10.2, 60.7, 24), (5.9, 1.9, 2.8), cavity, .25))
    parts.append(usb)
    for index in range(5):
        parts.append(box((8.3 + .95 * index, 59.87, 24), (.41, .16, 1.9), brass))
    socket = cylinder((18.4, 60.3, 34), 4.95, 3.35, cavity, bevel=.26)
    cut(socket, cylinder((18.4, 61.75, 34), 3.85, 2.7, cavity))
    parts.append(socket)
    for dx, dz in ((-1.7, -1.5), (0, -1.8), (1.7, -1.5), (-.95, 1.2), (.95, 1.2)):
        parts.append(cylinder((18.4 + dx, 60.65, 34 + dz), .38, .8, nickel, sides=10))
    return parts


def main():
    config = json.loads((PROJECT / "data/device_catalog.json").read_text())
    profile = config["types"]["plc"]
    plc_width = config["plc_assembly"]["plc_width_mm"]
    depth = config["plc_assembly"]["dimensions_mm"][1]
    source = PROJECT / "experiments/sculta/plc_closed.glb"
    destination = PROJECT / "assets/sculta/plc_set.glb"
    destination.parent.mkdir(parents=True, exist_ok=True)

    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    bpy.ops.import_scene.gltf(filepath=str(source))
    plc = [obj for obj in bpy.data.objects["PLC"].children_recursive if obj.type == "MESH"]
    card = [obj for obj in bpy.data.objects["PositioningCard"].children_recursive if obj.type == "MESH"]
    for parts, dx in ((plc, 0), (card, -plc_width)):
        for obj in parts:
            pose = obj.matrix_world.copy()
            obj.parent = None
            pose.translation += Vector(xyz(dx, 0, depth / 2))
            obj.matrix_world = pose
    for obj in list(bpy.context.scene.objects):
        if obj.type == "EMPTY":
            bpy.data.objects.remove(obj, do_unlink=True)

    named = {obj.name: obj for obj in plc}
    lids = []
    for direction, name in (("upper", "PlcCoverTop"), ("lower", "PlcCoverBottom")):
        parts = [named[f"{direction}_terminal_cover"], named[f"{direction}_cover_mark"]]
        for obj in parts:
            plc.remove(obj)
        lids.append(join(name, parts))
    flap = named["comm_cover"]
    plc.remove(flap)
    flap.name = "PlcFlap"

    # Align the screw tops with the original staggered pin and wire positions.
    for i, port in enumerate(profile["ports"]):
        x, y, z = port["contact_mm"]
        for prefix in ("screw", "seat"):
            obj = named[f"{prefix}_{i}"]
            obj.location = xyz(x, y - 58.0, z)
    for obj in plc[:]:
        if obj.name.startswith(("separator_", "row_separator_")):
            plc.remove(obj)
            bpy.data.objects.remove(obj, do_unlink=True)

    for name in ("bank_0", "bank_1"):
        lowered(named[name], 46, 56.1, 50.65)
    for name in ("terminal_outer_wall", "terminal_rear_wall"):
        lowered(named[name], 46, 58.5, 50.7)
    for name in ("terminal_end_0", "terminal_end_1"):
        rail = named[name]
        rail.scale.x *= .73

    materials = bpy.data.materials
    cavity = materials["Connector socket black"]
    plc.extend(terminal_cells(profile, materials["Terminal insulating body"], cavity))
    plc.extend(communication_bay(materials["PLC charcoal casing"], cavity,
                                materials["Nickel plated screws"], materials["Brass screw seat"]))
    model_root("PlcModel", [join("PlcHousing", plc), *lids, flap])
    model_root("PositioningCardModel", [join("PositioningCardHousing", card)])
    bpy.ops.export_scene.gltf(filepath=str(destination), export_format="GLB")


if __name__ == "__main__":
    main()
