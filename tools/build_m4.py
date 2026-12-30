"""Makes assets/m4 from the Sketchfab kit "Free - M4 Modular Kit Gun" (CC-BY-4.0, see assets/m4/LICENSE.md).
Usage: python tools/build_m4.py path/to/free_-_m4_modular_kit_gun.glb
Result: grip at the origin, muzzle along -Z, metres; suppressor and trigger are separate nodes."""
import bpy, sys, os
from mathutils import Matrix, Vector
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'm4'); os.makedirs(OUT, exist_ok=True)
SCALE = 0.0092
GRIP = Vector((0, 13.5, -4.5)); BORE = 3.527           # kit units
SUPPRESSOR_REAR = -35.486                              # rear face of the suppressor in the kit layout
KEEP = {'Upper': 'Upper', 'Lower': 'Lower', 'Magazine': 'Magazine', 'Grip.002': 'Grip', 'Trigger': 'Trigger',
        'Stock.002': 'Stock', 'Handguard': 'Handguard', 'Suppressor': 'Suppressor'}
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=sys.argv[-1]); bpy.context.view_layer.update()
parts = []
for o in [o for o in bpy.data.objects if o.type == 'MESH']:
    n = KEEP.get(o.parent.name) if o.parent else None
    if n: parts.append((n, o, o.matrix_world.copy()))
assert len(parts) == len(KEEP), [p[0] for p in parts]
for n, o, m in parts:
    if o.data.users > 1: o.data = o.data.copy()
    pivot = {'Suppressor': Vector((0, SUPPRESSOR_REAR, BORE)), 'Trigger': Vector((0, 7.4, -1.9))}.get(n, GRIP)
    to_m = Matrix.Rotation(3.141592653589793, 4, 'Z') @ Matrix.Scale(SCALE, 4)
    o.parent = None; o.matrix_world = Matrix.Identity(4)
    o.data.transform(to_m @ Matrix.Translation(-pivot) @ m)
    # the suppressor is left at the kit position; m4.gd places it on the muzzle
    o.location = to_m @ (pivot - GRIP)
used = {o for _, o, _ in parts}
for o in list(bpy.data.objects):
    if o not in used: bpy.data.objects.remove(o)
for n, o, _ in parts:
    o.name = n; o.data.name = n
    mat = o.data.materials[0]
    for node in mat.node_tree.nodes:
        if node.type != 'TEX_IMAGE' or node.image.get('done'): continue
        im = node.image; to = [l.to_node.type for l in node.outputs[0].links]
        kind = 'normal' if 'NORMAL_MAP' in to else 'orm' if any(t.startswith('SEPARATE') for t in to) else 'albedo'
        size = 2048 if mat.name in ('Body', 'Keymod_material') else 1024
        print('TEX', mat.name, kind, tuple(im.size))
        if im.size[0] > size: im.scale(size, size)
        im.name = f'{mat.name.lower()}_{kind}'; im['done'] = 1
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, 'm4.gltf'), export_format='GLTF_SEPARATE', export_image_format='JPEG',
    export_image_quality=92, export_animations=False, export_yup=True)
for n, o, _ in parts:
    P = [v.co + o.location for v in o.data.vertices]
    print('PART', n, len(o.data.polygons), [round(min(p[i] for p in P), 3) for i in range(3)], [round(max(p[i] for p in P), 3) for i in range(3)])
