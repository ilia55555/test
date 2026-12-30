"""The soldier of the game: MakeHuman body and clothes (CC0), with gloves, balaclava, plate carrier, helmet and headset made here.
Usage: python tools/build_soldier.py DATA   (DATA = assets/ of the npm package ara3d-data, CC0)
Needs bpy, numpy, scikit-image, pillow. Writes assets/soldier/soldier.glb and its textures. Units metres, feet at 0, faces -Z in Godot."""
import sys, os, json, struct, gzip, numpy as np, bpy
from skimage.measure import marching_cubes
from PIL import Image
DATA = sys.argv[-1]; OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'soldier'); os.makedirs(OUT, exist_ok=True)
T = {'Float32Array': '<f4', 'Uint32Array': '<u4', 'Uint16Array': '<u2', 'Int16Array': '<i2', 'Uint8Array': 'u1'}
def pack(f):
    d = gzip.decompress(open(os.path.join(DATA, f), 'rb').read()); n = struct.unpack('<I', d[4:8])[0]; j = json.loads(d[8:8 + n]); at = 8 + n
    at += -at % 4
    return j['meta'], {a['name']: np.frombuffer(d, T[a['type']], a['length'], at + a['offset']) for a in j['arrays']}
bm, ba = pack('base.pack'); P = ba['positions'].reshape(-1, 3).astype(float).copy()
tm, ta = pack('targets.pack')
def target(name, k):
    o, n, s = tm['targets'][name]; i = ta['idx'][o:o + n]
    for c, x in enumerate('xyz'):
        raw = (ta[x + 'lo'][o:o + n].astype(np.int64) | ta[x + 'hi'][o:o + n].astype(np.int64) << 8); v = np.cumsum(raw) & 65535; v = np.where(v > 32767, v - 65536, v)
        P[i, c] += v * s * k
for t, k in (('macrodetails/caucasian-male-young', 1), ('macrodetails/universal-male-young-averagemuscle-averageweight', .45), ('macrodetails/universal-male-young-maxmuscle-averageweight', .55)): target(t, k)
J0 = {k: P[v].mean(0) for k, v in bm['joints'].items()}
B0 = {b['name']: (J0[b['head']], J0[b['tail']], b['parent']) for b in bm['bones']}

# few bones: everything else goes to its nearest kept parent
KEEP = {'root': 'Hips', 'spine03': 'Spine', 'spine01': 'Chest', 'neck01': 'Neck', 'head': 'Head'}
for s in 'LR': KEEP.update({f'clavicle.{s}': 'Clavicle' + s, f'upperarm01.{s}': 'UpperArm' + s, f'lowerarm01.{s}': 'Forearm' + s, f'wrist.{s}': 'Hand' + s, f'upperleg01.{s}': 'Thigh' + s, f'lowerleg01.{s}': 'Shin' + s, f'foot.{s}': 'Foot' + s})
names = [b['name'] for b in bm['bones']]
def kept(n):
    while n not in KEEP: n = B0[n][2]
    return KEEP[n]
BONES = list(KEEP.values()); old2new = np.array([BONES.index(kept(n)) for n in names])
nv = bm['vertexCount']; full = np.zeros((nv, len(names))); row = np.repeat(np.arange(nv), np.diff(ba['wOff'])); np.add.at(full, (row, ba['wBone']), ba['wVal'])

# fingers curled around a grip, baked into the mesh (the bones keep their rest pose)
def rot(axis, a):
    axis = axis / np.linalg.norm(axis); K = np.array([[0, -axis[2], axis[1]], [axis[2], 0, -axis[0]], [-axis[1], axis[0], 0]]); return np.eye(3) + np.sin(a) * K + (1 - np.cos(a)) * K @ K
M = {}
def pose(n):
    if n in M: return M[n]
    h, t, par = B0[n]; up = pose(par) if par else np.eye(4); L = np.eye(4)
    if n.startswith('finger'):
        f, s = int(n[6]), n[-1]; seg = int(n[8]); side = 1 if s == 'L' else -1
        across = B0[f'finger2-1.{s}'][0] - B0[f'finger5-1.{s}'][0]; d = t - h
        ang = {1: (.15, .35, .45), 2: (.55, .7, .45), 3: (1.0, 1.25, .7), 4: (1.05, 1.3, .7), 5: (1.05, 1.3, .7)}[f][seg - 1]
        if s == 'L' and f == 2: ang = (1.0, 1.2, .7)[seg - 1]
        if f == 1: across = np.cross(d, across)*0 + (across if False else np.cross(np.cross(across, B0[f'finger3-1.{s}'][0] - B0[f'wrist.{s}'][0]), d))
        L[:3, :3] = rot(across * side, ang * (-1 if f != 1 else -.6))
        L[:3, 3] = h - L[:3, :3] @ h
    M[n] = up @ L; return M[n]
