"""Prepares the player's character for the game: turns a rigged human (Tripo humanoid bones, A-pose, facing +X) into assets/hero.glb with
  BodyMesh, HeadMesh, ArmsMesh, HandsMesh   the whole man in metres, facing +Z, bones named like those of assets/soldier/soldier.glb
  ViewArms                  his arms fitted to the first-person rig of assets/arms/fps_arms.glb
  PistolArms                his arms fitted to the animated hands of the Pistol 43 file (when that is given)
Usage: python tools/build_hero.py hero_plain.glb [pistol_43....glb]
The input must not use meshopt or quantisation (npx @gltf-transform/cli can undo both). Needs numpy, pillow."""
import sys, os, json, struct, io, numpy as np
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__)); OUT = os.path.join(HERE, '..', 'assets', 'hero.glb')
SCALE = 1.80; Image.MAX_IMAGE_PIXELS = None
CT = {5120: 'i1', 5121: 'u1', 5122: '<i2', 5123: '<u2', 5125: '<u4', 5126: '<f4'}; NC = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}

class Glb:
    def __init__(s, p):
        d = open(p, 'rb').read(); n = struct.unpack('<I', d[12:16])[0]; s.j = json.loads(d[20:20 + n]); s.b = d[28 + n:]
    def acc(s, i):
        a = s.j['accessors'][i]; v = s.j['bufferViews'][a['bufferView']]; t = np.dtype(CT[a['componentType']]); c = NC[a['type']]; at = v.get('byteOffset', 0) + a.get('byteOffset', 0); st = v.get('byteStride') or t.itemsize * c
        o = np.ndarray((a['count'], c), t, s.b, at, (st, t.itemsize)).copy()
        return o / np.iinfo(t).max if a.get('normalized') else o
    def skin(s, i=0):
        k = s.j['skins'][i]; ib = s.acc(k['inverseBindMatrices']).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float); return [s.j['nodes'][n].get('name') for n in k['joints']], ib
    def meshes(s):
        for m in s.j['meshes']:
            for q in m['primitives']:
                a = q['attributes']; yield m.get('name'), {k: s.acc(v) for k, v in a.items()}, s.acc(q['indices']).reshape(-1, 3).astype(int)
    def image(s, i): v = s.j['bufferViews'][s.j['images'][i]['bufferView']]; return s.b[v.get('byteOffset', 0):v.get('byteOffset', 0) + v['byteLength']]
unit = lambda v: v / np.linalg.norm(v, axis=-1, keepdims=True)

src = Glb(sys.argv[1]); names, ib = src.skin(); _, A, F = next(src.meshes())
# metres, facing +Z
T = np.eye(4); T[:3, :3] = np.array([[0, 0, -1], [0, 1, 0], [1, 0, 0]], float); K = T.copy(); K[:3, :3] *= SCALE
G = np.linalg.inv(ib); G = np.stack([K @ g for g in G]); G[:, :3, :3] = unit(G[:, :3, :3].transpose(0, 2, 1)).transpose(0, 2, 1)
P = A['POSITION'] @ K[:3, :3].T; N = unit(A['NORMAL'] @ T[:3, :3].T); UV = A['TEXCOORD_0']
P[:, 1] -= P[:, 1].min(); W = np.zeros((len(P), len(names)))
for c in range(4): np.add.at(W, (np.arange(len(P)), A['JOINTS_0'][:, c].astype(int)), A['WEIGHTS_0'][:, c])
W /= W.sum(1, keepdims=True)
RENAME = {'Hips': 'Hips', 'Spine': 'Waist', 'Chest': 'Spine', 'UpperChest': 'Chest', 'Neck': 'Neck', 'Head': 'Head'}
for s in ('Left', 'Right'):
    for a, b in (('Shoulder', 'Clavicle'), ('UpperArm', 'UpperArm'), ('LowerArm', 'Forearm'), ('Hand', 'Hand'), ('UpperLeg', 'Thigh'), ('LowerLeg', 'Shin'), ('Foot', 'Foot'), ('Toes', 'Toes')): RENAME[f'{s}_{a}'] = b + s[0]
    for f in ('Thumb', 'Index', 'Middle', 'Ring', 'Pinky'):
        for k, j in enumerate(('Proximal', 'Intermediate', 'Distal')): RENAME[f'{s}_{f}{j}'] = f'{f}{k + 1}{s[0]}'
