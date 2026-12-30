"""Stage 3: skeleton (Godot humanoid bone names), skin weights, mirroring, GLB export.
Every finger bone: +Y along the bone, +Z towards the palm, so +X rotation always curls.
Usage: python build_rig.py WORKDIR
"""
import sys, os
import numpy as np, bpy
from mathutils import Vector
WORK = sys.argv[1]; OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'arms')
D = np.load(os.path.join(WORK, 'glove.npz')); G = np.load(os.path.join(WORK, 'sleeve.npz'))['G']
J = dict(zip(D['jn'], D['jp'])); UP = dict(zip(D['jn'], D['jd'])); GN = list(D['gnames'])
ELBOW, SHOULDER, HALF = -.275, -.565, .19
sm = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))

# The simulated cloth hangs far below the arm. Keep its folds, but refit every ring to a
# tailored sleeve: (y, width across the back of the hand's normal, width thumb-little side).
FIT = np.array([[-.60, .108, .112], [-.45, .100, .104], [-.34, .092, .096], [-.275, .087, .092], [-.20, .082, .088],
                [-.13, .073, .081], [-.07, .063, .074], [-.03, .054, .067], [-.012, .052, .065]])
def refit(G):
    G = G.copy(); y = G[..., 1].mean(1); c = G.shape[1]
    def soft(a): p = np.pad(a, 6, mode='edge'); return np.convolve(p, np.hanning(9) / np.hanning(9).sum(), 'same')[6:-6]
    for k, col in ((0, 1), (2, 2)):
        lo, hi = G[..., k].min(1), G[..., k].max(1); mid = soft((lo + hi) / 2); wid = soft(hi - lo)
        axis = -.004 if k == 0 else 0.
        want = np.interp(y, FIT[:, 0], FIT[:, col])
        G[..., k] = axis + (G[..., k] - mid[:, None]) * (want / wid)[:, None]
    return G
G = refit(G)
SIZE = .93                                        # whole arm; keep in step with HandSolver.SIZE

# name -> (head, tail, palmar, parent)
A = np.array; pal = A([-1., 0, 0]); B = {}
B['UpperArm'] = (A([0, SHOULDER, 0]), A([0, ELBOW, 0]), pal, None)
B['LowerArm'] = (A([0, ELBOW, 0]), A([0, 0, 0]), pal, 'UpperArm')
B['LowerArmTwist'] = (A([0, ELBOW / 2, 0]), A([0, 0, 0]), pal, 'LowerArm')
B['Hand'] = (A([0, 0, 0]), A([0, .085, 0]), pal, 'LowerArm')
col = {g: 'Hand' for g in GN}
for F in ('Thumb', 'Index', 'Middle', 'Ring', 'Pinky'):
    f = F.lower()
    c = [('Metacarpal', 'thumb-metacarpal'), ('Proximal', 'thumb-phalanx-proximal'), ('Distal', 'thumb-phalanx-distal'), (0, 'thumb-tip')] if f == 'thumb' else \
        [('Proximal', f'{f}-finger-phalanx-proximal'), ('Intermediate', f'{f}-finger-phalanx-intermediate'), ('Distal', f'{f}-finger-phalanx-distal'), (0, f'{f}-finger-tip')]
    par = 'Hand'
    for (s, k), (_, k2) in zip(c[:-1], c[1:]):
        B[F + s] = (J[k], J[k2], -UP[k], par); par = F + s; col[k] = F + s
    col[c[-1][1]] = par
names = list(B); ix = {n: i for i, n in enumerate(names)}

