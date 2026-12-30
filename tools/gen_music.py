"""Original loop music, synthesised from scratch (numpy + ffmpeg): three acts and one boss theme.

Notes wrap around the loop point and the reverb is a circular convolution, so every file loops without a seam.
"""
import subprocess, sys, tempfile, wave
from pathlib import Path
import numpy as np
OUT = Path(__file__).resolve().parents[1] / 'assets/sounds/music'; OUT.mkdir(parents=True, exist_ok=True)
SR = 32000
rng = np.random.default_rng(17)
NOTE = {n: i for i, n in enumerate(['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'])}
def hz(name): return 440 * 2 ** ((NOTE[name[:-1]] + 12 * (int(name[-1]) + 1) - 69) / 12)
def st(f, semis): return f * 2 ** (semis / 12)


def lowpass(x, cut):
    """Zero-phase FFT low-pass with a soft knee; `cut` in Hz."""
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR); return np.fft.irfft(X / np.sqrt(1 + (f / cut) ** 6), len(x))
def highpass(x, cut):
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR); return np.fft.irfft(X * (1 - 1 / np.sqrt(1 + (f / cut) ** 6)), len(x))
def adsr(n, a, r, hold=1.0):
    t = np.arange(n) / SR; d = n / SR
    return np.clip(t / max(a, 1e-4), 0, 1) * np.clip((d - t) / max(r, 1e-4), 0, 1) * hold


