"""Run Sculta, add face markings, and pack static servo and SMPS meshes by material.

Run with Blender 4.3: blender -b -t 2 --python-exit-code 1 --python build_devices.py
Set SCULTA_CLI to the path to sculta/bin/sculta.mjs when using another checkout.
"""
import os
from pathlib import Path
import subprocess
import tempfile

import bpy

ROOT = Path(__file__).resolve().parents[2]
CLI = os.environ.get("SCULTA_CLI", "/workspace/sculta/bin/sculta.mjs")
SOURCES = {
    "servo": ROOT / "experiments/sculta/servo.sculta",
    "smps": ROOT / "tools/sculta/smps.sculta",
}
SERVO_MARKS = [
    ("LS", 7.9, 61.64, 4.5, 4.6), ("L7S", 42.0, 61.64, 4.5, 3.3),
    ("OPEN", 40, 61.64, 28, 1.7), ("CHARGE", 9, 56.52, 39.3, 1.5),
    ("USB", 46, 56.52, 38.7, 1.6), ("PE", 42, 56.52, 159, 1.55),
]
SMPS_MARKS = [
    ("OUTPUT 24VDC", 25, 59.26, 24.5, 3.0), ("DC ON", 18.4, 59.26, 31, 2.5),
    ("DC LOW", 19.3, 59.26, 37.3, 2.5), ("V ADJ", 36.8, 59.26, 40.0, 2.0),
    ("AUTONICS", 25, 59.26, 47.3, 3.0), ("SPB-120-24", 25, 59.26, 55.3, 4.4),
    ("POWER SUPPLY", 25, 59.26, 61.2, 2.8), ("INPUT 100-240VAC", 25, 59.26, 69.7, 2.5),
]


def print_marks(marks):
    ink = bpy.data.materials.new("Screen-printed ivory")
    ink.diffuse_color = (0.80, 0.82, 0.76, 1)
    ink.roughness = 0.78
    for label, x, y, z, size in marks:
        curve = bpy.data.curves.new(label, "FONT")
        curve.body = label
        curve.size = size / 1000
        curve.align_x = "CENTER"
        curve.align_y = "CENTER"
        curve.resolution_u = 5
        curve.materials.append(ink)
        text = bpy.data.objects.new(label, curve)
        bpy.context.collection.objects.link(text)
        text.location = (x / 1000, -z / 1000, y / 1000)
        bpy.ops.object.select_all(action="DESELECT")
        text.select_set(True)
        bpy.context.view_layer.objects.active = text
        bpy.ops.object.convert(target="MESH")


def bake_group_transforms():
    meshes = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]
    for obj in meshes:
        transform = obj.matrix_world.copy()
        obj.parent = None
        obj.matrix_world = transform
    for obj in list(bpy.context.scene.objects):
        if obj.type == "EMPTY":
            bpy.data.objects.remove(obj, do_unlink=True)
    groups = {}
    for obj in meshes:
        groups.setdefault(obj.data.materials[0].name, []).append(obj)
    for name, objects in groups.items():
        bpy.ops.object.select_all(action="DESELECT")
        for obj in objects:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = objects[0]
        if len(objects) > 1:
            bpy.ops.object.join()
        bpy.context.object.name = name


def main():
    with tempfile.TemporaryDirectory(dir=ROOT.parent) as temporary:
        raw = Path(temporary) / "source.glb"
        for model, source in SOURCES.items():
            subprocess.run(["node", CLI, "eval", "--strict", "--scene", "--out", raw, source], check=True)
            bpy.ops.object.select_all(action="SELECT")
            bpy.ops.object.delete(use_global=False)
            bpy.ops.import_scene.gltf(filepath=str(raw))
            print_marks(SERVO_MARKS if model == "servo" else SMPS_MARKS)
            bake_group_transforms()
            bpy.ops.export_scene.gltf(filepath=str(ROOT / f"assets/sculta/{model}.glb"), export_format="GLB")


if __name__ == "__main__":
    main()
