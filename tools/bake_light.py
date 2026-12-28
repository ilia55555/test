"""Sun shadow + sky visibility of the terrain and the tiling detail texture. python3 tools/bake_light.py"""
import gzip, numpy as np
from PIL import Image
N, C = 2048, 20.
SUN = np.array([-.62, .30, -.77]); SUN /= np.linalg.norm(SUN)  # keep equal to World.SUN
h = np.maximum(np.frombuffer(gzip.open('terrain/height.bin').read(), 'f4').reshape(N, N), 0)
def shift(a, dx, dz):  # a sampled at (x+dx, z+dz), bilinear, clamped
    ix, iz = int(np.floor(dx)), int(np.floor(dz)); u, v = dx-ix, dz-iz; I = np.arange(N)
    g = lambda i, j: a[np.clip(I+j, 0, N-1)][:, np.clip(I+i, 0, N-1)]
    return (g(ix, iz)*(1-u)+g(ix+1, iz)*u)*(1-v)+(g(ix, iz+1)*(1-u)+g(ix+1, iz+1)*u)*v
flat = np.hypot(SUN[0], SUN[2]); lit = np.full((N, N), 1., 'f4'); d = 1.
while d*C*SUN[1]/flat < 2500:
    top = shift(h, SUN[0]/flat*d, SUN[2]/flat*d); lit = np.minimum(lit, .5 + (h + d*C*SUN[1]/flat - top)/(d*C*.022+4)); d *= 1.02; d += .6
lit = np.clip(lit, 0, 1); vis = np.zeros((N, N), 'f4')
for a in np.arange(8)*np.pi/4 + .2:
    m = np.zeros((N, N), 'f4')
    for r in (1.5, 4, 9, 20, 45): m = np.maximum(m, (shift(h, np.cos(a)*r, np.sin(a)*r)-h)/(r*C))
    vis += 1 - m/np.sqrt(1+m*m)
Image.fromarray(np.dstack([lit*255, vis/8*255]).astype('u1'), 'LA').save('terrain/light.png.bin', 'PNG', optimize=True)

rng = np.random.default_rng(2)
def norm(a): return (a-a.min())/(a.max()-a.min())
def fbm(n, beta, lo=1., hi=1e9, dim=2):
    f = np.sqrt(sum(np.meshgrid(*[np.fft.fftfreq(n)**2*n*n]*dim, indexing='ij'))); f[(0,)*dim] = 1
    F = np.fft.fftn(rng.standard_normal((n,)*dim))/f**beta; F[(f < lo) | (f > hi)] = 0; F[(0,)*dim] = 0; a = np.fft.ifftn(F).real; return a/a.std()
n = 1024
rock = norm(np.clip(-np.abs(fbm(n, 1.55, 2))*1.1 - np.abs(fbm(n, 1.5, 5))*.5 + .5*fbm(n, 1.1, 20), -3, 1.2))
soft = norm(np.clip(fbm(n, 1.75), -2.4, 2.4)); grain = norm(np.clip(fbm(n, .75, 8), -3, 3)); wav = norm(np.clip(fbm(n, 1.35, 5, 260), -3, 3))
Image.fromarray((np.dstack([rock, soft, grain, wav])*255).astype('u1'), 'RGBA').save('terrain/detail.png.bin', 'PNG')