Mx = np.stack([pose(n) for n in names]); W4 = np.concatenate([P, np.ones((nv, 1))], 1)
def curl(p, w): q = np.concatenate([p, np.ones((len(p), 1))], 1); return np.einsum('vb,bij,vj->vi', w / w.sum(1, keepdims=True), Mx, q)[:, :3]
small = np.zeros((nv, len(BONES)))
for i, b in enumerate(old2new): small[:, b] += full[:, i]
small /= small.sum(1, keepdims=True)

def proxy(f):
    m, a = pack(f); r = a['refs'].reshape(-1, 3); w = a['weights'].reshape(-1, 3); o = a['offsets'].reshape(-1, 3).astype(float).copy()
    for c, s in enumerate(m['scale']):
        if s: o[:, c] *= abs(P[s[0], c] - P[s[1], c]) / s[2]
    v = (P[r] * w[..., None]).sum(1) + o; k = np.abs(w)[..., None] * small[r]; k = k.sum(1); k /= k.sum(1, keepdims=True)
    e = np.cumsum(np.r_[0, a['faceSizes']]); F = [a['faceVerts'][e[i]:e[i + 1]] for i in range(len(e) - 1)]; U = [a['faceUVs'][e[i]:e[i + 1]] for i in range(len(e) - 1)]
    return v, F, U, a['uvs'].reshape(-1, 2), k, set(a['deleteVerts'].tolist())
def normals(v, F):
    n = np.zeros_like(v)
    for f in F: q = v[f]; c = np.cross(q[2] - q[0], q[3 % len(f)] - q[1] if len(f) > 3 else q[1] - q[0]); c = c if len(f) > 3 else np.cross(q[1] - q[0], q[2] - q[0]); n[f] += c
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)

SC = None; parts = []           # (material, verts, faces, uv per corner or None, weights)
BF = ba['faceVerts'].reshape(-1, 4); BU = ba['faceUVs'].reshape(-1, 4); BUV = ba['uvs'].reshape(-1, 2)
def add(mat, v, F, w, U=None, uv=None): parts.append((mat, np.asarray(v, float), [list(f) for f in F], [uv[u] for u in U] if U is not None else None, w))
def sub(mat, v, F, w, U=None, uv=None):
    F = [np.asarray(f) for f in F]; ids = np.unique(np.concatenate(F)); m = -np.ones(len(v), int); m[ids] = np.arange(len(ids)); add(mat, v[ids], [m[f] for f in F], w[ids], U, uv)

C = curl(P, full); N = normals(C, BF); j = lambda n: J0[bm['bones'][names.index(n)]['head']]
cloth, cF, cU, cUV, cW, hide = proxy('proxies/outfit_male_casualsuit04.pack'); boot, bF, bU, bUV, bW, hide2 = proxy('proxies/shoes_shoes03.pack')
top = P[:, 1].max(); low = boot[:, 1].min(); K = 1.80 / (top - low)
idx = lambda *n: [BONES.index(x) for x in n]
arm = small[:, idx('UpperArmL', 'UpperArmR', 'ForearmL', 'ForearmR')].sum(1); hand = small[:, idx('HandL', 'HandR')].sum(1); head = small[:, idx('Head')].sum(1); neck = small[:, idx('Neck')].sum(1)
used = np.zeros(nv, bool); used[BF.ravel()] = True
d = np.zeros(nv); d += .10 * np.clip(arm * 1.6, 0, 1) * (1 - np.clip(hand * 3, 0, 1)); d += .028 * np.clip(hand * 2, 0, 1); hd = np.clip(head + neck, 0, 1)
sleeve_v = C + N * d[:, None]
f_arm = arm[BF].mean(1); f_hand = hand[BF].mean(1); f_head = (head + neck)[BF].mean(1)
face = P[BF].mean(1); eyes = (B0['eye.L'][0] + B0['eye.R'][0]) / 2; ew = np.linalg.norm(B0['eye.L'][0] - B0['eye.R'][0])
is_hand = f_hand > .5; is_arm = (f_arm > .30) & ~is_hand; is_head = (f_head > .35) & ~is_arm & ~is_hand
q = face - eyes; slot = (np.abs(q[:, 1] - .02 * ew) < .52 * ew) & (np.abs(q[:, 0]) < 1.25 * ew) & (q[:, 2] > -1.1 * ew)
near = is_head & (np.abs(q[:, 1]) < 1.6 * ew) & (np.abs(q[:, 0]) < 1.9 * ew) & (q[:, 2] > -1.5 * ew)
inner = np.array([len(set(f) & set(range(0))) for f in BF[:1]])
sub('sleeve', sleeve_v, BF[is_arm], small); sub('glove', C + N * .028, BF[is_hand], small)
# balaclava: smoothed over nose, mouth and ears
adj = [[] for _ in range(nv)]
for f in BF[is_head]:
    for a, b in zip(f, np.roll(f, 1)): adj[a].append(b); adj[b].append(a)