# weights
gw = np.zeros((len(D['P']), len(names)))
for i, g in enumerate(GN): gw[:, ix[col[g]]] += D['W'][:, i]
gw /= gw.sum(1, keepdims=True)
y = D['P'][:, 1]; k = sm(.012, -.022, y); gw *= (1 - k)[:, None]; gw[:, ix['LowerArmTwist']] += k
def sleeve():
    r, c = G.shape[:2]; cen = G.mean(1, keepdims=True); d = G - cen; d /= np.linalg.norm(d, axis=-1, keepdims=True)
    lip = G[:1] - d[:1] * .0012 + [0, .0004, 0]; ins = G[:1] - d[:1] * .0022 + [0, -.03, 0]
    g = np.concatenate([ins, lip, G]); v = np.r_[.03, .001, np.linspace(0, 1, r)]; n = r + 2
    P = g.reshape(-1, 3); F = []; UV = []
    for i in range(n - 1):
        for j in range(c):
            q = (j + 1) % c; F.append((i * c + j, i * c + q, (i + 1) * c + q, (i + 1) * c + j))
            UV += [(j / c, 1 - v[i]), ((j + 1) / c, 1 - v[i]), ((j + 1) / c, 1 - v[i + 1]), (j / c, 1 - v[i + 1])]
    w = np.zeros((len(P), len(names))); y = P[:, 1]
    up = sm(ELBOW + .055, ELBOW - .055, y); tw = np.clip(1 + y / .17, 0, 1) * (1 - up)
    w[:, ix['UpperArm']] = up; w[:, ix['LowerArmTwist']] = tw; w[:, ix['LowerArm']] = 1 - up - tw
    return P, np.array(F), np.array(UV).reshape(-1, 4, 2), w
SL = sleeve()

bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene
ad = bpy.data.armatures.new('Skeleton'); ao = bpy.data.objects.new('FpsArms', ad); sc.collection.objects.link(ao)
bpy.context.view_layer.objects.active = ao; bpy.ops.object.mode_set(mode='EDIT')
for side, s in (('Right', 1), ('Left', -1)):
    mir = A([s, 1, 1]); off = A([s * HALF, 0, 0])
    for n in names:
        h, t, p, par = B[n]; e = ad.edit_bones.new(side + n); h, t, p = h * SIZE * mir + off, t * SIZE * mir + off, p * mir
        e.head, e.tail = h, t; e.align_roll(Vector(p))
        if par: e.parent = ad.edit_bones[side + par]
bpy.ops.object.mode_set(mode='OBJECT')
mats = {n: bpy.data.materials.new(n) for n in ('glove', 'sleeve')}
def add(name, mat, side, s, P, F, UV, W):
    P = P * SIZE * [s, 1, 1] + [s * HALF, 0, 0]
    ctr = P[F].mean(1); nn = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 3]] - P[F[:, 0]])
    flip = (nn * (ctr - P.mean(0)))[:, [0, 2]].sum() < 0
    if flip: F, UV = F[:, ::-1], UV[:, ::-1]
    me = bpy.data.meshes.new(name); me.from_pydata(P.tolist(), [], F.tolist()); u = me.uv_layers.new(name='UVMap'); u.data.foreach_set('uv', UV.ravel())
    me.shade_smooth(); me.materials.append(mats[mat]); ob = bpy.data.objects.new(name, me); sc.collection.objects.link(ob)
    W = W.copy(); srt = np.sort(W, 1)[:, -4][:, None]; W[W < srt] = 0; W /= W.sum(1, keepdims=True)
    for i, n in enumerate(names):
        g = ob.vertex_groups.new(name=side + n)
        for vi in np.nonzero(W[:, i] > 1e-3)[0]: g.add([int(vi)], float(W[vi, i]), 'REPLACE')
    ob.parent = ao; m = ob.modifiers.new('a', 'ARMATURE'); m.object = ao
for side, s in (('Right', 1), ('Left', -1)):
    add(side + 'Glove', 'glove', side, s, D['P'], D['faces'], D['fuv'], gw); add(side + 'Sleeve', 'sleeve', side, s, *SL)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, 'fps_arms.glb'), export_format='GLB', export_yup=True, export_tangents=True, export_animations=False, export_materials='EXPORT', export_def_bones=False)
# phalanx radii (for the grip solver)
for n in names[4:]:
    h, t, p, _ = B[n]; L = np.linalg.norm(t - h); d = (t - h) / L; m = gw[:, ix[n]] > .8; r = D['P'][m] - h; a = r @ d; q = np.linalg.norm(r - a[:, None] * d, axis=1)
    print(f'{n:20s} len {L*1000:5.1f} radius {np.median(q)*1000:4.1f}  tip {a.max()*1000:.1f}')
