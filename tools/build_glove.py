"""Stage 1: gloved hand. Refines the MIT-licensed anatomical base hand into a tactical
glove: game mesh (displaced), 4k normal / albedo / ORM maps. Output: work/glove.npz
Usage: python build_glove.py WORKDIR [texture_size]
"""
import sys, os
import numpy as np, bpy, bmesh
from PIL import Image
from scipy import ndimage as ndi
HERE = os.path.dirname(os.path.abspath(__file__))
WORK = sys.argv[1]; RES = int(sys.argv[2]) if len(sys.argv) > 2 else 4096
OUT = os.path.join(HERE, '..', 'assets', 'arms')
rng = np.random.default_rng(7)

FINGERS = ['thumb', 'index', 'middle', 'ring', 'pinky']
def chain(f):
    if f == 'thumb':
        return ['thumb-metacarpal', 'thumb-phalanx-proximal', 'thumb-phalanx-distal', 'thumb-tip']
    return [f'{f}-finger-{s}' for s in ('metacarpal', 'phalanx-proximal', 'phalanx-intermediate', 'phalanx-distal', 'tip')]

# ---------- base mesh, canonical frame: +Y fingers, +Z thumb side, +X back of hand
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.join(HERE, 'source', 'generic_hand_right.glb'))
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
src = next(o for o in bpy.data.objects if o.type == 'MESH' and o.vertex_groups)
ROT = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]], float)
W0 = ROT @ np.array(arm.matrix_world @ arm.data.bones['wrist'].head_local)
canon = lambda v: (ROT @ np.array(v).T).T - W0
joints, dorsal = {}, {}
for b in arm.data.bones:
    joints[b.name] = canon(arm.matrix_world @ b.head_local)
    dorsal[b.name] = ROT @ np.array((arm.matrix_world.to_3x3() @ b.matrix_local.to_3x3()).col[1])
gnames = [g.name for g in src.vertex_groups]

bm = bmesh.new(); bm.from_mesh(src.data)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
uvl = bm.loops.layers.uv[0]
cap = [f for f in bm.faces if all(.17 < l[uvl].uv.x < .29 and .79 < l[uvl].uv.y < .88 for l in f.loops)]
bmesh.ops.delete(bm, geom=cap, context='FACES')
bmesh.ops.join_triangles(bm, faces=bm.faces, angle_face_threshold=1, angle_shape_threshold=1, cmp_uvs=True)
for v in bm.verts: v.co = canon(src.matrix_world @ v.co)
# extend the wrist so that it disappears inside the sleeve; strip gets its own UV area
edges = [e for e in bm.edges if e.is_boundary]
loop = [edges[0].verts[0]]; cur = edges[0]
while True:
    nxt = cur.other_vert(loop[-1])
    if nxt is loop[0]: break
    loop.append(nxt); cur = next(e for e in nxt.link_edges if e.is_boundary and e is not cur)
n = len(loop); cen = sum((v.co for v in loop), loop[0].co * 0) / n
rows = [loop]
for r in range(1, 6):
    row = []
    for v in loop:
        nv = bm.verts.new(v.co, v)
        k = r / 5
        nv.co = (cen.x + (v.co.x - cen.x) * (1 + .04 * k), v.co.y + (cen.y - .055 - v.co.y) * k, cen.z + (v.co.z - cen.z) * (1 + .04 * k)); row.append(nv)
    rows.append(row)
for r in range(5):
    for i in range(n):
        j = (i + 1) % n
        f = bm.faces.new((rows[r][i], rows[r][j], rows[r + 1][j], rows[r + 1][i]))
        for l, (a, b) in zip(f.loops, ((i, r), (i + 1, r), (i + 1, r + 1), (i, r + 1))):
            l[uvl].uv = (.02 + .36 * a / n, .97 - .13 * b / 5)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