mv = C.copy(); ids = np.unique(BF[is_head])
for it in range(14):
    n2 = mv.copy()
    for i in ids: n2[i] = mv[i] * .4 + mv[adj[i]].mean(0) * .6
    mv = n2
far = np.linalg.norm((P - eyes) / ew, axis=1); mv = C + (mv - C) * np.clip((far - .8) / .8, 0, 1)[:, None]; mn = normals(mv, BF[is_head]); mask_v = mv + mn * .055
outer = is_head
sub('mask', mask_v, BF[outer], small)
leg = cW[:, idx('ThighL', 'ThighR', 'ShinL', 'ShinR')].sum(1); cloth = cloth + normals(cloth, cF) * (.10 * np.clip(leg, 0, 1))[:, None]
add('cloth', cloth, cF, cW, cU, cUV); add('boot', boot, bF, bW, bU, bUV)

# ---- gear from signed distances, in body units (dm)
def ell(p, c, r): q = (p - np.array(c)) / np.array(r); return (np.linalg.norm(q, axis=-1) - 1) * min(r)
def box(p, c, h, r): q = np.abs(p - np.array(c)) - np.array(h) + r; return np.linalg.norm(np.maximum(q, 0), axis=-1) + np.minimum(q.max(-1), 0) - r
def disc(p, c, r, h, e): d = np.stack([np.hypot(p[..., 1] - c[1], p[..., 2] - c[2]) - r + e, np.abs(p[..., 0] - c[0]) - h + e], -1); return np.linalg.norm(np.maximum(d, 0), axis=-1) + np.minimum(d.max(-1), 0) - e
def gear(mat, f, lo, hi, step, bone, k=None):
    ax = [np.arange(a, b, step) for a, b in zip(lo, hi)]; g = np.stack(np.meshgrid(*ax, indexing='ij'), -1); v, F, _, _ = marching_cubes(f(g), 0, spacing=(step,) * 3); v += np.array(lo)
    w = np.zeros((len(v), len(BONES))); w[:, BONES.index(bone)] = 1; add(mat, v, F[:, ::-1] if False else F, w); decim[len(parts) - 1] = k
decim = {}
hc = (P[used & (head > .9)].max(0) + P[used & (head > .9)].min(0)) / 2; hs = P[used & (head > .9)]; ht = hs[:, 1].max(); hw = (hs[:, 0].max() - hs[:, 0].min()) / 2; hz0, hz1 = hs[:, 2].min(), hs[:, 2].max()
hy = eyes[1]; cz = (hz0 + hz1 - .25) / 2; rx, ry, rz = hw * .97 + .02, ht - hy + .18, (hz1 - hz0) / 2 + .12
def helmet(p):
    o = ell(p, (0, hy, cz), (rx + .16, ry + .14, rz + .16)); i = ell(p, (0, hy, cz), (rx, ry - .02, rz)); s = np.maximum(o, -i); z = p[..., 2] - cz
    rim = hy + .42 + np.where(z > 0, .10 * np.clip(z, 0, 1), -np.clip(-z - .25, 0, .8) * 1.15); s = np.maximum(s, rim - p[..., 1])
    rail = [box(p, (g * (rx + .15), hy + .62, cz - .05), (.06, .09, .55), .03) for g in (-1, 1)]; nvg = box(p, (0, hy + .78, cz + rz + .13), (.20, .22, .10), .05); back = box(p, (0, hy + .35, cz - rz - .13), (.28, .17, .10), .05)
    return np.minimum.reduce([s, *rail, nvg, back])
