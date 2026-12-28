"""Synthesises every sound of the game: python3 tools/make_audio.py"""
import numpy as np, wave
R = 32000; rng = np.random.default_rng(4)
def filt(x, lo, hi, loop=False, slope=2.):  # band pass in the frequency domain; loops stay seamless
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1/R) + 1e-6
    return np.fft.irfft(X / (1 + (lo/f)**(2*slope))**.5 / (1 + (f/hi)**(2*slope))**.5, len(x))
def noise(s): return rng.standard_normal(int(R*s))
def t(s): return np.arange(int(R*s))/R
def n(x): return x/np.abs(x).max()
def save(name, x, vol=.9):
    x = np.clip(n(x)*vol, -1, 1); w = wave.open(f'audio/{name}.wav', 'wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(R); w.writeframes((x*32767).astype('<i2').tobytes()); w.close()
def tone(f, s): return np.sin(2*np.pi*np.round(f*s)/s*t(s))
S = 4.  # loops
save('engine', n(filt(noise(S), 60, 420))*.8 + n(filt(noise(S), 900, 2600))*.25 + sum(tone(f, S)*a for f, a in [(98, .12), (147, .07), (2150, .03), (3225, .018)]))
am = 1 + .5*n(filt(noise(S), .5, 22)); save('burner', n(filt(noise(S), 25, 190)*am) + .35*n(filt(noise(S), 200, 1400)*am**3))
save('wind', filt(noise(S), 350, 1500)*(1+.35*n(filt(noise(S), .2, 3))))
g = np.zeros(int(R*.2)); e = t(.2)
save('gun', n(filt(noise(.2), 90, 3000)*np.exp(-e*26)) + .8*np.sin(2*np.pi*78*e*np.exp(-e*4))*np.exp(-e*22))
e = t(2.2); save('launch', filt(noise(2.2), 140, 3800)*(np.exp(-e*1.9)*np.minimum(1, e*40)) + .5*filt(noise(2.2), 40, 220)*np.exp(-e*1.3))
e = t(3.4); save('boom', n(filt(noise(3.4), 22, 260)*np.exp(-e*1.7)*np.minimum(1, e*150)) + .5*n(filt(noise(3.4), 300, 5000)*np.exp(-e*11)) + .5*np.sin(2*np.pi*(34+40*np.exp(-e*7))*e)*np.exp(-e*2.6))
e = t(.45); save('hit', n(filt(noise(.45), 200, 5200)*np.exp(-e*17)) + .6*np.sin(2*np.pi*(410*e))*np.exp(-e*20))
e = t(.7); save('flare', filt(noise(.7), 700, 6500)*np.exp(-e*6)*np.minimum(1, e*90))
def beep(name, fs, s, vol): e = t(s); x = sum(np.sin(2*np.pi*f*e) for f in fs)*np.minimum(1, np.minimum(e, s-e)*250); save(name, x, vol)
beep('tick', [1250], .05, .5); beep('lock', [1480, 2960], .09, .5)
beep('locked', [np.round(1760)], 1., .4)
e = t(.24); save('missile', np.sign(np.sin(2*np.pi*np.where(e < .12, 980, 760)*e))*np.minimum(1, np.minimum(e, .24-e)*300), .42)
e = t(.5); save('pull', sum(np.sin(2*np.pi*f*e) for f in (620, 930))*(np.sin(2*np.pi*8*e) > -.2)*np.minimum(1, (.5-e)*50), .5)
e = t(1.1); br = lambda a, b, lo, hi: filt(noise(1.1), lo, hi)*np.clip(np.minimum((e-a)*9, (b-e)*5), 0, 1); save('breath', n(br(.02, .38, 700, 1700)) + 1.1*n(br(.46, 1.0, 380, 1200)))
e = t(.6); b = lambda a: np.where(e > a, np.sin(2*np.pi*(46+26*np.exp(-np.maximum(e-a, 0)*22))*(e-a))*np.exp(-np.maximum(e-a, 0)*15), 0); save('heart', b(0)+.7*b(.21))
e = t(1.2); save('good', sum(np.where(e > d, np.sin(2*np.pi*f*(e-d))*np.exp(-np.maximum(e-d, 0)*5), 0) for f, d in ((523, 0), (659, .12), (784, .24), (1046, .36))), .5)
