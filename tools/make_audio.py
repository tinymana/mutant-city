#!/usr/bin/env python3
"""Makes every sound and song in Mutant City from scratch (no samples, nothing licensed).
Run from the project folder:  python3 tools/make_audio.py      Needs numpy, scipy, ffmpeg."""
import os, subprocess, sys, wave
import numpy as np
from scipy.signal import butter, lfilter, sosfilt

SR = 44100
rng = np.random.default_rng(7)
HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")

# --- Building blocks ---------------------------------------------------------------
def T(d): return np.arange(int(SR * d)) / SR
def noise(d): return rng.uniform(-1, 1, int(SR * d))
def filt(x, kind, f, q=2):
    f = np.clip(np.asarray(f, float) / (SR / 2), 1e-4, 0.99)
    return sosfilt(butter(q, f, kind, output="sos"), x)
def lp(x, f): return filt(x, "low", f)
def hp(x, f): return filt(x, "high", f)
def bp(x, a, b): return filt(x, "band", [a, b])
def env(n, a=0.002, k=6.0):
    t = np.arange(n) / SR
    return np.minimum(1, t / max(a, 1e-4)) * np.exp(-k * t)
def sweep(f0, f1, d, k=5.0):
    """Sine gliding from f0 to f1."""
    t = T(d); f = f1 + (f0 - f1) * np.exp(-k * t)
    return np.sin(2 * np.pi * np.cumsum(f) / SR)
def saw(f, d, det=0.0):
    t = T(d); f = f * (1 + det)
    return 2 * ((t * f) % 1) - 1
def sq(f, d, w=0.5): return np.where((T(d) * f) % 1 < w, 1.0, -1.0)
def tri(f, d): return 2 * np.abs(2 * ((T(d) * f) % 1) - 1) - 1
def drive(x, g): return np.tanh(x * g) / np.tanh(g)
def mix(*parts):
    n = max(int(o * SR) + len(x) for o, x in parts); out = np.zeros(n)
    for o, x in parts:
        i = int(o * SR); out[i:i + len(x)] += x
    return out
def E(x, a=0.002, k=6.0, g=1.0): return x * env(len(x), a, k) * g
def verb(x, d=0.5, wet=0.25, lo=4500):
    ir = noise(d) * np.exp(-T(d) * 7 / d); ir = lp(ir, lo); ir /= np.sqrt(np.sum(ir ** 2))
    n = len(x) + len(ir) - 1; m = 1 << (n - 1).bit_length()
    w = np.fft.irfft(np.fft.rfft(x, m) * np.fft.rfft(ir, m), m)[:n]
    out = w * wet; out[:len(x)] += x
    return out
def modsweep(x, f0, f1, wide=0.6, steps=48):
    """Band-pass noise whose center slides: whooshes."""
    n = len(x); out = np.zeros(n); s = n // steps + 1; w = np.hanning(2 * s)
    for i in range(steps + 1):
        a = (i - 1) * s; b = a + 2 * s; lo, hi = max(a, 0), min(b, n)
        if hi <= lo: continue
        f = f0 * (f1 / f0) ** (i / steps)
        out[lo:hi] += bp(x[lo:hi], f * (1 - wide / 2), min(f * (1 + wide), 18000)) * w[lo - a:hi - a]
    return out