me = bpy.data.meshes.new('glove'); bm.to_mesh(me)
ob = bpy.data.objects.new('glove', me); bpy.context.scene.collection.objects.link(ob)
for g in gnames: ob.vertex_groups.new(name=g)
s = ob.modifiers.new('s', 'SUBSURF'); s.levels = 2; s.uv_smooth = 'PRESERVE_BOUNDARIES'
bpy.context.view_layer.objects.active = ob
bpy.ops.object.modifier_apply(modifier='s'); me = ob.data
nv = len(me.vertices)
P = np.empty(nv * 3); me.vertices.foreach_get('co', P); P = P.reshape(-1, 3)
N = np.empty(nv * 3); me.vertices.foreach_get('normal', N); N = N.reshape(-1, 3)
faces = np.array([p.vertices[:] for p in me.polygons])
luv = np.empty(len(me.loops) * 2); me.uv_layers[0].data.foreach_get('uv', luv); fuv = luv.reshape(-1, 4, 2)
Wt = np.zeros((nv, len(gnames)))
for v in me.vertices:
    for g in v.groups: Wt[v.index, g.group] = g.weight
if (N * (P - P.mean(0))).sum() < 0: faces = faces[:, ::-1]; fuv = fuv[:, ::-1]; N = -N
print('verts', nv, 'quads', len(faces))

# ---------- rasterise position into UV space
tri = np.concatenate([faces[:, [0, 1, 2]], faces[:, [0, 2, 3]]])
tuv = np.concatenate([fuv[:, [0, 1, 2]], fuv[:, [0, 2, 3]]])
pos = np.zeros((RES, RES, 3), np.float32); mask = np.zeros((RES, RES), np.uint8)
px = np.stack([tuv[..., 0] * RES - .5, (1 - tuv[..., 1]) * RES - .5], -1)
for t, q in zip(tri, px):
    x0, y0 = np.maximum(np.floor(q.min(0)).astype(int), 0); x1, y1 = np.minimum(np.ceil(q.max(0)).astype(int) + 1, RES)
    X, Y = np.meshgrid(np.arange(x0, x1), np.arange(y0, y1))
    a, b, c = q; D = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
    if abs(D) < 1e-9: continue
    l0 = ((b[1] - c[1]) * (X - c[0]) + (c[0] - b[0]) * (Y - c[1])) / D
    l1 = ((c[1] - a[1]) * (X - c[0]) + (a[0] - c[0]) * (Y - c[1])) / D; l2 = 1 - l0 - l1
    ok = (l0 >= -1e-4) & (l1 >= -1e-4) & (l2 >= -1e-4)
    pos[Y[ok], X[ok]] = l0[ok, None] * P[t[0]] + l1[ok, None] * P[t[1]] + l2[ok, None] * P[t[2]]
    mask[Y[ok], X[ok]] = 1
lab, _ = ndi.label(mask)
def island(u, v): return lab == lab[int((1 - v) * RES), int(u * RES)]
back = island(.25, .37); palm = island(.70, .63)
# scale: pixels per mm
e = 40; yy, xx = np.nonzero(back[::e, ::e]); yy *= e; xx *= e
ok = (xx + 8 < RES); yy, xx = yy[ok], xx[ok]; ok = back[yy, xx + 8]; yy, xx = yy[ok], xx[ok]
PPM = 8 / (np.median(np.linalg.norm(pos[yy, xx + 8] - pos[yy, xx], axis=1)) * 1000)
print('px per mm', PPM)
mm = PPM
sm = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
G = lambda a, s: ndi.gaussian_filter(a.astype(np.float32), s * mm)