class Track:
    def __init__(self, bpm, bars):
        self.beat = 60 / bpm; self.bars = bars; self.n = int(round(self.beat * 4 * bars * SR)); self.bus = {}
    def put(self, bus, beat, mono, gain=1.0, pan=0.0):
        b = self.bus.setdefault(bus, np.zeros((2, self.n))); s = int(beat * self.beat * SR) % self.n; idx = (np.arange(len(mono)) + s) % self.n
        l, r = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
        np.add.at(b[0], idx, mono * gain * l); np.add.at(b[1], idx, mono * gain * r)
    def t(self, beats): return np.arange(int(beats * self.beat * SR)) / SR

    # -- voices
    def saw(self, f, t, voices=5, spread=.006):
        out = np.zeros(len(t))
        for v in range(voices):
            k = f * (1 + spread * (v - (voices - 1) / 2) / max(1, (voices - 1) / 2)); p = rng.random(); out += 2 * ((k * t + p) % 1) - 1
        return out / voices ** .7
    def pad(self, beat, dur, freqs, gain=.10, cut=1400):
        t = self.t(dur + .6); e = adsr(len(t), .5, .9)
        for i, f in enumerate(freqs):
            for side in (-1, 1): self.put('pad', beat, lowpass(self.saw(f * (1 + side * .0015), t, 5, .009), cut) * e, gain, side * (.35 + .12 * i))
    def bass(self, beat, dur, f, gain=.34, cut=520, drive=1.6):
        t = self.t(dur); x = self.saw(f, t, 2, .003) + .8 * np.sin(2 * np.pi * f * t); x = lowpass(np.tanh(x * drive), cut) * adsr(len(t), .004, .05) * (.55 + .45 * np.exp(-t * 7)); self.put('bass', beat, x, gain)
    def pluck(self, beat, f, gain=.12, pan=0, decay=5.0, bright=2.4):
        t = self.t(2.2); m = np.exp(-t * decay * 1.8) * bright; x = np.sin(2 * np.pi * f * t + m * np.sin(2 * np.pi * f * 2.003 * t)) * np.exp(-t * decay) * np.clip(t / .003, 0, 1); self.put('pluck', beat, x * adsr(len(t), .001, .05), gain, pan)
    def lead(self, beat, dur, f, gain=.13, pan=.0):
        t = self.t(dur + .25); vib = 1 + .004 * np.sin(2 * np.pi * 5.2 * t) * np.clip((t - .18) * 4, 0, 1); ph = np.cumsum(f * vib) / SR
        x = sum(np.sin(2 * np.pi * ph * h) / h ** 1.35 * (1 if h % 2 else .55) for h in range(1, 9)); self.put('lead', beat, x * adsr(len(t), .03, .22), gain, pan)
    def stab(self, beat, freqs, dur=.45, gain=.16):
        t = self.t(dur)
        for i, f in enumerate(freqs): self.put('stab', beat, lowpass(np.tanh(self.saw(f, t, 5, .012) * 1.5), 2600) * adsr(len(t), .006, .12) * np.exp(-t * 3), gain, (-.5, .5, 0, .25)[i % 4])
    def bell(self, beat, f, gain=.08, pan=0):
        t = self.t(4); x = sum(a * np.sin(2 * np.pi * f * r * t) * np.exp(-t * d) for r, a, d in ((1, 1, 1.6), (2.76, .5, 2.6), (5.4, .25, 4.2))); self.put('pluck', beat, x * adsr(len(t), .002, .2), gain, pan)
    def drone(self, beat, dur, f, gain=.2):
        t = self.t(dur + 1); lfo = .7 + .3 * np.sin(2 * np.pi * t / (self.beat * 8)); self.put('pad', beat, lowpass(self.saw(f, t, 7, .01), 260) * adsr(len(t), 1.2, 1.4) * lfo, gain)

    # -- drums
    def kick(self, beat, gain=.85, tone=48):
        t = np.arange(int(.34 * SR)) / SR; f = tone + 130 * np.exp(-t * 38); x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 9.5); x[:200] += rng.normal(0, .25, 200) * np.linspace(1, 0, 200); self.put('drum', beat, np.tanh(x * 1.6), gain); self.kicks.append(beat)
    kicks: list
    def snare(self, beat, gain=.42):
        t = np.arange(int(.26 * SR)) / SR; x = highpass(rng.normal(0, 1, len(t)), 1400) * np.exp(-t * 19) * .8 + np.sin(2 * np.pi * (190 + 60 * np.exp(-t * 50)) * t) * np.exp(-t * 24); self.put('drum', beat, x, gain, .05); self.put('room', beat, x, gain * .6)
    def hat(self, beat, gain=.10, open_=False, pan=.25):
        t = np.arange(int((.22 if open_ else .05) * SR)) / SR; self.put('drum', beat, highpass(rng.normal(0, 1, len(t)), 7000) * np.exp(-t * (16 if open_ else 80)), gain, pan)
    def tom(self, beat, f, gain=.5, pan=0):
        t = np.arange(int(.42 * SR)) / SR; x = np.sin(2 * np.pi * np.cumsum(f * (1 + .7 * np.exp(-t * 22))) / SR) * np.exp(-t * 7.5); self.put('drum', beat, x, gain, pan); self.put('room', beat, x, gain * .5, pan)
    def clang(self, beat, gain=.10, pan=0):
        t = np.arange(int(.9 * SR)) / SR; x = sum(np.sin(2 * np.pi * f * t + rng.random() * 6) * np.exp(-t * d) for f, d in ((523, 6), (811, 8), (1307, 9), (2093, 12), (2790, 15))); self.put('room', beat, x, gain, pan)
    def crash(self, beat, gain=.16):
        t = np.arange(int(2.6 * SR)) / SR; self.put('drum', beat, highpass(rng.normal(0, 1, len(t)), 4200) * np.exp(-t * 2.0), gain, -.2)

    def render(self, name, sends=dict(pad=.35, pluck=.42, lead=.38, stab=.30, room=.55), decay=2.4, target=-16.0):
        duck = np.ones(self.n)
        for b in self.kicks:
            d = int(.22 * SR); idx = (np.arange(d) + int(b * self.beat * SR)) % self.n; duck[idx] = np.minimum(duck[idx], .52 + .48 * np.linspace(0, 1, d) ** .8)
        ir_t = np.arange(int(decay * SR)) / SR; dry = np.zeros((2, self.n)); wet = np.zeros((2, self.n))
        for k, b in self.bus.items():
            if k in ('pad', 'bass', 'stab'): b = b * duck
            dry += b * (0 if k == 'room' else 1); wet += b * sends.get(k, 0)
        for c in (0, 1):
            ir = lowpass(rng.normal(0, 1, len(ir_t)) * np.exp(-ir_t * 6.9 / decay), 5200); ir[:int(.018 * SR)] *= .1; ir /= np.sqrt((ir ** 2).sum())
            pad = np.zeros(self.n); pad[:min(self.n, len(ir))] = ir[:self.n]; wet[c] = np.fft.irfft(np.fft.rfft(highpass(wet[c], 180)) * np.fft.rfft(pad), self.n)
        x = dry + wet * .9; x = np.stack([highpass(c, 28) for c in x])
        rms = np.sqrt((x ** 2).mean()); x *= 10 ** (target / 20) / rms; x = np.tanh(x * 1.05) / 1.05; x *= min(1, .93 / np.abs(x).max())
        with tempfile.NamedTemporaryFile(suffix='.wav') as f:
            with wave.open(f.name, 'wb') as w: w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes((x.T * 32767).astype('<i2').tobytes())
            subprocess.run(['ffmpeg', '-y', '-v', 'error', '-i', f.name, '-c:a', 'libvorbis', '-q:a', '2.5', str(OUT / (name + '.ogg'))], check=True)
        seam = np.abs(x[:, 0] - x[:, -1]).max(); print(name, round(self.n / SR, 1), 's', (OUT / (name + '.ogg')).stat().st_size // 1024, 'KB seam', round(float(seam), 4), flush=True)


def chord(root, kind='m', octave=0):
    f = hz(root) * 2 ** octave; return [st(f, i) for i in {'m': (0, 7, 12, 15), 'M': (0, 7, 12, 16), 's': (0, 7, 14, 19), 'd': (0, 6, 12, 15)}[kind]]


def act1():
    """Shattered orbit: open, hopeful cruise."""
    k = Track(112, 32); k.kicks = []
    prog = [('A2', 'm'), ('F2', 'M'), ('C3', 'M'), ('G2', 'M'), ('A2', 'm'), ('F2', 'M'), ('D3', 'm'), ('E2', 's')]
    tune = [(0, 1.5, 'E5'), (1.5, .5, 'D5'), (2, 2, 'C5'), (4, 1.5, 'C5'), (5.5, .5, 'D5'), (6, 2, 'A4'), (8, 1.5, 'G4'), (9.5, .5, 'A4'), (10, 2, 'C5'), (12, 3, 'D5'), (16, 1.5, 'E5'), (17.5, .5, 'G5'), (18, 2, 'A5'), (20, 1.5, 'G5'), (21.5, .5, 'E5'), (22, 2, 'C5'), (24, 1.5, 'D5'), (25.5, .5, 'E5'), (26, 2, 'F5'), (28, 3.5, 'E5')]
    for bar in range(32):
        r, q = prog[bar % 8]; b = bar * 4; c = chord(r, q); sec = bar // 8
        k.pad(b, 4, c, .085, 1100 + 300 * sec)
        for e in range(8): k.bass(b + e * .5, .42, hz(r) / (2 if hz(r) > 90 else 1) * (2 if e in (3, 7) else 1), .26 if sec else .18)
        arp = [c[2], c[3], c[1] * 2, c[2] * 2, c[3], c[1] * 2, c[2], c[1]]
        for s in range(16): k.pluck(b + s * .25, arp[(s * 3) % 8] * 2, .055 + .02 * (s % 4 == 0), .55 * np.sin(s * 1.3), 7)
        if sec:
            for s in (0, 2): k.kick(b + s, .72)
            if sec == 3: k.kick(b + 3.5, .5)
            for s in (1, 3): k.snare(b + s, .32)
        for s in range(8): k.hat(b + s * .5 + .25, .05 + .02 * sec, s == 7 and bar % 2 == 1)
        if bar % 8 == 0: k.crash(b, .10)
    for rep in (1, 3):
        for o, d, n in tune: k.lead(rep * 32 + o, d, hz(n), .12); (rep == 3) and k.lead(rep * 32 + o, d, hz(n) / 2, .06, -.4)
    for o, n in ((64, 'E5'), (68, 'C5'), (72, 'G5'), (76, 'D5'), (80, 'A5'), (84, 'F5'), (88, 'D5'), (92, 'B4')): k.bell(o, hz(n), .10, .3); k.bell(o + 1.5, hz(n) * 1.5, .05, -.4)
    k.render('act1')


def act2():
    """Storm front: pushing sixteenths, minor thirds, toms."""
    k = Track(128, 32); k.kicks = []
    prog = [('D2', 'm'), ('D2', 'm'), ('A#1', 'M'), ('C2', 'M'), ('D2', 'm'), ('F2', 'M'), ('G2', 'm'), ('A1', 's')]
    for bar in range(32):
        r, q = prog[bar % 8]; b = bar * 4; c = chord(r, q, 1); sec = bar // 8; root = hz(r) * (1 if hz(r) > 50 else 2)
        k.pad(b, 4, c, .075, 900 + 250 * sec)
        for s in range(16):
            if s % 4 != 0 or sec == 0: k.bass(b + s * .25, .2, root * (2 if s % 8 in (3, 6) else 1), .24, 700, 2.2)
        for s, i in zip(range(0, 16, 3), (0, 2, 3, 2, 1, 3)): k.pluck(b + s * .25, c[i] * 4, .085, -.4 + .16 * s % .8, 5.5, 3)
        for s in range(4): k.kick(b + s, .78)
        if sec: [k.snare(b + s, .36) for s in (1, 3)]
        for s in range(16): k.hat(b + s * .25, .045 + .035 * (s % 4 == 2), s % 16 == 14)
        if bar % 4 == 3: [k.tom(b + 2 + i * .25, f, .42, p) for i, (f, p) in enumerate(((150, -.5), (150, -.3), (120, 0), (120, .1), (95, .3), (95, .4), (75, .5), (75, .5)))]
        if bar % 8 == 0: k.crash(b, .15)
        if sec in (1, 3) and bar % 2 == 0: k.stab(b, c, .5, .10); k.stab(b + 1.5, c, .35, .08)
    tune = [(0, .75, 'D5'), (.75, .75, 'F5'), (1.5, 1, 'E5'), (2.5, 1.5, 'D5'), (4, .75, 'A4'), (4.75, .75, 'D5'), (5.5, 2.5, 'C5'), (8, .75, 'D5'), (8.75, .75, 'F5'), (9.5, 1, 'G5'), (10.5, 1.5, 'F5'), (12, 1.5, 'E5'), (13.5, 2.5, 'C5'), (16, .75, 'D5'), (16.75, .75, 'F5'), (17.5, 1, 'A5'), (18.5, 1.5, 'G5'), (20, .75, 'F5'), (20.75, .75, 'E5'), (21.5, 2.5, 'F5'), (24, 1.5, 'G5'), (25.5, 1.5, 'A#5'), (27, 1, 'A5'), (28, 3.5, 'E5')]
    for rep in (2, 3):
        for o, d, n in tune: k.lead(rep * 32 + o, d, hz(n), .11, .1 if rep == 2 else -.1); (rep == 3) and k.lead(rep * 32 + o, d, hz(n) * .5, .07)
    k.render('act2')


def act3():
    """Core approach: slow, heavy, mechanical dread."""
    k = Track(96, 24); k.kicks = []
    prog = [('F#1', 'm'), ('F#1', 'm'), ('G1', 'M'), ('F#1', 'm'), ('D2', 'M'), ('C#2', 'd'), ('G1', 'M'), ('F#1', 'm')]
    for bar in range(24):
        r, q = prog[bar % 8]; b = bar * 4; c = chord(r, q, 1); sec = bar // 8; f = hz(r) * (2 if hz(r) < 50 else 1)
        k.drone(b, 4, f, .16); k.pad(b, 4, [x * 2 for x in c[:3]], .055, 700 + 250 * sec)
        for s in (0, .75, 1.5, 2.5, 3.25): k.bass(b + s, .5, f, .30, 420, 2.4)
        k.kick(b, .95, 42); k.kick(b + 1.5, .7, 42); k.kick(b + 2.5, .8, 42); k.snare(b + 2 if sec == 0 else b + 1, .30)
        if sec: k.snare(b + 3, .34)
        for s in (.5, 1.25, 2.25, 3.5): k.clang(b + s, .035 + .015 * (s == 2.25), -.6 if s < 2 else .6)
        for s in range(8 if sec else 4): k.hat(b + s * (.5 if sec else 1) + .25, .05)
        for i, s in enumerate((0, .5, 1, 1.75, 2.5, 3)): k.pluck(b + s, c[(i * 2 + bar) % 4] * 4, .06, (-1) ** i * .55, 3.4, 4.2)
        if bar % 4 == 3: [k.tom(b + 3 + i * .25, 90 - i * 8, .55, -.4 + i * .25) for i in range(4)]
        if bar % 8 == 0: k.crash(b, .14)
    tune = [(0, 3, 'F#4'), (3, 1, 'G4'), (4, 3, 'C#5'), (7, 1, 'B4'), (8, 3, 'D5'), (11, 1, 'C#5'), (12, 4, 'A4'), (16, 3, 'F#5'), (19, 1, 'E5'), (20, 3, 'C#5'), (23, 1, 'G4'), (24, 3, 'B4'), (27, 1, 'G4'), (28, 4, 'F#4')]
    for rep in (1, 2):
        for o, d, n in tune: k.lead(rep * 32 + o, d, hz(n), .11, -.15); k.lead(rep * 32 + o, d, hz(n) / 2, .08, .2)
    k.render('act3', decay=3.2)


def boss():
    """Capital ship engagement: relentless ostinato and brass."""
    k = Track(150, 32); k.kicks = []
    prog = [('E2', 'm'), ('E2', 'm'), ('C2', 'M'), ('D2', 'M'), ('E2', 'm'), ('G2', 'M'), ('A2', 'm'), ('B1', 's')]
    riff = (0, 0, 12, 0, 0, 10, 0, 7, 0, 0, 12, 0, 3, 0, 5, 7)
    for bar in range(32):
        r, q = prog[bar % 8]; b = bar * 4; c = chord(r, q, 1); sec = bar // 8; f = hz(r)
        for s in range(16): k.bass(b + s * .25, .22, st(f, riff[s] if q == 'm' else (0, 0, 12, 0, 0, 7, 0, 12)[s % 8]) / (2 if f > 100 else 1), .27, 900, 3.0)
        k.pad(b, 4, c, .06, 1300)
        for s in ((0, .75, 1.5, 2, 2.75, 3.5) if sec % 2 else (0, 1, 2, 3)): k.kick(b + s, .82)
        for s in (1, 3): k.snare(b + s, .44)
        if sec == 3: k.snare(b + 3.75, .25)
        for s in range(16): k.hat(b + s * .25, .05 + .03 * (s % 2 == 0), s % 8 == 6)
        k.stab(b, c, .55, .13)
        if bar % 2: k.stab(b + 2.5, c, .3, .11); k.stab(b + 3.25, [st(x, 1) for x in c], .25, .10)
        if bar % 4 == 3: [k.tom(b + 2 + i * .25, (170, 150, 130, 115, 100, 88, 78, 70)[i], .5, -.6 + i * .17) for i in range(8)]
        if bar % 4 == 0: k.crash(b, .15)
        if sec >= 2: [k.pluck(b + s * .25, c[(s * 3) % 4] * 4, .06, .6 * (-1) ** s, 8, 3.5) for s in range(16)]
    tune = [(0, 2, 'E5'), (2, 1, 'G5'), (3, 1, 'F#5'), (4, 3, 'E5'), (7, 1, 'D5'), (8, 2, 'C5'), (10, 2, 'E5'), (12, 2, 'D5'), (14, 2, 'F#5'), (16, 2, 'G5'), (18, 1, 'B5'), (19, 1, 'A5'), (20, 3, 'G5'), (23, 1, 'D5'), (24, 2, 'E5'), (26, 2, 'A5'), (28, 2, 'F#5'), (30, 2, 'D#5')]
    for rep in (1, 3):
        for o, d, n in tune: k.lead(rep * 32 + o, d, hz(n), .125); k.lead(rep * 32 + o, d, hz(n) / 2, .09, .3)
    k.render('boss', target=-15.0)


for fn in (act1, act2, act3, boss):
    if len(sys.argv) < 2 or fn.__name__ in sys.argv[1:]: fn()