gear('gear', helmet, (-1.35, hy - .9, cz - 1.7), (1.35, hy + 1.9, cz + 1.8), .045, 'Head', 5200)
def goggles(p):
    q = p.copy(); ax = np.abs(p[..., 0]); q[..., 2] = p[..., 2] + .32 * ax * ax            # wraps around the face
    zf = eyes[2] + .22; return q, ax, zf
def frame(p):
    q, ax, zf = goggles(p); o = box(q, (0, hy + .04, zf), (hw * .86, .40, .30), .16); i = box(q, (0, hy + .04, zf + .3), (hw * .74, .29, .25), .12)
    r = np.hypot(p[..., 0] / (hw + .10), (p[..., 2] - cz) / (rz + .02)); strap = np.maximum(np.maximum(np.abs(r - 1) * hw - .035, np.abs(p[..., 1] - hy - .06) - .13), p[..., 2] - eyes[2] + .1)
    return np.minimum(np.maximum(o, -i), strap)
def lens(p): q, ax, zf = goggles(p); return box(q, (0, hy + .04, zf + .12), (hw * .77, .32, .04), .035)
gear('plastic', frame, (-1.3, hy - .7, cz - 1.6), (1.3, hy + .8, eyes[2] + 1.0), .04, 'Head', 2600)
gear('lens', lens, (-1.1, hy - .6, eyes[2] - .8), (1.1, hy + .7, eyes[2] + .8), .035, 'Head', 500)
nj = (j('neck01') + j('neck02')) / 2; nv0 = C[(neck > .5) & used]; nr = np.abs(nv0[:, 0]).max(); nzc = (nv0[:, 2].max() + nv0[:, 2].min()) / 2; nrz = (nv0[:, 2].max() - nv0[:, 2].min()) / 2
def gaiter(p):
    y = p[..., 1] - nj[1]; wave = .035 * np.sin(y * 16 + 1.5 * np.sin(p[..., 0] * 2.5)); r = np.hypot(p[..., 0] / (nr + .10), (p[..., 2] - nzc) / (nrz + .12))
    return np.maximum(np.abs(r - 1 - np.clip(-y, 0, .5) * .35) * nr - .07 - wave, np.abs(y + .1) - .52) * .8
gear('mask', gaiter, (-1.5, nj[1] - .9, nzc - 1.6), (1.5, nj[1] + .7, nzc + 1.6), .045, 'Neck', 1800)
ear = hy - .12
def cups(p): return np.minimum.reduce([disc(p, (g * (hw + .06), ear, cz - .02), .40, .20, .10) for g in (-1, 1)] + [box(p, (hw + .08, ear - .34, cz + .35), (.03, .03, .42), .025), box(p, (hw - .10, ear - .62, cz + .92), (.09, .07, .07), .05)])
gear('plastic', cups, (-1.35, ear - .9, cz - .7), (1.35, ear + .7, cz + 1.2), .04, 'Head', 2600)
# plate carrier: a thick shell around the shirt
cn = normals(cloth, cF); fc = np.array([cloth[f].mean(0) for f in cF]); y0 = j('spine04')[1] + .15; y1 = j('clavicle.L')[1] + .55; shx = abs(j('upperarm01.L')[0]) - .30
aw = cW[:, idx('UpperArmL', 'UpperArmR')].sum(1); keep = [i for i, f in enumerate(cF) if y0 < fc[i][1] < y1 and aw[f].mean() < .22 and abs(fc[i][0]) < shx and not (fc[i][1] > j('clavicle.L')[1] - .4 and abs(fc[i][0]) < .55)]
vF = [cF[i] for i in keep]; vv = cloth.copy(); vid = np.unique(np.concatenate(vF)); va = {i: set() for i in vid}
for f in vF:
    for a, b in zip(f, np.roll(f, 1)): va[a].add(b); va[b].add(a)
for it in range(8):
    n2 = vv.copy()
    for i in vid: n2[i] = vv[i] * .5 + vv[list(va[i])].mean(0) * .5
    vv = n2
vn = normals(vv, vF); ol = len(vv); shell = np.concatenate([vv + vn * .30, vv + vn * .02]); edges = {}
for f in vF:
    for a, b in zip(f, np.roll(f, -1)): edges[(a, b)] = 1
