"""Synthesize all sound effects for the plague game. Usage: make_sounds.py OUT_DIR"""
import sys, os, wave
import numpy as np
from scipy import signal

SR = 44100
rng = np.random.default_rng(7)


# ---------- helpers ----------
def t_(dur):
    return np.arange(int(dur * SR)) / SR


def noise(dur):
    return rng.standard_normal(int(dur * SR))


def lp(x, fc, order=2):
    return signal.sosfilt(signal.butter(order, fc, "low", fs=SR, output="sos"), x)


def hp(x, fc, order=2):
    return signal.sosfilt(signal.butter(order, fc, "high", fs=SR, output="sos"), x)


def bp(x, lo, hi, order=2):
    return signal.sosfilt(signal.butter(order, [lo, hi], "band", fs=SR, output="sos"), x)


def swept_bp(x, fc, q=2.5):
    """State-variable band-pass with a per-sample centre frequency array."""
    out = np.zeros_like(x)
    low = band = 0.0
    damp = 1.0 / q
    f = 2.0 * np.sin(np.pi * np.clip(fc, 20, SR * 0.2) / SR)
    for i in range(len(x)):
        low += f[i] * band
        high = x[i] - low - damp * band
        band += f[i] * high
        out[i] = band
    return out


def exp_env(t, attack=0.005, decay=0.1):
    return np.minimum(t / max(attack, 1e-4), 1.0) * np.exp(-t / decay)


def sine_sweep(f0, f1, dur, curve="exp"):
    t = t_(dur)
    if curve == "exp":
        f = f0 * (f1 / f0) ** (t / dur)
    else:
        f = f0 + (f1 - f0) * t / dur
    return np.sin(2 * np.pi * np.cumsum(f) / SR)


def place(buf, x, at):
    i = int(at * SR)
    n = min(len(x), len(buf) - i)
    if n > 0:
        buf[i:i + n] += x[:n]


def place_wrap(buf, x, at):
    """Add x into a looping buffer, letting the tail wrap round to the start."""
    i = int(at * SR) % len(buf)
    idx = (np.arange(len(x)) + i) % len(buf)
    np.add.at(buf, idx, x)


def fade(x, a=0.004, b=0.01):
    x = x.copy()
    na, nb = int(a * SR), int(b * SR)
    if na:
        x[:na] *= np.linspace(0, 1, na)
    if nb:
        x[-nb:] *= np.linspace(1, 0, nb)
    return x


def normalize(x, peak_db=-3.0):
    return x / (np.max(np.abs(x)) + 1e-9) * 10 ** (peak_db / 20)


def make_loop(x, xf=0.25):
    """x must be loop_len + xf long; returns loop_len seamless by crossfading tail into head."""
    n = int(xf * SR)
    L = len(x) - n
    out = x[:L].copy()
    w = np.linspace(0, 1, n) ** 0.5  # equal-power-ish
    out[:n] = x[:n] * w + x[L:] * np.sqrt(1 - w ** 2)
    return out


def bell(f, dur, decay=0.5, gain=1.0):
    t = t_(dur)
    out = np.zeros_like(t)
    for ratio, g in [(1, 1.0), (2.01, 0.45), (2.76, 0.25), (4.1, 0.12)]:
        out += g * np.sin(2 * np.pi * f * ratio * t) * np.exp(-t / (decay / (0.6 + 0.4 * ratio)))
    return fade(gain * out * np.minimum(t / 0.004, 1), 0.0, min(0.12, dur * 0.3))


def soft_clip(x, drive=1.5):
    return np.tanh(x * drive) / np.tanh(drive)


def to_wav(path, x):
    x = np.clip(x, -1, 1)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())


# ---------- one-shot effects ----------
def dash():
    dur = 0.42
    t = t_(dur)
    sweep = 500 + 3800 * np.sin(np.pi * np.clip(t / 0.30, 0, 1)) ** 1.5  # rise then fall
    air = swept_bp(noise(dur), sweep, q=1.6)
    air *= np.minimum(t / 0.03, 1) * np.exp(-t / 0.16)
    body = sine_sweep(140, 420, dur) * np.exp(-t / 0.10) * 0.5  # slimy low swoosh
    body += sine_sweep(95, 60, dur) * np.exp(-t / 0.18) * 0.35
    zap = hp(noise(0.03), 3000) * 0.4
    x = air * 1.2 + body
    place(x, zap * np.linspace(1, 0, len(zap)), 0.0)
    return fade(soft_clip(x, 1.2))


