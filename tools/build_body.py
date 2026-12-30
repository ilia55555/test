"""Full person that only casts the player's shadow: smooth rigid parts, headphones included.
Every part starts at its upper joint and hangs along -Y (chest: from the hips up +Y). Usage: python tools/build_body.py"""
import os, numpy as np, bpy
from skimage.measure import marching_cubes
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'body'); os.makedirs(OUT, exist_ok=True)
A = np.array; H = .007
def cap(p, a, b, r0, r1=None):
    r1 = r0 if r1 is None else r1; a, b = A(a, float), A(b, float); d = b - a; t = np.clip(((p - a) @ d) / (d @ d), 0, 1)
    return np.linalg.norm(p - a - t[..., None] * d, axis=-1) - (r0 + (r1 - r0) * t)
def ell(p, c, r): q = (p - A(c)) / A(r); k = np.linalg.norm(q, axis=-1); return (k - 1) * min(r)
def box(p, c, h, r): q = np.abs(p - A(c)) - A(h) + r; return np.linalg.norm(np.maximum(q, 0), axis=-1) + np.minimum(q.max(-1), 0) - r
def disc(p, c, r, h, e): d = np.stack([np.hypot(p[..., 1] - c[1], p[..., 2] - c[2]) - r + e, np.abs(p[..., 0] - c[0]) - h + e], -1); return np.linalg.norm(np.maximum(d, 0), axis=-1) + np.minimum(d.max(-1), 0) - e
def U(k, *f):
    o = f[0]
    for g in f[1:]: h = np.clip(.5 + .5 * (g - o) / k, 0, 1); o = g * (1 - h) + o * h - k * h * (1 - h)
    return o
def head(p):                                       # origin: base of the neck
    skull = U(.03, ell(p, (0, .185, .012), (.076, .098, .096)), ell(p, (0, .125, -.028), (.056, .062, .062)), cap(p, (0, -.03, .02), (0, .10, .012), .057))
    skull = U(.012, skull, cap(p, (0, .150, -.088), (0, .135, -.100), .010))
    r = np.hypot(p[..., 0] * 1.02, p[..., 1] - .175) - .121   # headband: an arc over the head
    band = np.hypot(np.maximum(np.abs(r) - .004, 0), np.maximum(np.abs(p[..., 2] - .012) - .012, 0)) - .006; band = np.maximum(band, .165 - p[..., 1])
    cups = [disc(p, (s * .098, .150, .012), .047, .024, .012) for s in (-1, 1)]
    return np.minimum(np.minimum(skull, band), np.minimum(*cups))
def chest(p):                                      # hips (0) -> base of the neck (.56)
    return U(.05, ell(p, (0, .03, 0), (.160, .13, .115)), ell(p, (0, .20, 0), (.145, .17, .105)), ell(p, (0, .38, -.005), (.172, .16, .122)),
             cap(p, (-.150, .505, 0), (.150, .505, 0), .062), cap(p, (0, .48, 0), (0, .56, 0), .066))
P = {'Head': (head, (-.15, -.10, -.14), (.15, .32, .14)), 'Chest': (chest, (-.25, -.14, -.16), (.25, .66, .16)),
     'Thigh': (lambda p: cap(p, (0, 0, 0), (0, -.44, 0), .084, .058), (-.1, -.52, -.1), (.1, .1, .1)),
     'Shin': (lambda p: U(.03, cap(p, (0, 0, 0), (0, -.43, 0), .058, .044), ell(p, (0, -.13, .018), (.052, .12, .052))), (-.08, -.5, -.09), (.08, .08, .09)),
     'Foot': (lambda p: U(.025, box(p, (0, -.055, -.055), (.047, .030, .145), .025), cap(p, (0, .06, .015), (0, -.03, .01), .052)), (-.08, -.11, -.23), (.08, .13, .12)),
     'UpperArm': (lambda p: cap(p, (0, 0, 0), (0, -.27, 0), .060, .050), (-.08, -.34, -.08), (.08, .08, .08)),
     'Forearm': (lambda p: cap(p, (0, 0, 0), (0, -.255, 0), .049, .036), (-.07, -.31, -.07), (.07, .07, .07))}
bpy.ops.wm.read_factory_settings(use_empty=True)
for n, (f, lo, hi) in P.items():
    ax = [np.arange(l, h + H, H) for l, h in zip(lo, hi)]; g = np.stack(np.meshgrid(*ax, indexing='ij'), -1)
    v, t, _, _ = marching_cubes(f(g), 0, spacing=(H,) * 3); v += A(lo)
    v = np.c_[v[:, 0], -v[:, 2], v[:, 1]]          # Godot -> Blender axes
    me = bpy.data.meshes.new(n); me.from_pydata(v.tolist(), [], t[:, ::-1].tolist()); me.shade_smooth()
    o = bpy.data.objects.new(n, me); bpy.context.scene.collection.objects.link(o)
    bpy.context.view_layer.objects.active = o; m = o.modifiers.new('d', 'DECIMATE'); m.ratio = .35
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, 'body.glb'), export_format='GLB', export_apply=True, export_animations=False)
