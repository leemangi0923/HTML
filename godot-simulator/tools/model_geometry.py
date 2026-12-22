"""Shared millimeter geometry for the workbench and device models."""
import bpy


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

def finish(obj, mat, bevel, segments=3):
    obj.data.materials.append(mat)
    if bevel:
        modifier = obj.modifiers.new('Edge radius', 'BEVEL')
        modifier.width = bevel / 1000
        modifier.segments = segments
        modifier.harden_normals = True
        bpy.ops.object.modifier_apply(modifier=modifier.name)
        normal = obj.modifiers.new('Weighted normals', 'WEIGHTED_NORMAL')
        bpy.ops.object.modifier_apply(modifier=normal.name)
    return obj

def box(position, dimensions, mat, bevel=0, segments=3):
    bpy.ops.mesh.primitive_cube_add(size=1, location=xyz(*position))
    obj = bpy.context.object
    obj.dimensions = tuple(abs(v) for v in xyz(*dimensions))
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return finish(obj, mat, bevel, segments)

def cylinder(position, radius, length, mat, axis='y', bevel=0, sides=24, segments=3):
    bpy.ops.mesh.primitive_cylinder_add(vertices=sides, radius=radius / 1000,
                                      depth=length / 1000, location=xyz(*position))
    obj = bpy.context.object
    if axis != 'y':
        obj.rotation_euler = (0, 1.5707963, 0) if axis == 'x' else (1.5707963, 0, 0)
    for face in obj.data.polygons:
        face.use_smooth = len(face.vertices) == 4
    return finish(obj, mat, bevel, segments)

def cut(target, cutter):
    bpy.context.view_layer.objects.active = target
    modifier = target.modifiers.new('Recess', 'BOOLEAN')
    modifier.object = cutter
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    bpy.data.objects.remove(cutter, do_unlink=True)