new = [RENAME.get(n, n) for n in names]; at = {n: i for i, n in enumerate(new)}
nodes_in = src.j['nodes']; par = {c: i for i, n in enumerate(nodes_in) for c in n.get('children', [])}; jn = src.j['skins'][0]['joints']; parent = [jn.index(par[j]) if par.get(j) in jn else -1 for j in jn]

# ---- groups of triangles
group = np.zeros(len(names), int)                    # 0 body, 1 head, 2 arms, 3 hands
def under(i, n):
    while i >= 0:
        if new[i] == n: return True
        i = parent[i]
    return False
for i in range(len(names)):
    if under(i, 'Neck'): group[i] = 1
    for s in 'LR':
        if under(i, 'UpperArm' + s): group[i] = 2
        if under(i, 'Hand' + s): group[i] = 3
GW = np.stack([W[:, group == g].sum(1) for g in range(4)], 1); FG = GW[F].sum(1).argmax(1)

# ---- his arms on another skeleton
def finer(P, N, UV, W, F, a=0.6):
    """Splits every triangle in four; new points bulge out along the normals (Phong tessellation), so silhouettes get round."""
    key = np.round(P, 5); _, w = np.unique(key, axis=0, return_inverse=True); w = w.ravel(); S = np.zeros((w.max() + 1, 3)); np.add.at(S, w, N); S = unit(S)[w]
    e = np.sort(np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), 1); u, inv = np.unique(e, axis=0, return_inverse=True); inv = inv.ravel(); p, q = u.T; mid = (P[p] + P[q]) / 2
    pr = lambda i: mid - ((mid - P[i]) * S[i]).sum(1, keepdims=True) * S[i]
    m = mid * (1 - a) + a * (pr(p) + pr(q)) / 2; n = len(F); x = len(P) + inv; ab, bc, ca = x[:n], x[n:2 * n], x[2 * n:]
    F2 = np.concatenate([np.stack(t, 1) for t in ((F[:, 0], ab, ca), (ab, F[:, 1], bc), (ca, bc, F[:, 2]), (ab, bc, ca))])
    return np.concatenate([P, m]), np.concatenate([N, unit(N[p] + N[q])]), np.concatenate([UV, (UV[p] + UV[q]) / 2]), np.concatenate([W, (W[p] + W[q]) / 2]), F2
def pick(sel):
    f = F[sel]; u, inv = np.unique(f, return_inverse=True); return u, inv.reshape(-1, 3)

FINGER = ('Thumb', 'Index', 'Middle', 'Ring', 'Pinky')
def frames(o, tip):
    """[joint] -> (origin, basis with Y along the part and X across the hand, length). o: joint name -> position."""
    across = o['Index1'] - o['Pinky1']; r = {}
    def fr(n, a, b): y = b - a; L = np.linalg.norm(y); y = y / L; x = unit(across - across @ y * y); r[n] = (a, np.stack([x, y, np.cross(x, y)], 1), L)
    fr('UpperArm', o['UpperArm'], o['Forearm']); fr('Forearm', o['Forearm'], o['Hand']); fr('Hand', o['Hand'], (o['Middle1'] + o['Ring1']) / 2)
    for f in FINGER: fr(f + '1', o[f + '1'], o[f + '2']); fr(f + '2', o[f + '2'], o[f + '3']); fr(f + '3', o[f + '3'], tip[f])
    return r
def ends(V, Wt, cols, o):
    """Fingertips: farthest point of the last part along the finger."""
    t = {}
    for f in FINGER:
        d = unit(o[f + '3'] - o[f + '2']); v = V[Wt[:, cols[f + '3']] > 0.6]; t[f] = o[f + '3'] + d * ((v - o[f + '3']) @ d).max()
    return t