def dash_ready():
    dur = 0.16
    t = t_(dur)
    x = np.sin(2 * np.pi * np.cumsum(1100 + 500 * (t / dur)) / SR) * exp_env(t, 0.003, 0.035)
    x += 0.4 * np.sin(2 * np.pi * 2200 * t) * exp_env(t, 0.003, 0.02)
    return fade(x * 0.5)


def infect(base=1.0, seed=0):
    r = np.random.default_rng(seed)
    dur = 0.75
    x = np.zeros(int(dur * SR))
    # 1. wet "plip" pop: fast down-chirp
    t = t_(0.12)
    pop = np.sin(2 * np.pi * np.cumsum(900 * base * (0.22) ** (t / 0.12)) / SR) * np.exp(-t / 0.03)
    place(x, pop * 1.0, 0.0)
    # 2. squelch: noise through a quickly falling resonant filter
    sq_d = 0.28
    ts = t_(sq_d)
    sq = swept_bp(r.standard_normal(len(ts)), (2600 * (0.12 ** (ts / sq_d))) * base + 150, q=5)
    sq *= np.exp(-ts / 0.09) * 1.3
    place(x, sq, 0.01)
    # 3. bubbles: 4 little rising blips
    for k, at in enumerate([0.07, 0.14, 0.21, 0.30]):
        bd = 0.09
        tb = t_(bd)
        f0 = (420 + 130 * k + r.uniform(-30, 30)) * base
        b = np.sin(2 * np.pi * np.cumsum(f0 * (1.9 ** (tb / bd))) / SR) * exp_env(tb, 0.004, 0.03)
        place(x, b * 0.45, at)
    # 4. infection "success" shimmer: two bell tones
    place(x, bell(784 * base, 0.5, 0.35, 0.28), 0.17)
    place(x, bell(1175 * base, 0.5, 0.35, 0.28), 0.25)
    return fade(soft_clip(x, 1.3), 0.002, 0.03)


def die():
    dur = 1.7
    x = np.zeros(int(dur * SR))
    t = t_(dur)
    # heavy thud
    thud = sine_sweep(120, 32, dur) * np.exp(-t / 0.22)
    place(x, thud * 1.2, 0.0)
    # membrane rupture noise: falling low-pass
    n = noise(0.9)
    tn = t_(0.9)
    cut = 5000 * (0.04 ** (tn / 0.9)) + 120
    rupt = swept_bp(n, cut, q=0.9) * np.exp(-tn / 0.22)
    place(x, rupt * 1.1, 0.0)
    # wet splat crackle
    for k in range(9):
        at = 0.02 + k * 0.035 + rng.uniform(0, 0.02)
        tb = t_(0.05)
        b = np.sin(2 * np.pi * np.cumsum(rng.uniform(300, 900) * (0.3 ** (tb / 0.05))) / SR) * np.exp(-tb / 0.015)
        place(x, b * rng.uniform(0.2, 0.45), at)
    # sagging descending wail (virus "deflating"): saw through a falling low-pass, with wobble
    dw = 1.5
    td = t_(dw)
    f = 330 * (0.18 ** (td / dw)) * (1 + 0.025 * np.sin(2 * np.pi * 7 * td))
    saw = signal.sawtooth(2 * np.pi * np.cumsum(f) / SR)
    saw = swept_bp(saw, 900 * (0.12 ** (td / dw)) + 100, q=0.8) * 3
    saw *= np.minimum(td / 0.02, 1) * np.exp(-td / 0.55)
    saw = fade(saw, 0.0, 0.25)
    place(x, saw * 0.55, 0.05)
    return fade(soft_clip(x, 1.4), 0.002, 0.2)


def wbc_alert():
    dur = 0.55
    x = np.zeros(int(dur * SR))
    for at, f in [(0.0, 560), (0.16, 840)]:
        d = 0.22
        t = t_(d)
        vib = 1 + 0.012 * np.sin(2 * np.pi * 14 * t)
        ph = np.cumsum(f * vib) / SR
        tone = 0.6 * signal.square(2 * np.pi * ph, duty=0.35) + 0.5 * np.sin(2 * np.pi * ph)
        tone = lp(tone, 3200) * exp_env(t, 0.004, 0.09)
        tick = hp(noise(0.015), 4000) * np.linspace(1, 0, int(0.015 * SR)) * 0.5
        tone[:len(tick)] += tick
        place(x, tone * 0.7, at)
    # a low swell underneath for menace
    t = t_(dur)
    place(x, sine_sweep(110, 160, dur) * np.sin(np.pi * np.clip(t / dur, 0, 1)) * 0.35, 0.0)
    return fade(soft_clip(x, 1.2), 0.002, 0.08)