# ---------- semantic coordinates (finger, arc length t, angle th) in mm
idx = np.nonzero(mask); p = pos[idx] * 1000
best = np.full(len(p), 1e9, np.float32); fin = np.zeros(len(p), np.int8)
T = np.zeros(len(p), np.float32); TH = np.zeros(len(p), np.float32); RAD = np.zeros(len(p), np.float32)
knots = {}
for fi, f in enumerate(FINGERS):
    c = chain(f); c = c if f == 'thumb' else c[1:]
    J = [joints[k] * 1000 for k in c]; J[-1] = J[-1] + (J[-1] - J[-2]) * .6
    acc = 0; ks = [0]
    for i in range(len(J) - 1):
        d = J[i + 1] - J[i]; L = np.linalg.norm(d); d /= L
        r = p - J[i]; t = r @ d
        tc = np.clip(t, -1e9 if i == 0 else 0, 1e9 if i == len(J) - 2 else L)
        q = r - tc[:, None] * d; dist = np.linalg.norm(r - np.clip(t, -14 if i == 0 else 0, L)[:, None] * d, axis=1)
        up = dorsal[c[i]] - (dorsal[c[i]] @ d) * d; up /= np.linalg.norm(up); sd = np.cross(d, up)
        m = dist < best
        best[m] = dist[m]; fin[m] = fi; T[m] = acc + tc[m]; TH[m] = np.arctan2(q[m] @ sd, q[m] @ up); RAD[m] = np.linalg.norm(q[m], axis=1)
        acc += L; ks.append(acc)
    knots[fi] = ks
def full(a, fill=0):
    o = np.full((RES, RES), fill, np.float32); o[idx] = a; return o
fin, T, TH, RAD = full(fin), full(T), full(TH), full(RAD)
Xm, Ym, Zm = [full(p[:, i]) for i in range(3)]

# ---------- noise helpers (texture space)
def noise(s, seed, sx=None):
    r = np.random.default_rng(seed); s2 = (s * mm, (sx or s) * mm)
    k = max(1, int(min(s2) / 3)); m = RES // k + 2
    a = ndi.gaussian_filter(r.standard_normal((m, m)).astype(np.float32), (s2[0] / k, s2[1] / k))
    a = ndi.zoom(a, k, order=1)[:RES, :RES] if k > 1 else a[:RES, :RES]
    return a / a.std()
def leather(cell, seed):
    """pebbled leather: F2-F1 of jittered points"""
    from scipy.spatial import cKDTree
    r = np.random.default_rng(seed); c = cell * mm; m = int(RES / c) + 2
    gx, gy = np.meshgrid(np.arange(m), np.arange(m)); pts = np.stack([gx, gy], -1).reshape(-1, 2) + r.random((m * m, 2)) * .95
    q = np.stack(np.nonzero(palm | back), -1)[:, ::-1] / c
    d, _ = cKDTree(pts).query(q, k=2, workers=-1); o = np.zeros((RES, RES), np.float32)
    o[palm | back] = d[:, 1] - d[:, 0]; return o

wrist_z = sm(-14, -20, Ym)                         # 1 behind the strap
seamd = np.zeros((RES, RES), np.float32); along = np.zeros((RES, RES), np.float32)
from skimage.measure import find_contours
from scipy.spatial import cKDTree
for isl in (back, palm):
    c = max(find_contours(np.pad(isl, 1).astype(float), .5), key=len) - 1
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(c, axis=0), axis=1))]
    # smooth contour removes pixel stairs
    c = ndi.gaussian_filter1d(c, 4, axis=0, mode='wrap')
    q = np.stack(np.nonzero(isl), -1); d, i = cKDTree(c).query(q, workers=-1)
    seamd[isl] = d / mm; along[isl] = s[i] / mm

H = np.zeros((RES, RES), np.float32)               # height in mm
thumb = fin == 0
is_finger = sm(20, 25, T) * (~thumb) + sm(38, 44, T) * thumb
rubber = np.zeros_like(H); leath = palm.astype(np.float32); webbing = np.zeros_like(H)

# large folds & flexion creases at every joint
warp = noise(5, 1) * .7
crease = np.zeros_like(H); ribs = np.zeros_like(H)
for fi, ks in knots.items():
    m = fin == fi
    for j, k in enumerate(ks[1:-1]):
        d = T - k + warp
        c = 0
        for off, dep, w in ((0, .75, .8), (-3.6, .42, .6), (3.4, .4, .6), (-7, .22, .7), (6.6, .2, .6)):
            c = c + dep * np.exp(-((d - off - noise(4, 20 + fi * 3 + j) * .35) / w) ** 2)
        crease += np.where(m & palm, c, 0)
        win = np.exp(-((T - k) / 7.5) ** 4) * sm(1.25, .85, np.abs(TH))
        ribs += np.where(m & back, win * (.5 + .5 * np.cos(2 * np.pi * (T - k) / 2.7)) * .75, 0)