def thick(V, Wt, cols, fr, n):
    v = V[Wt[:, cols[n]] > 0.8]; a, B, L = fr[n]; q = (v - a) @ B; q = q[(q[:, 1] > 0.15 * L) & (q[:, 1] < 0.85 * L)]
    return np.sqrt(np.ptp(q[:, 0]) * np.ptp(q[:, 2])) if len(q) > 5 else np.nan

def fit(glb, table, twist, pinned=()):
    """table(side) -> {part: bone name of the other rig}; twist(side) -> its forearm bones."""
    tn, tib = glb.skin(); TB = np.linalg.inv(tib); idx = {n: i for i, n in enumerate(tn)}; VV, WW = [], []
    for _, a, _f in glb.meshes():
        v = a['POSITION'].astype(float); w = np.zeros((len(v), len(tn)))
        for c in range(4): np.add.at(w, (np.arange(len(v)), a['JOINTS_0'][:, c].astype(int)), a['WEIGHTS_0'][:, c])
        VV.append(v); WW.append(w / np.maximum(w.sum(1, keepdims=True), 1e-9))
    VT = np.concatenate(VV); WT = np.concatenate(WW); out = []
    for s in 'LR':
        t = table(s); tc = {k: idx[v] for k, v in t.items()}; hc = {k: at[k + s] for k in t}
        near = WT[:, list(set(tc.values()) | {idx[b] for b in twist(s)})].sum(1) > 0.5; to = {k: TB[i][:3, 3] for k, i in tc.items()}; ho = {k: G[i][:3, 3] for k, i in hc.items()}
        tf = frames(to, ends(VT[near], WT[near], tc, to)); hf = frames(ho, ends(P, W, hc, ho))
        wide = np.linalg.norm(to['Index1'] - to['Pinky1']) / np.linalg.norm(ho['Index1'] - ho['Pinky1'])
        palm = thick(VT[near], WT[near], tc, tf, 'Hand') / thick(P, W, hc, hf, 'Hand')
        fing = {f: np.nanmean([thick(VT[near], WT[near], tc, tf, f + k) / thick(P, W, hc, hf, f + k) for k in '12']) for f in FINGER}
        print(s, 'hand width x%.4g palm x%.4g' % (wide, palm), {k: round(v / wide, 2) for k, v in fing.items()}, 'length', {k: round(tf[k][2] / hf[k][2] / wide, 2) for k in t})
        lat = {k: wide * np.clip(fing[k[:-1]] / wide, 0.85, 1.12) if k[:-1] in FINGER else wide if k == 'Hand' else wide * 1.15 for k in t}
        X = np.zeros((len(names), 4, 4))
        for k in t:
            a, B, L = tf[k]; b, C, M = hf[k]; m = np.eye(4); m[:3, :3] = B @ np.diag([lat[k], L / M, lat[k]]) @ C.T; m[:3, 3] = a - m[:3, :3] @ b; X[hc[k]] = m
        for i in range(len(names)): # other bones follow their parent
            j = i
            while j >= 0 and not X[j].any(): j = parent[j]
            X[i] = X[j] if j >= 0 else X[hc['UpperArm']]
        mine = np.array([under(i, 'UpperArm' + s) for i in range(len(names))]); u, f = pick(W[:, mine].sum(1)[F].min(1) > 0.5)
        p, n, uv, w, f = finer(P[u], N[u], UV[u], W[u], f); p, n, uv, w, f = finer(p, n, uv, w, f, 0.45); w = np.where(mine, w, 0); w /= w.sum(1, keepdims=True)
        q = np.einsum('vb,bij,vj->vi', w, X[:, :3], np.concatenate([p, np.ones((len(p), 1))], 1)); inv = np.linalg.inv(X[:, :3, :3]).transpose(0, 2, 1); m = unit(np.einsum('vb,bij,vj->vi', w, inv * wide, n))
        # weights for the other rig; the forearm is shared out to its twist bones as in the original mesh
        w2 = np.zeros((len(p), len(tn)))
        for k in t: w2[:, tc[k]] += w[:, [i for i in range(len(names)) if (lambda j: j)(next((j for j in chain(i) if j in hc.values()), -1)) == hc[k]]].sum(1)
        a, B, L = tf['Forearm']; tw = [idx[b] for b in twist(s)]; own = WT[near][:, tw]; g = own.sum(1) > 0.5; x = ((VT[near][g] - a) @ B[:, 1]) / L; e = np.linspace(0, 1, 13); prof = np.zeros((12, len(tw)))
        for i in range(12):
            c = (x >= e[i]) & (x <= e[i + 1]); prof[i] = own[g][c].mean(0) if c.any() else np.nan
        ok = ~np.isnan(prof[:, 0]); mid = (e[1:] + e[:-1]) / 2; prof = np.stack([np.interp(mid, mid[ok], prof[ok, c]) for c in range(len(tw))], 1); prof /= prof.sum(1, keepdims=True)
        x = ((q - a) @ B[:, 1]) / L; share = np.stack([np.interp(x, mid, prof[:, c]) for c in range(len(tw))], 1); fw = w2[:, tc['Forearm']].copy(); w2[:, tc['Forearm']] = 0; w2[:, tw] += fw[:, None] * share
        out.append((q, m, uv, w2, f))
    n = np.cumsum([0] + [len(o[0]) for o in out]); used = np.concatenate([o[3] for o in out]).sum(0) > 0
    return {'P': np.concatenate([o[0] for o in out]), 'N': np.concatenate([o[1] for o in out]), 'UV': np.concatenate([o[2] for o in out]), 'W': np.concatenate([o[3] for o in out])[:, used],
        'F': np.concatenate([o[4] + k for o, k in zip(out, n)]), 'names': [a for a, b in zip(tn, used) if b], 'G': TB[used], 'parent': [-1] * int(used.sum())}