def exit_open():
    dur = 1.9
    x = np.zeros(int(dur * SR))
    notes = [523.25, 659.25, 783.99, 1046.5, 1318.5]
    for k, f in enumerate(notes):
        place(x, bell(f, 1.2, 0.8, 0.5), 0.0 + k * 0.10)
    # airy rising whoosh
    t = t_(1.2)
    air = swept_bp(noise(1.2), 400 + 3500 * (t / 1.2) ** 1.6, q=1.8)
    air *= np.sin(np.pi * np.clip(t / 1.2, 0, 1)) ** 1.5 * 0.55
    place(x, air, 0.0)
    # soft major pad under the chimes
    tp = t_(1.9)
    for f in [261.6, 329.6, 392.0]:
        place(x, np.sin(2 * np.pi * f * tp) * np.sin(np.pi * np.clip(tp / 1.9, 0, 1)) ** 2 * 0.12, 0.0)
    return fade(x, 0.003, 0.15)


def exit_sealed():
    dur = 0.4
    t = t_(dur)
    x = sine_sweep(170, 70, dur) * np.exp(-t / 0.08) * 0.9
    x += lp(noise(dur), 700) * np.exp(-t / 0.03) * 0.8
    # rubbery boing: a quick pitch wobble
    x += np.sin(2 * np.pi * np.cumsum(120 + 30 * np.sin(2 * np.pi * 18 * t) * np.exp(-t / 0.1)) / SR) * np.exp(-t / 0.12) * 0.4
    return fade(soft_clip(x, 1.2), 0.002, 0.05)


def level_complete():
    dur = 2.6
    x = np.zeros(int(dur * SR))
    t = t_(dur)
    # whoosh forward
    air = swept_bp(noise(1.6), 300 + 5000 * (t_(1.6) / 1.6) ** 2, q=1.4)
    air *= np.sin(np.pi * np.clip(t_(1.6) / 1.6, 0, 1)) * 0.7
    place(x, air, 0.0)
    # triumphant arpeggio and held major add9 chord of bells
    for k, f in enumerate([392.0, 523.25, 659.25, 783.99]):
        place(x, bell(f, 1.0, 0.55, 0.45), 0.12 + k * 0.11)
    for f in [523.25, 659.25, 783.99, 1046.5, 1174.7]:
        place(x, bell(f, 2.0, 1.3, 0.28), 0.62)
    tp = t_(2.4)
    for f in [130.8, 196.0, 261.6]:
        place(x, np.sin(2 * np.pi * f * tp) * np.sin(np.pi * np.clip(tp / 2.4, 0, 1)) ** 1.5 * 0.15, 0.1)
    return fade(x, 0.003, 0.3)


def level_start():
    dur = 1.8
    t = t_(dur)
    swell = np.sin(np.pi * np.clip(t / dur, 0, 1)) ** 2
    air = swept_bp(noise(dur), 250 + 1200 * swell, q=1.2) * swell * 0.8
    pad = sum(np.sin(2 * np.pi * f * t) for f in [110.0, 164.8, 220.0]) * 0.1 * swell
    x = air + pad
    # one soft heartbeat-like thump at the end of the swell
    th = sine_sweep(80, 40, 0.3) * np.exp(-t_(0.3) / 0.08)
    place(x, th * 0.7, 0.9)
    return fade(x, 0.01, 0.2)


# ---------- loops ----------
def heartbeat_events(buf, bpm, level=1.0, wrap=True):
    period = 60.0 / bpm
    n_beats = int(round(len(buf) / SR / period))
    for k in range(n_beats):
        at = k * period
        t = t_(0.28)
        lub = (sine_sweep(75, 42, 0.28) * np.exp(-t / 0.07)
               + 0.4 * lp(noise(0.28), 160) * np.exp(-t / 0.04))
        t2 = t_(0.24)
        dub = (sine_sweep(65, 38, 0.24) * np.exp(-t2 / 0.06)
               + 0.3 * lp(noise(0.24), 140) * np.exp(-t2 / 0.035))
        (place_wrap if wrap else place)(buf, lub * level, at)
        (place_wrap if wrap else place)(buf, dub * level * 0.65, at + 0.30)


