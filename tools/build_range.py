"""Target face, bullet hole / flash textures and synthesised sounds. Usage: python tools/build_range.py"""
import os, wave
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
from scipy import ndimage as ndi
from scipy.signal import butter, sosfilt
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets'); rng = np.random.default_rng(5)

# ---- target: 0.8 m sheet, ring radius 0.35 m, ten rings of 35 mm (same numbers as shooting_target.gd)
N = 2048; px = N / .8; im = Image.new('RGB', (N, N), (226, 220, 205)); d = ImageDraw.Draw(im); f = ImageFont.load_default(46)
for ring in range(1, 11):
    r = (11 - ring) * .035 * px; black = ring >= 7; c = (24, 24, 25) if black else (226, 220, 205); line = (215, 210, 198) if ring > 7 else (24, 24, 25)
    d.ellipse([N / 2 - r, N / 2 - r, N / 2 + r, N / 2 + r], fill=c, outline=line, width=4)
for ring in range(1, 10):
    r = (10.5 - ring) * .035 * px; col = (215, 210, 198) if ring >= 7 else (24, 24, 25)
    for x, y in ((r, 0), (-r, 0), (0, r), (0, -r)): d.text((N / 2 + x, N / 2 + y), str(ring), fill=col, font=f, anchor='mm')
r = .0175 * px; d.ellipse([N / 2 - r, N / 2 - r, N / 2 + r, N / 2 + r], fill=(176, 32, 26))
a = np.asarray(im).astype(float); n = ndi.gaussian_filter(rng.standard_normal((N, N)), 1.2); m = ndi.gaussian_filter(rng.standard_normal((N, N)), 60)
a *= (1 + .012 * n / n.std() + .025 * m / m.std())[..., None]
Image.fromarray(a.clip(0, 255).astype('u1')).save(R + '/range/target.jpg', quality=92)

# ---- bullet holes and muzzle flash (RGBA)
M = 256; y, x = np.mgrid[:M, :M] / (M - 1) * 2 - 1; rad = np.hypot(x, y); an = np.arctan2(y, x)
def wob(k, s): p = np.convolve(np.tile(rng.standard_normal(k), 3), [.25, .5, .25], 'same'); return s * np.interp((an + np.pi) / (2 * np.pi) * k + k, np.arange(3 * k), p)
def save(name, rgb, al): Image.fromarray((np.dstack([np.broadcast_to(rgb, (M, M, 3)) if np.ndim(rgb) == 1 else rgb, al.clip(0, 1)[..., None]]) * 255).clip(0, 255).astype('u1')).save(f'{R}/range/{name}.png')
core = rad < .34 + wob(28, .025); torn = rad < .52 + wob(40, .09)
save('hole_paper', np.where(core[..., None], .015, np.array([.80, .77, .70]) * (.75 + .5 * (rad[..., None] - .3))), ndi.gaussian_filter(torn.astype(float), 1))
core = rad < .26 + wob(18, .04); chip = np.clip(1.5 - rad / (.62 + wob(22, .12)) * 1.5, 0, 1)
save('hole_wall', np.where(core[..., None], .03, .36 + .10 * ndi.gaussian_filter(rng.standard_normal((M, M)), 2)[..., None] * 6), np.maximum(core, chip * .9))
star = np.clip(1 - rad / (.45 + .38 * np.abs(np.cos(an * 2.5 + .4)) ** 3 + wob(30, .05)), 0, 1)
save('flash', np.dstack([np.ones((M, M)), .55 + .45 * star, .18 + .8 * star ** 2]), star ** .8)

