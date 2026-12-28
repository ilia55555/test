"""Tiling 3D cloud noise: R broad billows, G fine wisps. python3 tools/bake_cloud.py"""
import gzip, numpy as np
rng = np.random.default_rng(2)
def worley(n, cells, dim):  # tiling distance to the nearest point
    ax = (np.arange(n)+.5)/n*cells; G = np.stack(np.meshgrid(*[ax]*dim, indexing='ij'), -1); base = np.floor(G); P = rng.random((cells,)*dim+(dim,)); best = np.full((n,)*dim, 9.)
    for o in np.ndindex(*(3,)*dim):
        c = base+np.array(o)-1; p = P[tuple((c[..., k] % cells).astype(int) for k in range(dim))]; best = np.minimum(best, ((c+p-G)**2).sum(-1))
    return np.sqrt(best)
m = 64
def blur(a, s):  # remove what a 64-cell grid cannot show, otherwise the cells become visible in the sky
    f2 = sum(np.meshgrid(*[np.fft.fftfreq(m)**2]*3, indexing='ij')); return np.fft.ifftn(np.fft.fftn(a)*np.exp(-2*np.pi**2*s*s*f2)).real
def norm(a): lo, hi = np.percentile(a, .5), np.percentile(a, 99.5); return np.clip((a-lo)/(hi-lo), 0, 1)
w = [np.clip(1.05-worley(m, c, 3), 0, 1) for c in (4, 8, 12)]
r = norm(blur(w[0]*.68 + w[1]*.32, 1.5)); g = norm(blur(w[0]*.4 + w[1]*.35 + w[2]*.25, 1.1))
open('terrain/cloud.bin', 'wb').write(gzip.compress((np.stack([r, g], -1)*255).round().astype('u1').tobytes(), 9))