def chain(i):
    while i >= 0: yield i; i = parent[i]

# ---- writing
J = {'asset': {'version': '2.0', 'generator': 'tools/build_hero.py'}, 'scene': 0, 'scenes': [{'nodes': [0]}], 'nodes': [{'name': 'Hero', 'children': []}], 'meshes': [], 'skins': [], 'accessors': [], 'bufferViews': [], 'images': [], 'textures': [], 'materials': []}; BIN = bytearray()
def view(b): 
    while len(BIN) % 4: BIN.append(0)
    J['bufferViews'].append({'buffer': 0, 'byteOffset': len(BIN), 'byteLength': len(b)}); BIN.extend(b); return len(J['bufferViews']) - 1
def acc(a, t, ct, mm=False):
    a = np.ascontiguousarray(a.astype(CT[ct])); d = {'bufferView': view(a.tobytes()), 'componentType': ct, 'count': len(a), 'type': t}
    if mm: d['min'] = a.min(0).tolist(); d['max'] = a.max(0).tolist()
    J['accessors'].append(d); return len(J['accessors']) - 1
def skeleton(top, names, G, parent):
    base = len(J['nodes']); J['nodes'].append({'name': top, 'children': []}); J['nodes'][0]['children'].append(base)
    for i, n in enumerate(names):
        L = np.linalg.inv(G[parent[i]]) @ G[i] if parent[i] >= 0 else G[i]; J['nodes'].append({'name': n, 'matrix': np.round(L.T.ravel(), 7).tolist()}); J['nodes'][base + 1 + parent[i] if parent[i] >= 0 else base].setdefault('children', []).append(base + 1 + i)
    J['skins'].append({'name': top, 'joints': list(range(base + 1, base + 1 + len(names))), 'inverseBindMatrices': acc(np.linalg.inv(G).transpose(0, 2, 1).reshape(-1, 16), 'MAT4', 5126)}); return len(J['skins']) - 1