H -= crease; H += ribs
ptch = palm * (1 - is_finger)
for cy, cz, r0, a0, a1, dep in ((22, 30, 47, -75, 5, .7), (104, 6, 38, 140, 262, .55), (90, 16, 40, 150, 262, .4)):
    rr = np.hypot(Ym - cy, Zm - cz); aa = np.degrees(np.arctan2(Zm - cz, Ym - cy)); aa = np.where((a1 > 180) & (aa < 0), aa + 360, aa)
    H -= dep * np.exp(-((rr - r0 + warp * 1.2) / 1.1) ** 2) * sm(a0, a0 + 25, aa) * sm(a1, a1 - 25, aa) * ptch
folds = np.abs(noise(2.6, 3, 7)); H -= .06 * np.exp(-(folds / .2) ** 2) * palm
H += .16 * noise(6, 5) + .06 * noise(2, 6)

# palm reinforcement: thenar / heel pads and finger-tip patches, stitched on
def pad(sd, h, edge=.7): return h * sm(0, -edge, sd)
stitches = np.zeros_like(H); stitch_h = np.zeros_like(H)
def stitch(sd, off, along_, pitch=2.6):
    global H, stitches
    d = np.abs(sd - off); on = sm(.62, .52, np.abs(((along_ / pitch) % 1) - .5) * 2 * .75)
    th = np.sqrt(np.clip(1 - (d / .34) ** 2, 0, 1)) * on
    trench = np.exp(-(d / .55) ** 2)
    H += .30 * th - .26 * trench; stitches = np.maximum(stitches, sm(.2, .6, th))
def ell(cy, cz, ry, rz, ang):
    a = np.radians(ang); y, z = Ym - cy, Zm - cz
    u, v = y * np.cos(a) + z * np.sin(a), -y * np.sin(a) + z * np.cos(a)
    k = np.sqrt((u / ry) ** 2 + (v / rz) ** 2); return (k - 1) * min(ry, rz), np.arctan2(v / rz, u / ry) * (ry + rz) / 2
pm = palm & (is_finger < .5)
for cy, cz, ry, rz, an in ((37, -19, 27, 10, 6), (77, -7, 8, 28, -14)):
    sd, al = ell(cy, cz, ry, rz, an); sd = np.where(pm, sd, 99)
    H += pad(sd, 1.25, 1.6); stitch(sd, -2.0, al)
tipL = {fi: ks[-1] for fi, ks in knots.items()}
Tend = np.zeros_like(H)
for fi in range(5): Tend = np.where(fin == fi, tipL[fi] - T, Tend)
# grip dots on finger pulps
u = T / 2.1; v = TH * RAD / 2.1; hx = u - np.floor(u) - .5; hy = v + .5 * (np.floor(u) % 2); hy = hy - np.floor(hy) - .5
gripz = palm * sm(1.05, .85, np.abs(np.abs(TH) - np.pi)) * is_finger * sm(23, 21.5, Tend) * sm(1.5, 3, Tend)
dots = sm(.36, .26, np.hypot(hx, hy)); H += .32 * dots * gripz; rubber = np.maximum(rubber, dots * gripz)
edge = np.abs(Tend - 23.5); H -= .4 * np.exp(-(edge / .5) ** 2) * palm * is_finger

# back: phalanx armour pads
for fi, ks in knots.items():
    segs = [(ks[0] + (24 if fi else 9), ks[1] - (7.5 if fi else 6)), (ks[1] + 7, ks[2] - (6.5 if fi else -99))]
    if fi == 0: segs = [(ks[1] + 9, ks[2] - 8)]
    for a, b in segs:
        if b - a < 5: b = a + 5
        hw = 6.2 if fi != 4 else 5.0
        qx = np.abs(T - (a + b) / 2) - (b - a) / 2 + 2.2; qy = np.abs(TH * np.minimum(RAD, 10)) - hw + 2.2
        sd = np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - 2.2
        sd = np.where((fin == fi) & back, sd, 99)
        H += pad(sd, 1.5, 1.3) - .35 * np.exp(-((sd - .5) / .5) ** 2) - .45 * np.exp(-((sd + 2.7) / .35) ** 2)
        rubber = np.maximum(rubber, sm(.15, -.15, sd))

