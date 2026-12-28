"""Packs the baked terrain for the game: python3 tools/pack_terrain.py <bake dir>"""
import gzip, sys, numpy as np
from PIL import Image
d = sys.argv[1]
raw = open(d + '/h2.f32', 'rb').read()
open('terrain/height.bin', 'wb').write(gzip.compress(raw, 9))
Image.frombytes('RGBA', (2048, 2048), open(d + '/m.rgba', 'rb').read()).save('terrain/masks.png.bin', 'PNG', optimize=True)
h = np.frombuffer(raw, 'f4').reshape(2048, 2048)  # preview with simple shading
gz, gx = np.gradient(h, 20.); s = np.clip((gx*.6+gz*.6+.7)/np.sqrt(1+gx**2+gz**2), 0, 1)
im = np.where((h < 0)[..., None], np.array([40, 80, 120]), (s[..., None]*np.array([210, 205, 190]))).astype('u1')
Image.fromarray(im).save(d + '/preview.png'); Image.fromarray(im[700:1350, 700:1350]).save(d + '/crop.png')
