"""An original music bed for the Scout Reels: a news-opener feel, 120 bpm in D minor, 15 seconds.
Bars are 2 s, so the drop lands at 4 s (the phone comes in), the groove runs to 12 s, and a big
chord rings out under the end card. Made from plain synthesis, so it's ours to use anywhere.
  python3 tools/reels/music.py out.wav [seed]"""
import sys, wave
import numpy as np

SR, LEN, BEAT = 44100, 15.0, 0.5
N = int(SR * LEN)
rng = np.random.default_rng(int(sys.argv[2]) if len(sys.argv) > 2 else 7)
L = np.zeros(N); R = np.zeros(N)

def hz(note):
    names = {'C': -9, 'C#': -8, 'Db': -8, 'D': -7, 'Eb': -6, 'E': -5, 'F': -4, 'F#': -3, 'G': -2, 'Ab': -1, 'A': 0, 'Bb': 1, 'B': 2}
    n, o = note[:-1], int(note[-1])
    return 440 * 2 ** ((names[n] + 12 * (o - 4)) / 12)

def add(sig, at, gain=1.0, pan=0.0):
    i = int(at * SR)
    if i >= N: return
    sig = sig[:N - i]
    L[i:i + len(sig)] += sig * gain * (1 - max(0, pan))
    R[i:i + len(sig)] += sig * gain * (1 + min(0, pan))

def tone(f, dur, harm=6, roll=1.0, decay=None, attack=0.005, release=0.05, detune=0.0):
    t = np.arange(int(dur * SR)) / SR
    s = sum(np.sin(2 * np.pi * f * k * (1 + detune) * t + k) / k ** roll for k in range(1, harm + 1))
    env = np.minimum(1, t / attack)
    env *= np.exp(-t / decay) if decay else np.minimum(1, (dur - t) / release)
    return s * env

def noise(dur, decay, high=True):
    n = rng.standard_normal(int(dur * SR))
    if high: n = np.diff(n, prepend=0)
    return n * np.exp(-np.arange(len(n)) / SR / decay)

def kick(at, g=1.0):
    t = np.arange(int(.35 * SR)) / SR
    f = 45 + 95 * np.exp(-t / .03)
    add(np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / .16), at, .9 * g)

CHORDS = {'Dm': ['D', 'F', 'A'], 'Bb': ['Bb', 'D', 'F'], 'F': ['F', 'A', 'C'], 'C': ['C', 'E', 'G']}
BARS = ['Dm', 'Bb', 'Dm', 'Bb', 'F', 'C', 'Dm']                    # 0-2-4-6-8-10-12 s
MELODY = {2: ['A5', 'F5', 'D5', 'E5'], 3: ['F5', 'D5', 'Bb4', 'C5'], 4: ['C6', 'A5', 'F5', 'G5'], 5: ['G5', 'E5', 'C5', 'E5']}

for b, ch in enumerate(BARS):
    t0 = b * 2.0
    full = 2 <= b <= 5
    notes = CHORDS[ch]
    # pad: wide, soft, held for the bar (the last one rings out)
    dur = 3.0 if b == 6 else 2.1
    for j, n in enumerate(notes):
        for side, d in ((-.7, -.004), (.7, .004)):
            add(tone(hz(n + '3'), dur, harm=8, roll=1.3, attack=.25, release=.6 if b == 6 else .3, detune=d), t0, .05, side)
    # plucked arpeggio, 16ths, ping-pong; quiet and rising through the intro
    order = [0, 1, 2, 1, 0, 2, 1, 2] * 2
    for k in range(16):
        if b == 6 and k > 3: break
        n = notes[order[k]] + ('5' if k % 4 == 3 else '4')
        g = (.10 + .12 * (b * 2 + k / 8) / 4) if b < 2 else .20
        add(tone(hz(n), .3, harm=5, roll=.9, decay=.09), t0 + k * .125, g, -.5 if k % 2 else .5)
    # bass: 8ths, root and octave, from the drop
    if full:
        for k in range(8):
            o = '2' if k % 4 != 2 else '3'
            add(tone(hz(notes[0] + o), .24, harm=4, roll=1.6, decay=.14), t0 + k * .25, .38)
    # drums from the drop
    if full:
        for k in range(4):
            kick(t0 + k * BEAT)
            if k in (1, 3): add(noise(.25, .05, high=False) * .4 + noise(.25, .035), t0 + k * BEAT, .09, .1)
        for k in range(8):
            add(noise(.08, .015), t0 + k * .25 + .125, .035 if k % 2 else .02, -.3)
    # the bell melody over the groove
    if b in MELODY:
        for k, n in enumerate(MELODY[b]):
            add(tone(hz(n), .9, harm=3, roll=1.8, decay=.35), t0 + k * BEAT, .16, .2)

# the riser into the drop, then impacts at the drop and the end card
t = np.arange(int(1.5 * SR)) / SR
rise = np.sin(2 * np.pi * np.cumsum(220 + 900 * (t / 1.5) ** 2) / SR) * (t / 1.5) ** 2 * .12
add(rise + noise(1.5, 9) * (t / 1.5) ** 3 * .05, 2.5, .8)
for at in (4.0, 12.0):
    kick(at, 1.2)
    add(tone(45, 1.6, harm=2, decay=.5), at, .5)
    add(noise(1.2, .18), at, .035)
add(tone(hz('D6'), 2.8, harm=3, roll=1.8, decay=1.0), 12.0, .16)
add(tone(hz('A5'), 2.8, harm=3, roll=1.8, decay=1.0), 12.25, .12, -.3)

# a little room: a short decaying-noise reverb
ir = rng.standard_normal(int(.9 * SR)) * np.exp(-np.arange(int(.9 * SR)) / SR / .22)
ir /= np.sqrt((ir ** 2).sum())
def verb(x):
    n = 1 << (len(x) + len(ir)).bit_length()
    return np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(ir, n), n)[:len(x)]
L = L + .25 * verb(L); R = R + .25 * verb(R)
fade = np.minimum(1, (LEN - np.arange(N) / SR) / .6)
st = np.stack([L * fade, R * fade], 1)
st = np.tanh(st / np.abs(st).max() * 1.4) * .9
with wave.open(sys.argv[1], 'wb') as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((st * 32767).astype('<i2').tobytes())
print(sys.argv[1])