# back: moulded knuckle guard over the four MCP joints
K = np.array([joints[f'{f}-finger-phalanx-proximal'][1:] * 1000 for f in FINGERS[1:]])
K = K + np.array([[3, 0]] * 4); K[0, 1] -= 1; K[3, 1] += 2
dl = np.full((RES, RES), 1e9, np.float32); dk = dl.copy()
for a, b in zip(K[:-1], K[1:]):
    ab = b - a; t = np.clip(((Ym - a[0]) * ab[0] + (Zm - a[1]) * ab[1]) / (ab @ ab), 0, 1)
    dl = np.minimum(dl, np.hypot(Ym - a[0] - t * ab[0], Zm - a[1] - t * ab[1]))
for k in K: dk = np.minimum(dk, np.hypot((Ym - k[0]) * .72, Zm - k[1]))
kk = 3.; hh = np.clip(.5 + .5 * ((dl - 6.2) - (dk - 9.2)) / kk, 0, 1)
sd = (dl - 6.2) * (1 - hh) + (dk - 9.2) * hh - kk * hh * (1 - hh)
sd = np.where(back & (Xm > -4), sd, 99); shell = sm(0, -2.2, sd)
dome = np.sqrt(np.clip(1 - (dk / 10.5) ** 2, 0, 1))
H += shell * 2.0 + shell * dome * 2.0 - .4 * np.exp(-((sd - .6) / .6) ** 2) - .5 * np.exp(-((sd + 3.1) / .4) ** 2)
for k in K:                                         # vent slots on each knuckle
    for o in (-3.2, 0, 3.2):
        q = np.hypot(np.maximum(np.abs(Ym - k[0]) - 3.6, 0), Zm - k[1] - o)
        H -= np.where(back & (Xm > -4), 1.0 * sm(.95, .45, q), 0)
rubber = np.maximum(rubber, sm(.15, -.15, sd))

# back: quilted channels running from knuckles to wrist
bm_ = back & (is_finger < .9)
for i in range(3):
    a = (K[i] + K[i + 1]) / 2 - [10, 0]; b = np.array([16., (a[1]) * .55 - 2])
    ab = b - a; t = np.clip(((Ym - a[0]) * ab[0] + (Zm - a[1]) * ab[1]) / (ab @ ab), 0, 1)
    d = np.hypot(Ym - a[0] - t * ab[0], Zm - a[1] - t * ab[1])
    H += np.where(bm_ & (Xm > 0), .55 * np.exp(-((d - 4) / 3) ** 2) - .95 * np.exp(-(d / .9) ** 2), 0)

# perimeter seam: piping groove and double stitching where back meets palm
H -= .55 * np.exp(-(seamd / .55) ** 2); stitch(np.where(wrist_z < .5, seamd, 99), 1.5, along)

# wrist: elastic gather + hook-and-loop strap
gather = np.exp(-((Ym - 17) / 5) ** 4)
H += gather * .35 * np.sin(np.arctan2(Zm, Xm - 2) * 34 + warp)
sdS = np.abs(Ym - 0.5) - 10.5
H = np.where(sdS < 0, G(H, 1.2) * .5, H)
strap = sm(.0, -.8, sdS); H += strap * 1.9 - .5 * np.exp(-((sdS - .6) / .6) ** 2)
webbing = sm(.1, -.1, sdS)
ang = np.arctan2(Zm, Xm)
tab = np.abs(ang + .15) * 24 - 15; tab = np.maximum(tab, np.abs(Ym - .5) - 8.7)   # rubber pull tab
tab = np.where(back | palm, tab, 99)
H += pad(tab, 1.2, .7) + .35 * sm(-1.6, -2.2, tab) * np.cos((Ym + ang * 24) * 2 * np.pi / 3.2)
rubber = np.maximum(rubber, sm(.1, -.1, tab)); webbing *= 1 - sm(.1, -.1, tab)
stitch(np.where(webbing > .5, sdS, 99), -1.6, ang * 27)

