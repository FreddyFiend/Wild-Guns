"""Generates the game's sound effects as 16-bit mono WAV files (no external assets)."""
import numpy as np, wave, os
SR = 22050
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'sfx')
rng = np.random.default_rng(42)

def t(d): return np.arange(int(SR * d)) / SR
def env(x, attack=0.002, decay=10.0):
    a = np.minimum(x / attack, 1.0)
    return a * np.exp(-decay * x)
def lowpass(x, k):  # one-pole low-pass, k in (0,1]: smaller = duller
    y = np.empty_like(x); acc = 0.0
    for i, v in enumerate(x):
        acc += k * (v - acc); y[i] = acc
    return y
def save(name, x, gain=0.9):
    x = x / (np.max(np.abs(x)) + 1e-9) * gain
    with wave.open(os.path.join(OUT, name + '.wav'), 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype('<i2').tobytes())
def noise(n): return rng.uniform(-1, 1, n)

# Pistol: sharp crack + low thump + short tail
x = t(0.45)
crack = lowpass(noise(len(x)), 0.7) * env(x, 0.0005, 40)
thump = np.sin(2 * np.pi * (140 * np.exp(-9 * x)) * x) * env(x, 0.001, 14)
tail = lowpass(noise(len(x)), 0.08) * env(x, 0.01, 7) * 0.5
save('shot', crack * 1.0 + thump * 0.9 + tail)

# Dry fire click
x = t(0.09)
click = np.zeros_like(x)
for start, amp in ((0.0, 1.0), (0.045, 0.6)):
    i = int(start * SR); n = int(0.012 * SR)
    seg = noise(n) * np.exp(-np.arange(n) / (n / 5)); click[i:i + n] += seg * amp
save('empty', lowpass(click, 0.6))

# Eating: three crunchy bites
x = t(0.55); y = np.zeros_like(x)
for start in (0.02, 0.19, 0.34):
    i = int(start * SR); n = int(0.11 * SR)
    seg = lowpass(noise(n), 0.35) * np.exp(-np.arange(n) / (n / 6))
    seg *= 1 + 0.6 * np.sin(np.arange(n) * 0.9)
    y[i:i + n] += seg
save('eat', y)

# Pickup blip
x = t(0.16)
f = np.where(x < 0.07, 880, 1320)
save('pickup', np.sin(2 * np.pi * f * x) * env(x, 0.002, 18), 0.6)

# Zombie groans (two pitches), growl-like
def groan(dur, f0, f1, seed):
    r = np.random.default_rng(seed)
    x = t(dur)
    f = np.linspace(f0, f1, len(x)) * (1 + 0.04 * np.sin(2 * np.pi * 5.5 * x))
    ph = 2 * np.pi * np.cumsum(f) / SR
    saw = sum(np.sin(ph * h) / h for h in range(1, 14))
    sig = lowpass(saw, 0.12) * 3 + lowpass(r.uniform(-1, 1, len(x)), 0.05) * 1.2
    shape = np.minimum(x / 0.15, 1) * np.minimum((dur - x) / 0.3, 1)
    return sig * shape
save('groan1', groan(1.0, 78, 52, 1), 0.7)
save('groan2', groan(0.8, 95, 60, 2), 0.7)

# Zombie hurt / death / player hurt
x = t(0.28)
hurt = lowpass(noise(len(x)), 0.2) * env(x, 0.003, 12) + np.sin(2 * np.pi * np.linspace(130, 80, len(x)) * x) * env(x, 0.003, 10)
save('zombie_hurt', hurt, 0.8)
save('zombie_death', groan(0.8, 90, 35, 3) * 1.2, 0.85)
x = t(0.25)
oof = np.sin(2 * np.pi * np.linspace(220, 140, len(x)) * x) * env(x, 0.004, 14) + lowpass(noise(len(x)), 0.15) * env(x, 0.002, 25) * 0.7
save('player_hurt', oof, 0.8)

# Bullet impact on a wall/car: short noisy tick + ping
x = t(0.14)
save('impact', lowpass(noise(len(x)), 0.5) * env(x, 0.0005, 45) + np.sin(2 * np.pi * 2100 * x) * env(x, 0.0005, 60) * 0.3, 0.7)

# Car crash: noise burst + thump + metallic ring
x = t(0.7)
ring = sum(np.sin(2 * np.pi * f * x) * env(x, 0.001, d) * a for f, d, a in ((310, 9, .5), (547, 12, .35), (873, 16, .25)))
thump = np.sin(2 * np.pi * (90 * np.exp(-6 * x)) * x) * env(x, 0.001, 8)
save('car_crash', lowpass(noise(len(x)), 0.5) * env(x, 0.0005, 14) + thump * 1.2 + ring * 0.6)

# Engine loop: exactly 1s, harmonics of 45Hz, so it tiles seamlessly
x = t(1.0)
sig = sum(np.sin(2 * np.pi * 45 * h * x + h) / (h ** 0.8) for h in range(1, 14))
sig *= 1 + 0.25 * np.sin(2 * np.pi * 9 * x)
save('engine', sig, 0.5)
print('ok', sorted(os.listdir(OUT)))
