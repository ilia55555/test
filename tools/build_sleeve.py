"""Stage 2: black jacket sleeve. Real wrinkles come from a cloth simulation (an
over-long tube settling on an arm), baked to a light game mesh + 4k maps.
Usage: python build_sleeve.py WORKDIR
"""
import sys, os
import numpy as np, bpy
from PIL import Image
from scipy import ndimage as ndi
WORK = sys.argv[1]; OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'arms')
RES = 4096; NU, NV = 144, 300; Y0, Y1 = -.014, -.60       # cuff -> shoulder
rng = np.random.default_rng(3)
bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene

# arm cross-section semi axes (x: back/palm, z: thumb/little) along the arm
ks = [-.0, -.03, -.09, -.16, -.24, -.28, -.34, -.45, -.62]
ax = [.0225, .023, .030, .038, .040, .040, .043, .049, .053]
az = [.031, .031, .037, .042, .043, .044, .047, .053, .057]
cx = np.array([-.004]); f = lambda y, a: np.interp(-y, [-k for k in ks], a)
def tube(nu, ys, off):
    ph = np.arange(nu) / nu * 2 * np.pi; o = np.zeros((len(ys), nu, 3))
    for i, y in enumerate(ys):
        g = off(y) if callable(off) else off
        o[i, :, 0] = cx + np.cos(ph) * (f(y, ax) + g); o[i, :, 1] = y; o[i, :, 2] = np.sin(ph) * (f(y, az) + g)
    return o
def mk(name, g):
    nv, nu = g.shape[:2]; q = [(i * nu + j, i * nu + (j + 1) % nu, (i + 1) * nu + (j + 1) % nu, (i + 1) * nu + j) for i in range(nv - 1) for j in range(nu)]
    me = bpy.data.meshes.new(name); me.from_pydata(g.reshape(-1, 3).tolist(), [], q); ob = bpy.data.objects.new(name, me); sc.collection.objects.link(ob); return ob
SIM = os.path.join(WORK, 'sleeve_sim.npy')        # cached; delete it to simulate again
if not os.path.exists(SIM):
    arm = mk('arm', tube(64, np.linspace(.0, -.63, 60), 0)); c = arm.modifiers.new('c', 'COLLISION')
    arm.collision.thickness_outer = .002; arm.collision.cloth_friction = 12
    ys = np.linspace(Y0, Y1, NV); loose = lambda y: .0055 + .008 * np.clip((-y - .03) / .06, 0, 1)
    g = tube(NU, ys, loose)
    nz = ndi.gaussian_filter(rng.standard_normal((NV, NU)), (4, 7), mode=('nearest', 'wrap')); nz /= nz.std()
    rad = g.copy(); rad[..., 1] = 0; rad[..., 0] -= cx; rad /= np.linalg.norm(rad, axis=-1, keepdims=True)
    g += rad * nz[..., None] * .0012 * np.clip((-ys - .03) / .03, 0, 1)[:, None, None]
    cl = mk('cloth', g); vg = cl.vertex_groups.new(name='pin')
    for i in range(NV):
        w = max(1 - (ys[0] - ys[i]) / .030, 1 - (ys[i] - ys[-1]) / .012)
        if w > 0: vg.add(list(range(i * NU, (i + 1) * NU)), min(1, w * 1.6), 'REPLACE')
    m = cl.modifiers.new('cl', 'CLOTH'); st = m.settings
    st.quality = 7; st.mass = .35; st.tension_stiffness = 25; st.compression_stiffness = 25; st.shear_stiffness = 8; st.bending_stiffness = 1.6
    st.tension_damping = 8; st.compression_damping = 8; st.air_damping = 4; st.vertex_group_mass = 'pin'; st.shrink_min = -.115
    st.effector_weights.gravity = .35
    m.collision_settings.distance_min = .002; m.collision_settings.use_self_collision = False
    FR = 42; m.point_cache.frame_end = FR; sc.frame_end = FR
    for fr in range(1, FR + 1): sc.frame_set(fr)
    ev = cl.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    S = np.empty(NU * NV * 3); ev.vertices.foreach_get('co', S); S = S.reshape(NV, NU, 3); assert np.isfinite(S).all()
    S = ndi.gaussian_filter(S, (1.0, 1.0, 0), mode=('nearest', 'wrap', 'nearest'))
    np.save(SIM, S)
S = np.load(SIM)

# ---------- high-res surface in texture space: u around, v along
U = (np.arange(RES) + .5) / RES * NU; V = (np.arange(RES) + .5) / RES * (NV - 1)
Sp = np.concatenate([S[:, -4:], S, S[:, :5]], 1)
def up(a):
    b = ndi.zoom(a, 1, order=0); vv, uu = np.meshgrid(V[::4], U[::4] + 4, indexing='ij')
    return ndi.map_coordinates(a, [vv, uu], order=3, mode='nearest')
Q = np.stack([up(Sp[..., i]) for i in range(3)], -1)      # RES/4
def nrm(Q):
    p = np.concatenate([Q[:, -2:], Q, Q[:, :2]], 1); du = np.gradient(p, axis=1)[:, 2:-2]; dv = np.gradient(Q, axis=0)
    n = np.cross(dv, du); return n / np.linalg.norm(n, axis=-1, keepdims=True), du, dv