def mesh(name, P, N, UV, W, F, sk):
    o = np.argsort(-W, 1)[:, :4]; w = np.take_along_axis(W, o, 1); w /= w.sum(1, keepdims=True); o = np.where(w > 0, o, 0)
    J['meshes'].append({'name': name, 'primitives': [{'attributes': {'POSITION': acc(P, 'VEC3', 5126, True), 'NORMAL': acc(N, 'VEC3', 5126), 'TEXCOORD_0': acc(UV, 'VEC2', 5126), 'JOINTS_0': acc(o, 'VEC4', 5123), 'WEIGHTS_0': acc(w, 'VEC4', 5126)}, 'indices': acc(F.reshape(-1, 1), 'SCALAR', 5125), 'material': 0}]})
    J['nodes'].append({'name': name, 'mesh': len(J['meshes']) - 1, 'skin': sk}); J['nodes'][0]['children'].append(len(J['nodes']) - 1); print(name, len(P), 'points', len(F), 'triangles')

mt = src.j['materials'][0]; pb = mt['pbrMetallicRoughness']; tx = lambda t: src.image(src.j['textures'][t['index']]['source'])
def tex(data, name): J['images'].append({'name': name, 'mimeType': 'image/jpeg', 'bufferView': view(data)}); J['textures'].append({'source': len(J['images']) - 1}); return {'index': len(J['textures']) - 1}
im = Image.open(io.BytesIO(tx(pb['metallicRoughnessTexture']))).convert('RGB').resize((2048, 2048), Image.LANCZOS); b = io.BytesIO(); im.save(b, 'JPEG', quality=90)
J['materials'].append({'name': 'hero', 'normalTexture': tex(tx(mt['normalTexture']), 'hero_normal'), 'pbrMetallicRoughness': {'baseColorTexture': tex(tx(pb['baseColorTexture']), 'hero_color'), 'metallicRoughnessTexture': tex(b.getvalue(), 'hero_rough')}})
sk = skeleton('Rig', new, G, parent)
for g, n in enumerate(('Body', 'Head', 'Arms', 'Hands')): u, f = pick(FG == g); mesh(n + 'Mesh', P[u], N[u], UV[u], W[u], f, sk)

side = {'L': 'Left', 'R': 'Right'}; J3 = ('Proximal', 'Intermediate', 'Distal')
def fps(s):
    a = side[s]; t = {'UpperArm': a + 'UpperArm', 'Forearm': a + 'LowerArm', 'Hand': a + 'Hand'}
    for f in FINGER:
        for k in range(3): t[f'{f}{k + 1}'] = a + f + (('Metacarpal', 'Proximal', 'Distal') if f == 'Thumb' else J3)[k]
    return t
def put(name, rig, r): mesh(name, r['P'], r['N'], r['UV'], r['W'], r['F'], skeleton(rig, r['names'], r['G'], r['parent']))
put('ViewArms', 'ViewRig', fit(Glb(os.path.join(HERE, '..', 'assets', 'arms', 'fps_arms.glb')), fps, lambda s: [side[s] + 'LowerArm', side[s] + 'LowerArmTwist']))
if len(sys.argv) > 2:
    g = Glb(sys.argv[2]); tn = g.skin()[0]; find = lambda n: next(x for x in tn if x.startswith(n) and 'end' not in x)
    def glock(s):
        c = s.lower() + '_'; t = {'UpperArm': find(c + 'upperarm'), 'Forearm': find(c + 'forearm'), 'Hand': find(c + 'wrist')}
        for f in FINGER:
            for k, x in enumerate(('low', 'mid', 'tip')): t[f'{f}{k + 1}'] = find(c + f.lower() + '_' + x)
        return t
    put('PistolArms', 'PistolRig', fit(g, glock, lambda s: [find(s.lower() + '_forearm')] + [x for x in tn if x.startswith(s.lower() + '_') and 'foretwist' in x and 'end' not in x]))
J['buffers'] = [{'byteLength': len(BIN)}]; js = json.dumps(J, separators=(',', ':')).encode(); js += b' ' * (-len(js) % 4); BIN += b'\0' * (-len(BIN) % 4)
open(OUT, 'wb').write(struct.pack('<4sII', b'glTF', 2, 28 + len(js) + len(BIN)) + struct.pack('<I4s', len(js), b'JSON') + js + struct.pack('<I4s', len(BIN), b'BIN\0') + BIN); print('wrote', OUT, os.path.getsize(OUT) // 1024, 'KB')