def ambient_artery():
    L = 5.0  # 6 beats at 72 bpm
    xf = 0.35
    n = noise(L + xf)
    t = t_(L + xf)
    # blood flow: dark rushing noise with slow swells
    flow = lp(n, 420, 2) * (0.6 + 0.4 * np.sin(2 * np.pi * t / L * 2 + 1.0))
    swish = bp(noise(L + xf), 500, 1800) * (0.5 + 0.5 * np.sin(2 * np.pi * t / L * 6 - 0.4)) ** 3 * 0.35
    bed = make_loop(flow * 1.0 + swish, xf)
    # distant hum for body warmth (integer cycles in 5s)
    tt = t_(L)
    bed = bed / np.max(np.abs(bed)) * 0.35
    bed += 0.06 * np.sin(2 * np.pi * 55 * tt) + 0.03 * np.sin(2 * np.pi * 82.5 * tt + 0.7)
    heartbeat_events(bed, 72, level=0.9)
    return normalize(bed, -4.0)


def ambient_lung():
    L = 4.5  # exactly the game's breath_period
    xf = 0.3
    t = t_(L + xf)
    breath = 0.5 + 0.5 * np.sin(2 * np.pi * t / L)  # matches VesselWalls._breath()
    n = noise(L + xf)
    # airy breath: a band-pass whose centre rises as the lungs inflate
    air = swept_bp(n, 350 + 1500 * breath, q=1.1) * (breath ** 1.6)
    air = make_loop(air, xf)
    air = np.tile(air, 1)
    air = air / np.max(np.abs(air)) * 0.55
    tt = t_(L)
    b = 0.5 + 0.5 * np.sin(2 * np.pi * tt / L)
    # faint high whistle of air through bronchioles
    whistle = np.sin(2 * np.pi * np.cumsum(1500 + 700 * b + 25 * np.sin(2 * np.pi * 5 * tt)) / SR) * b ** 3 * 0.015
    # low chest rumble
    rumble_src = make_loop(noise(L + xf), xf)
    rumble = lp(np.tile(rumble_src, 3), 200)[len(rumble_src):2 * len(rumble_src)] * 0.5
    rumble = rumble / np.max(np.abs(rumble)) * 0.15
    x = air + whistle + rumble
    heartbeat_events(x, 5 / L * 60, level=0.38)  # 5 beats per loop (66.7 bpm)
    return normalize(x, -4.5)


def chase_loop():
    L = 2.0
    t = t_(L)
    pulse = 0.55 + 0.45 * (0.5 + 0.5 * np.sin(2 * np.pi * 4 * t - np.pi / 2)) ** 1.5  # 4 Hz throb
    drone = np.zeros_like(t)
    for f, g in [(55.0, 1.0), (82.5, 0.55), (78.0, 0.5), (110.0, 0.35), (165.0, 0.15)]:
        drone += g * signal.sawtooth(2 * np.pi * f * t)
    drone = lp(np.tile(drone, 3), 700, 2)[len(t):2 * len(t)]
    drone *= pulse
    # tense high tremolo shimmer
    shim = np.sin(2 * np.pi * 880 * t) * 0.5 + np.sin(2 * np.pi * 932 * t) * 0.5  # minor-second beating
    shim = shim * (0.5 + 0.5 * np.sin(2 * np.pi * 8 * t)) * 0.06
    # rhythmic ticks on each throb
    tick = np.zeros_like(t)
    for k in range(8):
        tk = t_(0.04)
        place_wrap(tick, hp(rng.standard_normal(len(tk)), 1500) * np.exp(-tk / 0.008) * 0.25, k * 0.25)
    x = drone * 0.8 + shim + tick
    return normalize(x, -5.0)


# ---------- build ----------
def main(out):
    os.makedirs(out, exist_ok=True)
    sfx = {
        "dash": dash(),
        "dash_ready": dash_ready(),
        "infect_1": infect(1.0, 1),
        "infect_2": infect(1.12, 2),
        "infect_3": infect(0.9, 3),
        "die": die(),
        "wbc_alert": wbc_alert(),
        "exit_open": exit_open(),
        "exit_sealed": exit_sealed(),
        "level_complete": level_complete(),
        "level_start": level_start(),
    }
    peaks = {"dash_ready": -9.0, "level_start": -8.0, "exit_sealed": -5.0, "level_complete": -4.0,
             "exit_open": -4.0}
    for k, v in sfx.items():
        to_wav(os.path.join(out, k + ".wav"), normalize(v, peaks.get(k, -2.5)))
    loops = {"ambient_artery": ambient_artery(), "ambient_lung": ambient_lung(), "chase_loop": chase_loop()}
    for k, v in loops.items():
        to_wav(os.path.join(out, k + ".wav"), v)
    print("wrote", len(sfx) + len(loops), "files to", out)


if __name__ == "__main__":
    main(sys.argv[1])