Nh, dU, dV = nrm(Q)
if (Nh * (Q - Q.mean(1, keepdims=True))).sum() < 0: Nh = -Nh
# game mesh: 48 x 100 samples of the sim
GU, GV = 48, 100
giv = np.linspace(0, RES // 4 - 1, GV + 1).round().astype(int); giu = (np.arange(GU) * (RES // 4) / GU).round().astype(int)
Ql = ndi.gaussian_filter(Q, (4, 7, 0), mode=('nearest', 'wrap', 'nearest'))
gm = Ql[giv][:, giu]; gn = nrm(Ql)[0]; gn *= np.sign((gn * Nh).sum(-1).mean()); 
# its smooth-shaded normal field, resampled to texture space
q2 = np.concatenate([gm, gm[:, :1]], 1); gmn, _, _ = nrm(gm); gmn *= np.sign((gmn * Nh[giv][:, giu]).sum(-1).mean())
q3 = np.concatenate([gmn, gmn[:, :1]], 1)
vv, uu = np.meshgrid(np.arange(RES // 4) / (RES // 4 - 1) * GV, (np.arange(RES // 4)) / (RES // 4) * GU, indexing='ij')
Ng = np.stack([ndi.map_coordinates(q3[..., i], [vv, uu], order=1, mode='nearest') for i in range(3)], -1); Ng /= np.linalg.norm(Ng, axis=-1, keepdims=True)
Tg = dU - (dU * Ng).sum(-1, keepdims=True) * Ng; Tg /= np.linalg.norm(Tg, axis=-1, keepdims=True)
Bg = np.cross(Ng, Tg); flip = np.sign((Bg * dV).sum(-1).mean()); Bg *= -flip       # +G = up in the image
tn = np.stack([(Nh * Tg).sum(-1), (Nh * Bg).sum(-1), (Nh * Ng).sum(-1)], -1); tn = ndi.zoom(tn, (4, 4, 1), order=1)
print('macro slope', np.abs(tn[..., :2]).mean())
hs = np.linalg.norm((Q - np.stack([np.full(Q.shape[:2], cx[0]), Q[..., 1], np.zeros(Q.shape[:2])], -1)), axis=-1) * 1000
cavm = np.clip(1 + (hs - ndi.gaussian_filter(hs, (14, 24), mode=('nearest', 'wrap'))) * .22, .35, 1.0)
cavm = ndi.zoom(cavm, 4, order=1)

# ---------- fabric detail (mm)
wu, wv = 330., 700.                                       # approximate cloth size in mm
v, u = np.mgrid[0:RES, 0:RES].astype(np.float32); u = (u + .5) / RES * wu; v = (v + .5) / RES * wv
sm = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
pu, pv = wu / 300, 1.25                                   # ripstop twill
tw = ((u / pu + v / pv) % 1); twill = np.sin(np.pi * tw) * (.7 + .3 * np.sin(2 * np.pi * v / pv * 1.0 - 2 * np.pi * u / pu))
rip = np.maximum(sm(.5, .2, np.abs((u % (wu / 44)) - .6)), sm(.5, .2, np.abs((v % 7.5) - .6)))
H = twill * .11 + rip * .13; st_ = np.zeros_like(H)
def seam(d, al):
    global H, st_
    on = sm(.55, .45, np.abs((al / 2.8) % 1 - .5) * 1.5); t = np.sqrt(np.clip(1 - (d / .4) ** 2, 0, 1)) * on
    H += .3 * t - .3 * np.exp(-(d / .7) ** 2); st_ = np.maximum(st_, sm(.2, .6, t))
H += 1.3 * sm(26, 25, v); H -= .5 * np.exp(-((v - 26.2) / .5) ** 2)      # cuff hem
for d in (2.5, 23.5): seam(np.abs(v - d), u)
us = wu * .75                                             # underside felled seam
H += .9 * sm(5.2, 4.6, np.abs(u - us)); 
for d in (-3.6, 3.6): seam(np.where(v > 26, np.abs(u - us - d), 9), v)
low = lambda s, sd: (lambda a: a / a.std())(ndi.zoom(ndi.gaussian_filter(np.random.default_rng(sd).standard_normal((512, 512)), s, mode='wrap'), 8, order=1))
dirt = low(20, 1) * .6 + low(4, 2) * .4
gy, gx = np.gradient(H); gx *= RES / wu; gy *= RES / wv
n = np.stack([tn[..., 0] / np.maximum(tn[..., 2], .2) - gx, tn[..., 1] / np.maximum(tn[..., 2], .2) + gy, np.ones_like(gx)], -1); n /= np.linalg.norm(n, axis=-1, keepdims=True)
hgh = np.clip((ndi.zoom(hs, 4, order=1) - ndi.zoom(ndi.gaussian_filter(hs, (14, 24), mode=('nearest', 'wrap')), 4, order=1)) * .4, 0, 1)
alb = np.clip((.0125 + .007 * twill + .004 * rip + .015 * st_) * (1 + .13 * dirt + .45 * hgh), 0, 1)
srgb = 1.055 * alb ** (1 / 2.4) - .055
save = lambda nme, a, q: Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype(np.uint8)).save(os.path.join(OUT, nme), quality=q, subsampling=0)
save('sleeve_normal.jpg', n * .5 + .5, 92); save('sleeve_albedo.jpg', np.stack([srgb, srgb, srgb * 1.03], -1), 90)
cav = cavm * np.clip(.8 + H * .6, .5, 1)
save('sleeve_orm.jpg', np.stack([cav, np.clip(.9 + .03 * dirt - .06 * hgh, 0, 1), cav * 0], -1), 90)
np.savez(os.path.join(WORK, 'sleeve.npz'), G=gm)