# ---------- micro surface
yy, xx = np.mgrid[0:RES, 0:RES].astype(np.float32); a = xx / mm; b = yy / mm
wv = .78; ck = (np.floor(a / wv) + np.floor(b / wv)) % 2
sa, sb = np.sin(np.pi * (a / wv % 1)), np.sin(np.pi * (b / wv % 1))
knit = np.where(ck > 0, sa * (.55 + .45 * sb), sb * (.55 + .45 * sa))
rib = np.abs(np.sin(np.pi * (Ym / 1.15))) * (.75 + .25 * np.sin(2 * np.pi * ang * 27 / 1.3))
lea = np.clip(leather(.95, 4) * 2.2, 0, 1); fine = noise(.12, 9)
fabric = (1 - rubber) * (1 - webbing) * (1 - leath) * (1 - stitches)
lw = leath * (1 - rubber) * (1 - webbing) * (1 - stitches)
Hm = fabric * knit * .13 + webbing * rib * .22 + lw * (lea * .075 + .012 * fine) + rubber * .010 * fine
# ---------- outputs
m3 = mask > 0; inv = ndi.distance_transform_edt(~m3, return_distances=False, return_indices=True)
fill = lambda x: x[inv[0], inv[1]]
H = fill(H); Hm = fill(Hm); low = G(H, .75); det = H - low + Hm
gy, gx = np.gradient(det * mm)                     # slope is unitless
n = np.stack([-gx, gy, np.ones_like(gx)], -1); n /= np.linalg.norm(n, axis=-1, keepdims=True); n = fill(n)
cav = np.clip(1 + (G(H, .5) - G(H, 1.8)) * .9, .25, 1) * np.clip(1 + (H + Hm - G(H, .35)) * .8, .45, 1)
wear = np.clip((G(H, .35) - G(H, 1.6)) * 1.6, 0, 1) * np.clip(.6 + .35 * noise(1.2, 11), 0, 1)
grime = noise(9, 12) * .5 + noise(3, 13) * .3
alb = fabric * (.0135 + .009 * knit) + webbing * (.014 + .008 * rib) + lw * (.019 + .009 * lea) + rubber * .0165 + stitches * .034
alb = np.clip(alb * (1 + .16 * grime) + wear * .022 * (rubber + lw) + .0012, 0, 1)
rough = fabric * .93 + webbing * .84 + stitches * .72 + lw * (.62 - .10 * lea) + rubber * .56 + .035 * grime - .10 * wear * (lw + rubber)
srgb = np.where(alb < .0031308, alb * 12.92, 1.055 * alb ** (1 / 2.4) - .055)
tint = np.stack([srgb, srgb * 1.0, srgb * 1.035], -1)
save = lambda nme, a, q=93: Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype(np.uint8)).save(os.path.join(OUT, nme), quality=q, subsampling=0)
save('glove_normal.jpg', n * .5 + .5, 94); save('glove_albedo.jpg', fill(tint))
save('glove_orm.jpg', fill(np.stack([cav, np.clip(rough, .2, 1), np.zeros_like(cav)], -1)))

# ---------- displace the mesh (seam vertices average all their UV corners)
smp = lambda c: ndi.map_coordinates(low, [(1 - c[:, 1]) * RES - .5, c[:, 0] * RES - .5], order=1, mode='nearest')
acc = np.zeros(nv); cnt = np.zeros(nv); np.add.at(acc, faces.ravel(), smp(fuv.reshape(-1, 2))); np.add.at(cnt, faces.ravel(), 1)
disp = acc / cnt
P2 = P + N * ((disp + 1.5) / 1000)[:, None]
np.savez(os.path.join(WORK, 'glove.npz'), P=P2, faces=faces, fuv=fuv, W=Wt, gnames=gnames,
         jn=list(joints), jp=np.array(list(joints.values())), jd=np.array([dorsal[k] for k in joints]))
print('disp range', disp.min(), disp.max())