def save(name, x, folder="sfx", peak=0.85, q="4"):
    x = np.asarray(x, float)
    if folder == "sfx":
        n = min(400, len(x)); x[-n:] *= np.linspace(1, 0, n)
    x = x / max(1e-6, np.max(np.abs(x))) * peak
    ch = 2 if x.ndim == 2 else 1
    raw = (x * 32767).astype("<i2")
    wavp = f"/tmp/mc_{name}.wav"
    with wave.open(wavp, "wb") as w:
        w.setnchannels(ch); w.setsampwidth(2); w.setframerate(SR); w.writeframes(raw.tobytes())
    out = os.path.join(HERE, folder, name + ".ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wavp, "-c:a", "libvorbis", "-q:a", q, out], check=True)
    os.remove(wavp)

# --- Sound effects -----------------------------------------------------------------
def thump(f0=160, f1=45, d=0.3, k=9): return E(sweep(f0, f1, d, 22), 0.001, k)
def rumble(d, k=3.0, f=160): return E(lp(noise(d), f) * 3, 0.01, k)
def debris(d, n, lo=300, hi=2600):
    out = np.zeros(int(SR * d))
    for _ in range(n):
        s = E(bp(noise(0.05 + rng.random() * 0.06), lo + rng.random() * 400, lo + 600 + rng.random() * hi), 0.001, 45 + rng.random() * 40, rng.random())
        i = int((rng.random() ** 1.7) * (len(out) - len(s))); out[i:i + len(s)] += s
    return out
def chime(notes, gap, d=0.5, k=6, wave_=np.sin):
    return mix(*[(i * gap, E(sum(np.sin(2 * np.pi * n * h * T(d)) / h ** 1.6 for h in (1, 2, 3)), 0.002, k)) for i, n in enumerate(notes)])
def hz(m): return 440.0 * 2 ** ((m - 69) / 12)
def voice(f0, f1, d, form=(700, 1200, 2600), k=6, rough=0.0):
    """A cartoon grunt: a buzzy throat through three vowel resonances."""
    t = T(d); f = f1 + (f0 - f1) * np.exp(-5 * t); f *= 1 + rough * lp(rng.normal(0, 1, len(t)), 60) * 6
    src = 2 * ((np.cumsum(f) / SR) % 1) - 1 + noise(d) * 0.12
    return E(sum(bp(src, c * 0.85, c * 1.18) * g for c, g in zip(form, (1, 0.6, 0.3))), 0.012, k)

def sfx():
    for i in range(3):
        p = 1 + i * 0.09
        save(f"punch{i+1}", drive(mix((0, thump(190 * p, 55, 0.22, 15)), (0, E(bp(noise(0.09), 700 * p, 3800), 0.001, 48, 1.1))), 2.2))
    save("punch_big", verb(drive(mix((0, thump(170, 38, 0.5, 8) * 1.3), (0, E(bp(noise(0.16), 400, 3000), 0.001, 26, 1.2)), (0.02, debris(0.3, 10) * 0.4)), 2.5), 0.4, 0.2))
    save("swing", modsweep(noise(0.22), 500, 2600) * np.hanning(int(SR * 0.22)))
    save("whoosh", modsweep(noise(0.5), 300, 2200) * np.hanning(int(SR * 0.5)))
    save("fire_shot", mix((0, modsweep(noise(0.42), 1800, 350) * env(int(SR * 0.42), 0.02, 7) * 2), (0, E(sweep(320, 90, 0.3), 0.004, 12, 0.7))))
    save("fire_cone", mix((0, lp(noise(0.75), 1500) * np.hanning(int(SR * 0.75)) * 2.2), (0, bp(noise(0.75), 90, 400) * np.hanning(int(SR * 0.75)) * 3)))
    save("ice_shot", mix((0, E(modsweep(noise(0.3), 3000, 7000), 0.004, 12, 1.4)), (0.0, E(np.sin(2 * np.pi * 1900 * T(0.3)) + np.sin(2 * np.pi * 2837 * T(0.3)), 0.001, 16, 0.35))))
    save("ice_break", verb(mix(*[(rng.random() * 0.14, E(np.sin(2 * np.pi * (1800 + rng.random() * 4800) * T(0.25)), 0.001, 22 + rng.random() * 20, 0.35)) for _ in range(16)], (0, E(hp(noise(0.25), 3000), 0.001, 22, 0.8))), 0.5, 0.3, 9000))
    save("water", verb(mix((0, E(modsweep(noise(0.7), 900, 350), 0.02, 5, 2)), (0.05, debris(0.6, 26, 500, 1800) * 0.7)), 0.4, 0.2))
    save("gravity", mix((0, sweep(70, 210, 0.9, 2) * np.hanning(int(SR * 0.9))), (0, np.sin(2 * np.pi * 55 * T(0.9) + 6 * np.sin(2 * np.pi * 9 * T(0.9))) * np.hanning(int(SR * 0.9)) * 0.7)))
    save("kinetic", verb(drive(mix((0, thump(260, 40, 0.55, 7) * 1.3), (0, E(sq(110, 0.2, 0.3), 0.001, 20, 0.3)), (0, E(bp(noise(0.2), 900, 5000), 0.001, 22, 0.7))), 2), 0.5, 0.25))
    z = noise(0.45) * (rng.random(int(SR * 0.45)) > 0.6); buzz = saw(58, 0.45) * (lp(noise(0.45), 40) * 14)
    save("zap", drive(mix((0, E(hp(z, 1800), 0.001, 9)), (0, E(bp(buzz, 200, 5000), 0.001, 8, 0.8))), 2.5))
    save("thunder", verb(mix((0, E(hp(noise(0.3), 1200), 0.001, 14, 1.3)), (0.03, rumble(1.8, 2.4, 240) * 1.6), (0, thump(130, 30, 0.7, 5))), 1.2, 0.35, 2000))
    save("sonic", verb(mix(*[(i * 0.05, E(sweep(900 + i * 160, 240, 0.45, 6), 0.004, 8, 0.6)) for i in range(4)]), 0.5, 0.35))
    for i in range(2):
        save(f"boom{i+1}", verb(drive(mix((0, thump(120 - i * 20, 28, 1.0, 4.2) * 1.5), (0, E(lp(noise(1.2), 2400 - i * 700), 0.001, 5, 1.5)), (0.1, debris(1.2, 34) * 0.45), (0, rumble(1.5, 2.5) * 0.8)), 2.6), 1.0, 0.25, 2600))
    for i in range(3):
        save(f"crumble{i+1}", mix((0, thump(110 + 20 * i, 50, 0.2, 14) * 0.8), (0, debris(0.7, 30 + i * 8, 180, 1500)), (0, E(bp(noise(0.3), 200, 1400), 0.002, 14, 0.9))))
    save("collapse", verb(mix((0, rumble(3.2, 1.1, 140) * 1.7), (0, debris(3.0, 150, 140, 1300) * 0.9), *[(0.35 * i + rng.random() * 0.1, thump(95, 32, 0.5, 7) * (1.1 - i * 0.12)) for i in range(7)], (0, E(lp(noise(2.6), 900), 0.2, 1.5, 0.8))), 1.2, 0.3, 1800))
    for i in range(2):
        save(f"glass{i+1}", mix((0, E(hp(noise(0.12), 3500), 0.001, 35, 1.2)), *[(0.01 + rng.random() ** 2 * 0.5, E(np.sin(2 * np.pi * (2400 + rng.random() * 5200) * T(0.18)), 0.001, 32, 0.4 * rng.random() + 0.1)) for _ in range(26)]))
    metal = lambda b, d, k: E(sum(np.sin(2 * np.pi * b * r * T(d) + r) / (1 + i * 0.35) for i, r in enumerate((1, 2.76, 5.4, 8.93, 3.61))), 0.001, k)
    save("clang", mix((0, metal(310, 0.7, 8)), (0, E(noise(0.03), 0.001, 90, 0.8))))
    save("crash", verb(drive(mix((0, thump(120, 40, 0.4, 9)), (0, metal(190, 0.8, 7) * 0.5), (0, E(bp(noise(0.5), 400, 5500), 0.001, 9)), (0.05, debris(0.7, 24, 900, 4200) * 0.6)), 2.2), 0.5, 0.2))
    save("creak", bp(saw(70, 1.0) * (1 + 0.5 * np.sin(2 * np.pi * (7 + 9 * T(1.0)) * T(1.0))), 300, 1400) * np.hanning(int(SR)) )
    save("jump", mix((0, modsweep(noise(0.2), 400, 1500) * np.hanning(int(SR * 0.2)) * 0.8), (0, E(sweep(180, 380, 0.16, 8), 0.005, 14, 0.4))))
    save("leap", mix((0, modsweep(noise(0.6), 250, 2600) * np.hanning(int(SR * 0.6)) * 1.5), (0, thump(130, 45, 0.3, 11))))
    save("land", mix((0, thump(110, 45, 0.18, 20)), (0, E(bp(noise(0.08), 200, 1600), 0.001, 42, 0.6))))
    save("land_big", verb(drive(mix((0, thump(110, 28, 0.8, 5) * 1.5), (0, debris(0.8, 30, 180, 1300) * 0.7), (0, E(lp(noise(0.4), 1300), 0.001, 11))), 2.2), 0.5, 0.2, 2200))
    for i in range(4):
        save(f"step{i+1}", mix((0, thump(95 + i * 9, 60, 0.07, 45) * 0.8), (0.004, E(bp(noise(0.05), 500 + i * 130, 2600 + i * 250), 0.001, 75, 0.7))))
    save("dash", modsweep(noise(0.34), 2600, 500) * np.hanning(int(SR * 0.34)))
    save("teleport", verb(mix((0, E(sweep(1500, 180, 0.25, 12), 0.002, 9, 0.7)), (0.12, E(sweep(180, 1600, 0.25, 9), 0.01, 9, 0.6)), (0, E(hp(noise(0.3), 2500), 0.003, 14, 0.5))), 0.4, 0.3))
    save("sonicboom", verb(mix((0, thump(90, 24, 1.1, 4) * 1.6), (0, E(noise(0.09), 0.001, 40)), (0.09, E(noise(0.09), 0.001, 40, 0.7)), (0, rumble(1.6, 2.4) )), 1.2, 0.35, 2000))
    save("click", mix((0, E(tri(880, 0.05), 0.001, 80)), (0, E(noise(0.012), 0.001, 200, 0.3))))
    save("open", chime([hz(67), hz(74)], 0.05, 0.25, 13))
    save("coin", chime([hz(88), hz(93)], 0.07, 0.4, 9))
    save("pickup", chime([hz(72), hz(76), hz(79)], 0.05, 0.3, 11))
    save("loot", verb(chime([hz(79), hz(83), hz(86), hz(91)], 0.06, 0.6, 6), 0.7, 0.35, 8000))
    save("fixed", verb(chime([hz(67), hz(71), hz(74)], 0.08, 0.5, 7), 0.5, 0.25))
    save("deny", mix((0, E(sq(155, 0.11), 0.002, 14, 0.6)), (0.12, E(sq(116, 0.2), 0.002, 10, 0.6))))
    save("alert", mix(*[(i * 0.17, E(lp(sq(hz(76 if i % 2 == 0 else 71), 0.16), 3000), 0.004, 5, 0.6)) for i in range(4)]))
    save("cashout", mix((0, metal(880, 0.5, 10) * 0.5), (0.0, E(noise(0.05), 0.001, 60, 0.5)), (0.09, chime([hz(84), hz(88)], 0.06, 0.4, 9))))
    save("stamp", mix((0, thump(150, 60, 0.14, 24)), (0, E(bp(noise(0.05), 500, 2200), 0.001, 60, 0.9)), (0.05, E(hp(noise(0.1), 3000), 0.01, 40, 0.3))))
    brass = lambda m, d, k=2.5: E(lp(sum(saw(hz(m), d, x) for x in (-0.004, 0, 0.005)), 2600), 0.02, k, 0.5)
    save("levelup", verb(mix(*[(o, brass(m, d) + brass(m + 4, d) * 0.7 + brass(m + 7, d) * 0.7) for o, m, d in ((0, 60, 0.18), (0.16, 60, 0.18), (0.32, 65, 0.2), (0.5, 67, 0.9))], (0.5, E(hp(noise(0.9), 6000), 0.002, 4, 0.5)), (0.5, thump(120, 50, 0.3, 9))), 0.8, 0.3))
    save("win", verb(mix(*[(o, brass(m, d) + brass(m - 5, d) * 0.6) for o, m, d in ((0, 67, 0.15), (0.13, 67, 0.15), (0.26, 72, 0.8))], (0.26, E(hp(noise(0.8), 6000), 0.002, 5, 0.4))), 0.7, 0.3))
    save("lose", verb(mix(*[(i * 0.24, brass(m, 0.35, 3)) for i, m in enumerate((63, 62, 61))], (0.72, brass(60, 1.0, 2) * (1 + 0.25 * np.sin(2 * np.pi * 6 * T(1.0))))), 0.6, 0.25))
    save("siren", lp(sq(1, 1.6) * 0 + np.sign(np.sin(2 * np.pi * np.cumsum(np.where((T(1.6) * 2.5) % 1 < 0.5, 780, 560)) / SR)), 2400) * np.hanning(int(SR * 1.6)) ** 0.4)
    save("horn", lp(sq(392, 0.34) + sq(494, 0.34), 2600) * np.minimum(1, np.minimum(T(0.34) / 0.01, (0.34 - T(0.34)) / 0.03)))
    save("screech", bp(noise(0.6) * 0.3 + np.sin(2 * np.pi * np.cumsum(1500 - 500 * T(0.6) + 90 * rng.normal(0, 1, int(SR * 0.6))) / SR), 900, 4500) * np.hanning(int(SR * 0.6)))
    save("hammer", mix(*[(i * 0.19, metal(620, 0.16, 30) * 0.7 + thump(160, 80, 0.16, 30) * 0.8) for i in range(2)]))
    for i in range(3):
        f = (150, 190, 125)[i]
        save(f"oof{i+1}", voice(f * 1.25, f * 0.7, 0.26, ((560, 900, 2400), (650, 1100, 2500), (480, 820, 2300))[i], 9, 0.02))
    save("cheer", verb(sum(np.pad(voice(f, f * 1.3, 0.7, (720, 1250, 2700), 2.2, 0.03), (int(rng.random() * 2500), 0))[:int(SR * 0.68)] for f in (170, 210, 260, 310, 145)), 0.6, 0.35))
    save("bark", mix((0, voice(420, 260, 0.13, (900, 1700, 3000), 16, 0.05)), (0.2, voice(440, 270, 0.12, (900, 1700, 3000), 18, 0.05) * 0.8)))
    save("flap", mix(*[(i * 0.055 + rng.random() * 0.02, E(bp(noise(0.05), 500, 3200), 0.004, 50, 0.4 + rng.random() * 0.6)) for i in range(16)]))
    save("roar", verb(drive(mix((0, voice(95, 48, 2.0, (380, 760, 1900), 1.5, 0.09) * 2), (0, E(bp(noise(2.0), 120, 900), 0.15, 1.8, 0.8)), (0, sweep(70, 34, 2.0, 1.5) * np.hanning(int(SR * 2.0)))), 3), 1.4, 0.35, 2200))
    save("stomp", verb(mix((0, thump(75, 22, 1.0, 4.5) * 1.8), (0, rumble(1.2, 3.5, 120)), (0.03, debris(0.8, 26, 140, 900) * 0.5)), 0.9, 0.3, 1200))
    save("heal", verb(chime([hz(72), hz(77), hz(81), hz(84)], 0.09, 0.8, 4) * 0.8, 0.8, 0.45, 9000))
    save("shield", verb(mix((0, sweep(220, 660, 0.6, 3) * np.hanning(int(SR * 0.6))), (0, sweep(330, 990, 0.6, 3) * np.hanning(int(SR * 0.6)) * 0.5)), 0.6, 0.4))
    save("beep", E(np.sin(2 * np.pi * 1480 * T(0.09)), 0.002, 14))
    save("dig", mix((0, rumble(0.8, 2.5, 220) * 1.3), (0, debris(0.8, 40, 160, 900))))
    save("chant", verb(sum(voice(f, f, 0.9, (480, 800, 2300), 1.6, 0.01) for f in (110, 165, 220)), 0.9, 0.5))
    # Loops
    n = int(SR * 4); w = lp(noise(4.5), 700); fade = int(SR * 0.5)
    wind = w[:n].copy(); wind[:fade] = wind[:fade] * np.linspace(0, 1, fade) + w[n:n + fade] * np.linspace(1, 0, fade); save("wind", wind, peak=0.7)
    n = int(SR * 12); raw = lp(noise(13), 260) * 1.6 + bp(noise(13), 300, 900) * 0.25
    hum = raw[:n].copy(); hum[:SR] = hum[:SR] * np.linspace(0, 1, SR) + raw[n:n + SR] * np.linspace(1, 0, SR)
    for _ in range(7):
        i = int(rng.random() * (n - SR * 2.2)); d = 2.0; sw = modsweep(noise(d), 260, 520) * np.hanning(int(SR * d)) * (0.5 + rng.random() * 0.5); hum[i:i + len(sw)] += sw
    for _ in range(3):
        i = int(rng.random() * (n - SR)); h = lp(sq(330 + rng.random() * 120, 0.22), 900) * 0.05; hum[i:i + len(h)] += h
    save("city", hum, peak=0.6)

# --- Music -------------------------------------------------------------------------
class Song:
    def __init__(self, bpm, bars, swing=0.0):
        self.b = 60 / bpm; self.len = int(SR * self.b * 4 * bars); self.bars = bars; self.swing = swing
        self.buf = np.zeros((self.len, 2))
    def put(self, beat, x, g=1.0, pan=0.0):
        s = int(round(beat * 2)); off = self.swing * self.b * 0.5 if abs(beat * 2 - s) < 1e-6 and s % 2 == 1 else 0
        i = int((beat * self.b + off) * SR) % self.len
        l, r = g * np.sqrt((1 - pan) / 2) * 1.41, g * np.sqrt((1 + pan) / 2) * 1.41
        # Tails wrap round to the start, so the loop has no seam.
        while len(x):
            m = min(len(x), self.len - i); self.buf[i:i + m, 0] += x[:m] * l; self.buf[i:i + m, 1] += x[:m] * r; x = x[m:]; i = 0
    def done(self, name):
        x = self.buf; x = np.stack([drive(x[:, c] / np.max(np.abs(x)) * 1.5, 1.4) for c in (0, 1)], 1); save(name, x, "music", 0.8, "5")

def kick(): return E(sweep(150, 46, 0.32, 28), 0.001, 11) + E(noise(0.32), 0.0005, 300, 0.3)
def snare(): return E(bp(noise(0.22), 900, 7500), 0.001, 17, 0.9) + E(sweep(240, 175, 0.22), 0.001, 22, 0.6)
def hat(o=False): return E(hp(noise(0.25 if o else 0.06), 7500), 0.001, 14 if o else 60, 0.5)
def clap(): return mix(*[(i * 0.011, E(bp(noise(0.16), 900, 4200), 0.001, 26 if i == 2 else 90, 0.6)) for i in range(3)])
def bass(m, d, g=2.0): return drive(E(lp(saw(hz(m), d) * 0.7 + sq(hz(m), d, 0.4) * 0.3, 620) + np.sin(2 * np.pi * hz(m) * T(d)) * 0.7, 0.004, 3.2 / max(d, 0.1) * 0.5), g)
def stab(ms, d, cut=2400, k=5): return E(lp(sum(saw(hz(m), d, x) for m in ms for x in (-0.004, 0.004)) / len(ms), cut), 0.012, k)
def pad(ms, d): return lp(sum(saw(hz(m), d, x) for m in ms for x in (-0.006, 0, 0.007)) / len(ms) / 2, 1100) * np.minimum(1, np.minimum(T(d) / 0.4, (d - T(d)) / 0.4))
def lead(m, d, cut=3000): 
    t = T(d); f = hz(m) * (1 + 0.006 * np.sin(2 * np.pi * 5.6 * t) * np.minimum(1, t / 0.25)); ph = np.cumsum(f) / SR
    return lp((2 * (ph % 1) - 1) * 0.6 + np.where(ph % 1 < 0.35, 0.5, -0.5), cut) * np.minimum(1, np.minimum(t / 0.012, (d - t) / 0.05))
def pluck(m, d=0.35): return E(tri(hz(m), d) + 0.4 * sq(hz(m), d, 0.25) * 0.5, 0.002, 12)
def ep(m, d=0.9): return E(np.sin(2 * np.pi * hz(m) * T(d) + 1.6 * np.exp(-7 * T(d)) * np.sin(2 * np.pi * hz(m) * 2 * T(d))), 0.003, 3.4)

def patrol():
    s = Song(102, 16, 0.18)
    ch = [(45, (57, 60, 64, 67)), (41, (57, 60, 65, 69)), (48, (55, 60, 64, 67)), (43, (55, 59, 62, 67))]
    mel = {4: [(0, 72, 1), (1.5, 74, .5), (2, 76, 1.5)], 5: [(0, 77, .5), (.5, 76, .5), (1, 72, 2)], 6: [(0, 79, 1.5), (2, 76, 1), (3, 74, .5)], 7: [(0, 74, 2.5)],
           12: [(0, 76, .5), (.5, 79, .5), (1, 81, 1.5), (3, 79, .5)], 13: [(0, 77, 1), (1.5, 81, .5), (2, 84, 1.5)], 14: [(0, 83, .5), (.5, 79, 1), (2, 76, 1)], 15: [(0, 74, 1), (1, 71, .5), (1.5, 74, 2)]}
    for b in range(16):
        r, c = ch[b % 4]; o = b * 4
        for k in ((0, 1.5, 2.5) if b % 2 == 0 else (0, 2.5, 3.5)): s.put(o + k, kick(), 0.9)
        for k in (1, 3): s.put(o + k, snare(), 0.5); s.put(o + k, clap(), 0.25)
        for k in range(8): s.put(o + k / 2, hat(k == 7), 0.22 if k % 2 else 0.32, 0.3)
        for k, d, up in ((0, .7, 0), (.75, .2, 0), (1.5, .4, 12), (2.5, .5, 0), (3.25, .2, 7), (3.5, .4, 10 if b % 4 != 2 else 12)): s.put(o + k, bass(r - 12 + up, d * s.b * 1.1), 0.62)
        for k in (0.5, 2, 3.5):
            for i, m in enumerate(c): s.put(o + k, ep(m), 0.15, (i - 1.5) * 0.25)
        s.put(o, pad(c, 4 * s.b), 0.2)
        if b >= 8:
            for k in range(16): s.put(o + k / 4, pluck(c[(k * 3) % 4] + 12, 0.2), 0.07, 0.6 if k % 2 else -0.6)
        for k, m, d in mel.get(b, []): s.put(o + k, lead(m, d * s.b), 0.2, -0.1)
    s.done("patrol")

def fight():
    s = Song(142, 16)
    ch = [(40, (52, 59, 64, 67)), (40, (52, 59, 64, 67)), (43, (55, 59, 62, 67)), (45, (57, 60, 64, 69)), (40, (52, 59, 64, 67)), (40, (52, 59, 64, 67)), (48, (55, 60, 64, 67)), (47, (54, 59, 63, 66))]
    hook = [(0, 76, .5), (.5, 76, .5), (1, 79, .5), (1.5, 76, .5), (2, 81, 1), (3, 79, .5), (3.5, 78, .5)]
    hook2 = [(0, 76, .5), (.5, 74, .5), (1, 71, 1), (2, 74, .5), (2.5, 76, 1.5)]
    for b in range(16):
        r, c = ch[b % 8]; o = b * 4
        for k in (0, 1, 2, 3): s.put(o + k, kick(), 0.95)
        if b % 4 == 3: s.put(o + 3.5, kick(), 0.8)
        for k in (1, 3): s.put(o + k, snare(), 0.75)
        if b % 8 == 7:
            for k in range(8): s.put(o + 2 + k / 4, snare(), 0.25 + k * 0.05)
        for k in range(16): s.put(o + k / 4, hat(), 0.32 if k % 4 == 2 else 0.17, -0.3)
        for k in range(8): s.put(o + k / 2, bass(r - 12 + (12 if k in (3, 6) else 0), 0.42 * s.b, 3), 0.62)
        for k in ((0, 0.75, 1.5, 2.5, 3.25) if b % 2 == 0 else (0, 1.5, 2, 3)): s.put(o + k, stab(c, 0.3, 3000, 9), 0.42, 0.25)
        if b >= 4:
            for k, m, d in (hook if b % 2 == 0 else hook2): s.put(o + k, lead(m - (0 if b >= 8 else 12), d * s.b, 3600), 0.26, -0.15)
        if b in (0, 8): s.put(o, E(hp(noise(1.6), 4500), 0.001, 2.6), 0.5)
    s.done("fight")

def sneaky():
    s = Song(116, 12, 0.3)
    ch = [(38, (50, 53, 57)), (38, (50, 53, 57)), (43, (55, 58, 62)), (45, (52, 57, 61))]
    walk = [0, 3, 5, 6, 7, 6, 5, 3]
    for b in range(12):
        r, c = ch[b % 4]; o = b * 4
        for k in range(8): s.put(o + k / 2, pluck(r + walk[k], 0.3), 0.55, -0.2)
        for k in (0, 1, 2, 3): s.put(o + k, bass(r - 0 + walk[k * 2] - 12, 0.35, 1.5), 0.55)
        s.put(o, kick(), 0.6); s.put(o + 2.5, kick(), 0.5)
        for k in (1, 3): s.put(o + k, E(hp(noise(0.05), 3000), 0.001, 70), 0.35, 0.3)
        for k in (1.5, 3.5): s.put(o + k, stab(c, 0.14, 2200, 18), 0.4, 0.4)
        if b % 4 in (0, 2) and b >= 2:
            for k, m, d in ((0, 74, .5), (.5, 75, .5), (1, 74, .5), (2, 69, .5), (2.5, 68, .5), (3, 69, .8)): s.put(o + k, lead(m, d * s.b * .7, 1800), 0.3, 0.1)
        if b % 4 == 3:
            for i, m in enumerate((81, 80, 79, 78, 77, 76)): s.put(o + 1 + i / 2, pluck(m, 0.25), 0.3, 0.5 - i * 0.2)
            s.put(o + 3.5, E(lp(sum(saw(hz(m), 0.5) for m in (57, 61, 64, 67)), 2500), 0.01, 6), 0.2)
    s.done("nemesis")

def titan():
    s = Song(88, 8)
    for b in range(8):
        o = b * 4; r = (33, 33, 36, 32)[b % 4]
        for k in (0, 0.75, 2, 2.75, 3.5): s.put(o + k, E(sweep(110, 38, 0.6, 16), 0.001, 6) + E(lp(noise(0.6), 300), 0.001, 9, 0.8), 0.95)
        for k in (1, 3): s.put(o + k, verb(snare(), 0.7, 0.5), 0.6)
        s.put(o, drive(lp(saw(hz(r), 4 * s.b) + saw(hz(r) * 1.004, 4 * s.b) + saw(hz(r + 7), 4 * s.b) * 0.5, 420), 2.5) * np.minimum(1, (4 * s.b - T(4 * s.b)) / 0.1), 0.5)
        for k in ((0, 1.5, 3) if b % 2 == 0 else (0, 0.5, 1)): s.put(o + k, verb(stab((r + 12, r + 19, r + 24, r + 27), 0.7, 1800, 4), 0.8, 0.4), 0.75)
        for k in range(16): s.put(o + k / 4, E(hp(noise(0.04), 6000), 0.001, 90), 0.2, 0.3)
        if b >= 4: s.put(o, pad((r + 36, r + 39, r + 43), 4 * s.b), 0.4)
    s.done("titan")

def indoor():
    s = Song(124, 8)
    ch = [(41, (53, 56, 60)), (39, (51, 55, 58)), (37, (49, 53, 56)), (39, (51, 55, 58))]
    for b in range(8):
        r, c = ch[b % 4]; o = b * 4
        for k in (0, 2.5) if b % 2 == 0 else (0, 1.75, 2.5): s.put(o + k, kick(), 0.85)
        for k in (1, 3): s.put(o + k, clap(), 0.5)
        for k in range(16): s.put(o + k / 4, hat(k == 10), 0.12 + 0.12 * (k % 4 == 2), 0.35)
        for k in (0, .5, .75, 1.5, 2.25, 3, 3.5): s.put(o + k, bass(r - 0 - 12 + (12 if k == 1.5 else 0), 0.3 * s.b * 1.4, 2.4), 0.6)
        for k in range(16): s.put(o + k / 4, pluck(c[k % 3] + 12 + (12 if k % 8 > 4 else 0), 0.16), 0.13, 0.6 * np.sin(k))
        s.put(o, pad([m + 0 for m in c], 4 * s.b), 0.3)
        if b >= 4:
            for k, m, d in ((0, c[2] + 12, 1), (1.5, c[1] + 12, .5), (2, c[0] + 12, 1.5)): s.put(o + k, lead(m, d * s.b, 2000), 0.2)
    s.done("indoor")

def theremin(m, d, wob=0.012):
    t = T(d); f = hz(m) * (1 + wob * np.sin(2 * np.pi * 6.2 * t) * np.minimum(1, t / 0.15)) * (1 - 0.06 * np.exp(-t * 16)); p = 2 * np.pi * np.cumsum(f) / SR
    return (np.sin(p) + 0.22 * np.sin(2 * p) + 0.08 * np.sin(3 * p)) * np.minimum(1, np.minimum(t / 0.05, (d - t) / 0.08))

def aliens():
    """The psychic powers and the Zorble Vacation Club."""
    n = lambda d: int(SR * d)
    save("mind", verb(mix((0, E(theremin(84, 0.3, 0.05), 0.002, 11)), (0, E(sweep(1900, 500, 0.25, 9), 0.002, 14, 0.5))), 0.35, 0.3))
    save("mind_lift", verb(mix((0, sweep(160, 900, 1.0, 1.6) * np.hanning(n(1.0))), (0, sweep(240, 1350, 1.0, 1.6) * np.hanning(n(1.0)) * 0.5), (0, np.sin(2 * np.pi * 320 * T(1.0) + 9 * np.sin(2 * np.pi * 7 * T(1.0))) * np.hanning(n(1.0)) * 0.35)), 0.7, 0.4))
    save("mind_throw", verb(mix((0, modsweep(noise(0.45), 400, 3200) * np.hanning(n(0.45)) * 1.6), (0, E(sweep(1200, 110, 0.45, 9), 0.003, 7)), (0.02, thump(170, 45, 0.35, 10) * 0.8)), 0.5, 0.25))
    save("saucer", verb(np.sin(2 * np.pi * np.cumsum(420 + 150 * np.sin(2 * np.pi * 5.5 * T(1.6)) - 120 * T(1.6)) / SR) * np.hanning(n(1.6)), 0.8, 0.4))
    save("saucer_fall", verb(np.sin(2 * np.pi * np.cumsum((1300 - 640 * T(1.5)) * (1 + 0.08 * np.sin(2 * np.pi * 13 * T(1.5)))) / SR) * np.minimum(1, np.minimum(T(1.5) / 0.02, (1.5 - T(1.5)) / 0.2)), 0.6, 0.3))
    up = np.cumsum(260 + 120 * T(2.6) + 60 * np.sign(np.sin(2 * np.pi * 9 * T(2.6)))) / SR
    save("beam", verb(lp(np.sin(2 * np.pi * up) + 0.4 * np.sin(4 * np.pi * up), 2600) * np.minimum(1, np.minimum(T(2.6) / 0.15, (2.6 - T(2.6)) / 0.5)), 0.7, 0.35))
    save("pew", verb(mix((0, E(sweep(2400, 260, 0.28, 12), 0.001, 11)), (0, E(sq(1, 0.28) * sweep(1200, 130, 0.28, 12), 0.001, 13, 0.35))), 0.3, 0.2))
    save("evict", verb(drive(mix((0, E(sweep(900, 60, 0.9, 5), 0.002, 4)), (0, E(bp(noise(0.9), 200, 3800), 0.002, 5, 0.9)), (0.04, thump(110, 30, 0.8, 5) * 1.4)), 2.4), 0.8, 0.3))

def invasion():
    s = Song(138, 16, 0.12)
    ch = [(40, (52, 55, 59)), (40, (52, 55, 59)), (45, (52, 57, 60)), (41, (53, 57, 60)), (40, (52, 55, 59)), (43, (55, 59, 62)), (46, (53, 58, 62)), (47, (54, 59, 63))]
    mel = {2: [(0, 76, 3.5)], 3: [(0, 77, 2), (2, 72, 1.8)], 4: [(0, 71, 1.5), (1.5, 76, 2.3)], 5: [(0, 79, 2), (2, 78, 1.8)], 6: [(0, 82, 2.5), (2.5, 81, 1.4)], 7: [(0, 83, 3.8)],
           10: [(0, 84, 1.5), (1.5, 83, 1), (2.5, 81, 1.3)], 11: [(0, 77, 2), (2, 81, 1.8)], 12: [(0, 79, 1), (1, 76, 2.8)], 13: [(0, 74, 1), (1, 79, 2.8)], 14: [(0, 82, 1.8), (2, 77, 1.8)], 15: [(0, 78, 2), (2, 83, 1.9)]}
    for b in range(16):
        r, c = ch[b % 8]; o = b * 4
        for k in (0, 2, 2.5): s.put(o + k, kick(), 0.9)
        for k in (1, 3): s.put(o + k, snare(), 0.65)
        if b % 4 == 3: s.put(o + 3.5, snare(), 0.45)
        for k in range(8): s.put(o + k / 2, hat(k % 4 == 3), 0.26, 0.3)
        for k, up in ((0, 0), (.5, 0), (1, 7), (1.5, 12), (2, 0), (2.5, 0), (3, 10), (3.5, 7)): s.put(o + k, bass(r - 12 + up, 0.36 * s.b * 1.2, 2.2), 0.6)
        for k in (0.5, 1.5, 2.5, 3.5): s.put(o + k, stab([m + 12 for m in c], 0.16, 2600, 16), 0.3, -0.35)
        if b % 2 == 1:
            for k in range(8): s.put(o + 2 + k / 4, pluck(c[k % 3] + 24 + (12 if k > 3 else 0), 0.14), 0.12, 0.6 - k * 0.15)
        for k, m, d in mel.get(b, []): s.put(o + k, verb(theremin(m, d * s.b), 0.9, 0.45), 0.24, 0.1)
    s.done("invasion")

if __name__ == "__main__":
    what = sys.argv[1:] or ["sfx", "patrol", "fight", "sneaky", "titan", "indoor", "aliens", "invasion"]
    for w in what:
        globals()[w](); print("made", w)