# ---- sounds (mono, 44.1 kHz)
SR = 44100
def bp(x, lo, hi): return sosfilt(butter(2, [lo, hi], 'band', fs=SR, output='sos'), x)
def lp(x, hi): return sosfilt(butter(2, hi, 'low', fs=SR, output='sos'), x)
def t_(s): return np.arange(int(SR * s)) / SR
def noise(t): return rng.standard_normal(len(t))
def out(name, x, peak):
    x = np.tanh(x / np.abs(x).max() * 1.6); x = x / np.abs(x).max() * peak; k = min(400, len(x) // 4); x[-k:] *= np.linspace(1, 0, k)
    w = wave.open(f'{R}/sounds/{name}.wav', 'wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((x * 32767).astype('<i2').tobytes()); w.close()
def click(t, at, f0, dec, g): u = np.clip(t - at, 0, None); return (t >= at) * g * np.exp(-u / dec) * (np.sin(2 * np.pi * f0 * u) + .6 * np.sin(2 * np.pi * f0 * 1.73 * u))
bolt = lambda t: click(t, .018, 2300, .006, .5) + click(t, .055, 1700, .009, .45)
t = t_(1.1); crack = noise(t) * np.exp(-t / .012); body = lp(noise(t), 1400) * np.exp(-t / .07) * 2.2; thump = np.sin(2 * np.pi * (52 * t + 3.2 * (1 - np.exp(-t / .03)))) * np.exp(-t / .09) * 1.5
tail = lp(noise(t), 700) * np.exp(-t / .30) * .55 * np.clip(t / .03, 0, 1)
out('shot', crack + body + thump + tail + .15 * bolt(t), .95)
t = t_(.40); out('shot_suppressed', bp(noise(t), 250, 2600) * np.exp(-t / .022) * 1.6 + lp(noise(t), 500) * np.exp(-t / .06) * .9 + np.sin(2 * np.pi * 85 * t) * np.exp(-t / .035) * .5 + .40 * bolt(t), .50)
t = t_(.18); out('hit_paper', bp(noise(t), 900, 5000) * np.exp(-t / .010) + np.sin(2 * np.pi * 240 * t) * np.exp(-t / .03) * .5, .5)
t = t_(.25); out('hit_wall', bp(noise(t), 500, 3500) * np.exp(-t / .02) + bp(noise(t), 1500, 6000) * np.exp(-t / .07) * .25, .5)
t = t_(.45); out('casing', sum(click(t, a, f, .03, g) for a, f, g in ((0, 4300, 1), (.11, 4700, .6), (.18, 4450, .35), (.22, 4800, .2))), .22)
for i in (1, 2): t = t_(.16); out(f'step{i}', lp(noise(t), 420 + 90 * i) * np.exp(-t / .03) + bp(noise(t), 1500, 4500) * np.exp(-t / .02) * .10, .30)
t = t_(.10); out('dry', click(t, 0, 2600, .006, 1) + bp(noise(t), 2000, 6000) * np.exp(-t / .004) * .4, .25)
scrape = lambda t, a, d: (t >= a) * bp(noise(t), 1200, 5200) * np.sin(np.pi * np.clip((t - a) / d, 0, 1)) * .35
t = t_(.28); out('mag_out', click(t, .01, 1500, .008, .8) + scrape(t, .04, .16), .35)
t = t_(.30); out('mag_in', scrape(t, 0, .09) + click(t, .10, 900, .014, 1.2) + click(t, .115, 2100, .007, .7), .45)
t = t_(.28); out('bolt', click(t, .005, 1900, .006, .5) + scrape(t, .02, .05) + click(t, .07, 1100, .016, 1.3) + click(t, .08, 2700, .008, .6), .50)
t = t_(.30); out('thread', scrape(t, 0, .28) * .8, .16)
t = t_(.22); out('hit_body', lp(noise(t), 600) * np.exp(-t / .03) * 1.4 + bp(noise(t), 900, 2600) * np.exp(-t / .012) * .5, .55)
t = t_(.20); out('whiz', bp(noise(t), 1800, 7000) * np.exp(-((t - .035) / .018) ** 2) + np.exp(-t / .004) * noise(t) * .9, .45)
t = t_(.55); out('hit_metal', click(t, 0, 1180, .10, 1) + click(t, 0, 2710, .05, .6) + bp(noise(t), 2000, 8000) * np.exp(-t / .008) * .8, .45)
t = t_(.35); out('popup', bp(noise(t), 300, 1500) * np.sin(np.pi * np.clip(t / .3, 0, 1)) * .35 + click(t, .28, 520, .03, 1), .40)

# ---- pop-up targets: cardboard with a gunman, white with a person holding the hands up
W, H = 512, 1024
def person(d, col, hands):
    d.ellipse([206, 60, 306, 190], fill=col); d.rectangle([232, 170, 280, 230], fill=col)
    d.polygon([(150, 235), (362, 235), (380, 300), (350, 560), (162, 560), (132, 300)], fill=col)
    d.polygon([(162, 550), (350, 550), (372, 1010), (276, 1010), (256, 650), (236, 1010), (140, 1010)], fill=col)
    if hands:
        for g in (-1, 1): X = lambda x: 256 + g * x; d.line([(X(105), 262), (X(190), 330), (X(205), 130)], fill=col, width=52, joint='curve'); d.ellipse([X(205) - 34, 70, X(205) + 34, 150], fill=col)
    else:
        d.line([(145, 265), (100, 400), (236, 390)], fill=col, width=56, joint='curve'); d.line([(367, 265), (410, 380), (330, 372)], fill=col, width=56, joint='curve')
def target(name, paper, ink, hands):
    im = Image.new('RGB', (W, H), paper); d = ImageDraw.Draw(im); person(d, ink, hands)
    if hands: d.ellipse([196, 330, 316, 450], fill=(40, 120, 70)); d.rectangle([246, 350, 266, 430], fill=(235, 235, 230)); d.rectangle([216, 380, 296, 400], fill=(235, 235, 230))
    else:
        d.line([(120, 362), (440, 362)], fill=(8, 8, 8), width=26); d.polygon([(250, 370), (285, 370), (300, 450), (268, 455)], fill=(8, 8, 8)); d.rectangle([216, 100, 296, 122], fill=(150, 30, 26))
        d.ellipse([196, 290, 316, 410], outline=(150, 145, 135), width=4); d.ellipse([222, 316, 290, 384], outline=(150, 145, 135), width=4)
    a = np.asarray(im.filter(ImageFilter.GaussianBlur(1.2))).astype(float); n = ndi.gaussian_filter(rng.standard_normal((H, W)), 1.0); m = ndi.gaussian_filter(rng.standard_normal((H, W)), 40)
    a *= (1 + .03 * n / n.std() + .04 * m / m.std())[..., None]; Image.fromarray(a.clip(0, 255).astype('u1')).save(f'{R}/range/{name}.jpg', quality=90)
target('hostile', (168, 128, 84), (44, 42, 40), False); target('civil', (222, 220, 212), (70, 92, 120), True)