rim = [[b, a, a + ol, b + ol] for (a, b) in edges if (b, a) not in edges]
sub('vest', shell, [np.asarray(f) for f in vF] + [np.asarray(r) for r in rim], np.concatenate([cW, cW]))
tv = vv[vid] + vn[vid] * .3
def surf(x, y, front):
    s = tv[(np.abs(tv[:, 0] - x) < .45) & (np.abs(tv[:, 1] - y) < .45)]; return (s[:, 2].max() if front else s[:, 2].min())
cy = j('spine01')[1]; ly = j('spine03')[1]
def pouches(p):
    o = [box(p, (0, cy - .25, surf(0, cy - .25, True) + .03), (.95, .85, .10), .07), box(p, (0, cy - .20, surf(0, cy - .2, False) - .03), (1.0, 1.0, .12), .08), box(p, (0, cy + .15, surf(0, cy, False) - .30), (.72, .85, .22), .12)]
    for x in (-.62, 0, .62): z = surf(x, ly + .1, True); o.append(box(p, (x, ly + .10, z + .16), (.27, .62, .17), .06)); o.append(box(p, (x, ly + .55, z + .20), (.28, .20, .17), .06))
    for x in (-1.22, 1.22): o.append(box(p, (x, ly + .1, surf(x, ly, True) - .05), (.25, .45, .28), .08))
    o.append(box(p, (.72, cy + .55, surf(.7, cy + .5, True) + .12), (.17, .42, .13), .05))
    return np.minimum.reduce(o)
gear('gear', pouches, (-1.7, ly - 1.0, -2.4), (1.7, cy + 1.3, 2.6), .06, 'Chest', 7000)
by = cloth[(cW[:, idx('Hips')].sum(1) > .3)]; 
belt = j('spine05')[1] + .10; bv = cloth[np.abs(cloth[:, 1] - belt) < .35]; bx, bz = np.abs(bv[:, 0]).max(), (bv[:, 2].max(), bv[:, 2].min()); zc = sum(bz) / 2; bzr = (bz[0] - bz[1]) / 2
def beltf(p):
    r = np.hypot(p[..., 0] / (bx + .06), (p[..., 2] - zc) / (bzr + .06)); s = np.maximum(np.abs(r - 1) * bzr - .07, np.abs(p[..., 1] - belt) - .22)
    return np.minimum.reduce([s, box(p, (-bx - .20, belt - .25, zc), (.15, .45, .38), .08), box(p, (bx + .22, belt - .35, zc + .1), (.16, .42, .30), .08), box(p, (bx + .30, belt + .15, zc + .1), (.10, .22, .12), .05)])
gear('gear', beltf, (-2.6, belt - 1.1, zc - 2.0), (2.6, belt + .7, zc + 2.0), .06, 'Hips', 4200)
for s, g in (('L', 1), ('R', -1)):
    kn = j('lowerleg01.' + s); front = cloth[np.linalg.norm((cloth - kn)[:, :2], axis=1) < .5][:, 2].max()
    gear('plastic', lambda p: np.maximum(ell(p, (kn[0], kn[1] - .10, front - .42), (.66, .95, .62)), front - .25 - p[..., 2]), (kn[0] - .9, kn[1] - 1.3, front - .6), (kn[0] + .9, kn[1] + 1.1, front + .5), .06, 'Shin' + s, 700)

# ---- to Blender: metres, Z up, facing -Y (glTF export turns that into +Z; the game turns the model)
bpy.ops.wm.read_factory_settings(use_empty=True); conv = lambda v: np.stack([v[:, 0], -v[:, 2], v[:, 1] - low], 1) * K
ad = bpy.data.armatures.new('Skeleton'); ao = bpy.data.objects.new('Soldier', ad); bpy.context.collection.objects.link(ao); bpy.context.view_layer.objects.active = ao; bpy.ops.object.mode_set(mode='EDIT'); inv = {v: k for k, v in KEEP.items()}
TIP = {'Hips': 'spine03', 'Spine': 'spine01', 'Chest': 'neck01', 'Neck': 'head'}
for s in 'LR': TIP.update({'Clavicle' + s: 'upperarm01.' + s, 'UpperArm' + s: 'lowerarm01.' + s, 'Forearm' + s: 'wrist.' + s, 'Thigh' + s: 'lowerleg01.' + s, 'Shin' + s: 'foot.' + s, 'Hand' + s: 'finger3-1.' + s, 'Foot' + s: 'toe3-1.' + s})
info = {}
for b in BONES:
    e = ad.edit_bones.new(b); h = conv(B0[inv[b]][0][None])[0]; t = conv(B0[TIP[b]][0][None])[0] if b in TIP else h + [0, 0, .2]; e.head = h; e.tail = t; info[b] = (h, t)
for b in BONES:
    p = B0[inv[b]][2]
    if p: ad.edit_bones[b].parent = ad.edit_bones[kept(p)]
bpy.ops.object.mode_set(mode='OBJECT'); objs = {}
for n, (mat, v, F, uv, w) in enumerate(parts):
    me = bpy.data.meshes.new(mat); me.from_pydata(conv(v).tolist(), [], F); ob = bpy.data.objects.new(f'{mat}{n}', me); bpy.context.collection.objects.link(ob)
    if uv is not None: l = me.uv_layers.new(name='UVMap'); l.data.foreach_set('uv', np.concatenate(uv).astype('f4').ravel())
    else: me.uv_layers.new(name='UVMap')
    for bi, b in enumerate(BONES):
        g = ob.vertex_groups.new(name=b)
        for i in np.nonzero(w[:, bi] > .004)[0]: g.add([int(i)], float(w[i, bi]), 'REPLACE')
    me.materials.append(bpy.data.materials.get(mat) or bpy.data.materials.new(mat)); bpy.ops.object.select_all(action='DESELECT'); ob.select_set(True); bpy.context.view_layer.objects.active = ob
    tris = sum(len(f) - 2 for f in F); want = decim.get(n)
    if want is None and mat in ('sleeve', 'mask', 'glove'): want = tris * .7
    if want and want < tris: m = ob.modifiers.new('d', 'DECIMATE'); m.ratio = want / tris; bpy.ops.object.modifier_apply(modifier='d')
    if mat in ('gear', 'plastic', 'vest', 'lens'): bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.mesh.normals_make_consistent(inside=False); bpy.ops.object.mode_set(mode='OBJECT')
    if mat in ('gear', 'plastic', 'vest'): bpy.ops.object.shade_smooth_by_angle(angle=.7)
    else: bpy.ops.object.shade_smooth()
    print(mat, tris, '->', sum(len(p.vertices) - 2 for p in ob.data.polygons)); objs.setdefault('b', []).append(ob)
bpy.ops.object.select_all(action='DESELECT')
for o in objs['b']: o.select_set(True)
bpy.context.view_layer.objects.active = objs['b'][0]; bpy.ops.object.join(); body = bpy.context.object; body.name = 'Body'; body.data.name = 'Body'
m = body.modifiers.new('a', 'ARMATURE'); m.object = ao; body.parent = ao
bpy.ops.object.select_all(action='DESELECT'); body.select_set(True); ao.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, 'soldier.glb'), export_format='GLB', use_selection=True, export_yup=True, export_animations=False, export_materials='EXPORT', export_def_bones=False, export_all_influences=False)
tex = os.path.join(DATA, 'textures')
def save(src, dst, size): Image.open(os.path.join(tex, src)).convert('RGB').resize((size, size), Image.LANCZOS).save(os.path.join(OUT, dst), quality=88)
save('outfit_male_casualsuit04_solid.jpg', 'cloth.jpg', 1024); save('outfit_male_casualsuit04_normal.jpg', 'cloth_normal.jpg', 1024); save('outfit_shoes03.jpg', 'boot.jpg', 512)
print(os.path.getsize(os.path.join(OUT, 'soldier.glb')), 'K', K, 'low', low)
os.remove(os.path.join(OUT, 'skin.jpg')) if os.path.exists(os.path.join(OUT, 'skin.jpg')) else None
# numbers for scripts/soldier.gd: right wrist, direction pinky -> index, middle of the closed fist
g = lambda p: ((np.asarray(p) - [0, low, 0]) * K).round(4).tolist()
for s in 'RL':
    fist = np.mean([curl(((B0[f'finger{f}-{i}.{s}'][0] + B0[f'finger{f}-{i}.{s}'][1]) / 2)[None], np.eye(len(names))[[names.index(f'finger{f}-{i}.{s}')]])[0] for f in (3, 4, 5) for i in (1, 2, 3)], axis=0)
    a = B0[f'finger2-1.{s}'][0] - B0[f'finger5-1.{s}'][0]; print(s, 'wrist', g(B0[f'wrist.{s}'][0]), 'across', (a / np.linalg.norm(a)).round(3).tolist(), 'fist', g(fist), 'knuckle', g(B0[f'finger3-1.{s}'][0]))
