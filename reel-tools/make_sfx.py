"""Synthesizes the reel's little sound effects (no samples, no downloads).
Run: python3 make_sfx.py <output dir>"""
import math, random, struct, sys, wave

RATE = 44100
OUT = sys.argv[1] if len(sys.argv) > 1 else "."
rng = random.Random(7)


def save(name, samples, peak=0.42):
    m = max(1e-9, max(abs(s) for s in samples))
    k = peak / m
    with wave.open(f"{OUT}/{name}.wav", "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s * k)) * 32767)) for s in samples))


def n(sec):
    return int(sec * RATE)


def env(i, total, attack=0.004, release_pow=2.0):
    t = i / RATE
    a = min(1.0, t / attack) if attack > 0 else 1.0
    return a * (1.0 - i / total) ** release_pow


def lowpass(xs, cutoff_fn):
    y, out = 0.0, []
    for i, x in enumerate(xs):
        c = cutoff_fn(i)
        a = 1.0 - math.exp(-2 * math.pi * c / RATE)
        y += a * (x - y)
        out.append(y)
    return out


def bell(freq, sec, partials=((1, 1), (2.76, 0.35), (5.4, 0.18), (8.9, 0.08)), decay=4.0):
    out = []
    for i in range(n(sec)):
        t = i / RATE
        s = sum(a * math.sin(2 * math.pi * freq * r * t) * math.exp(-decay * r ** 0.5 * t) for r, a in partials)
        out.append(s * min(1, t / 0.002))
    return out


def mix(*tracks):
    L = max(off + len(tr) for off, tr in tracks)
    out = [0.0] * L
    for off, tr in tracks:
        for i, s in enumerate(tr):
            out[off + i] += s
    return out


# pop: a bubbly sticker pop (pitch drops fast)
N = n(0.11)
ph, pop = 0.0, []
for i in range(N):
    f = 380 + 900 * math.exp(-i / RATE * 45)
    ph += 2 * math.pi * f / RATE
    pop.append(math.sin(ph) * env(i, N, 0.002, 2.5))
save("pop", pop)

# boop: a cute upward blip
N = n(0.2)
ph, boop = 0.0, []
for i in range(N):
    f = 520 * (1 + 1.0 * (i / N) ** 0.6)
    ph += 2 * math.pi * f / RATE
    boop.append((math.sin(ph) + 0.25 * math.sin(2 * ph)) * env(i, N, 0.01, 1.6))
save("boop", boop, 0.36)

# whoosh: filtered noise that swells and passes
N = n(0.75)
noise = [rng.uniform(-1, 1) for _ in range(N)]
wh = lowpass(noise, lambda i: 300 + 2600 * math.sin(math.pi * i / N) ** 2)
wh = [s * math.sin(math.pi * i / N) ** 1.5 for i, s in enumerate(wh)]
save("whoosh", wh, 0.34)

# scribble: a felt-tip marker squeaking round a circle
N = n(0.45)
noise = [rng.uniform(-1, 1) for _ in range(N)]
hp, prev, band = 0.0, 0.0, []
lp = lowpass(noise, lambda i: 5200)
for i, s in enumerate(lp):          # crude band-pass: low-pass then remove the lows
    hp = 0.92 * (hp + s - prev)
    prev = s
    band.append(hp)
scr = []
for i, s in enumerate(band):
    t = i / RATE
    am = 0.35 + 0.65 * abs(math.sin(2 * math.pi * 11 * t + 0.7 * math.sin(2 * math.pi * 3 * t)))
    scr.append(s * am * math.sin(math.pi * i / N) ** 0.6)
save("scribble", scr, 0.22)

# ffwd: a zippy rising sweep with a fluttery tremolo, like a tape speeding up
N = n(0.9)
ph, ff = 0.0, []
for i in range(N):
    p = i / N
    f = 240 * (1 + 5 * p ** 1.7)
    ph += 2 * math.pi * f / RATE
    trem = 0.6 + 0.4 * math.sin(2 * math.pi * (18 + 40 * p) * i / RATE)
    ff.append((math.sin(ph) + 0.3 * math.sin(3 * ph)) * trem * min(1, p * 8) * (1 - p) ** 0.4)
save("ffwd", ff, 0.28)

# slowdown: the tape winding back down
N = n(0.6)
ph, sd = 0.0, []
for i in range(N):
    p = i / N
    f = 1400 * (1 - 0.8 * p ** 0.8)
    ph += 2 * math.pi * f / RATE
    sd.append((math.sin(ph) + 0.3 * math.sin(3 * ph)) * (1 - p) ** 1.2 * min(1, p * 30))
save("slowdown", sd, 0.24)

# click: a tiny slider tick
N = n(0.035)
save("click", [math.sin(2 * math.pi * 2400 * i / RATE) * math.exp(-i / RATE * 160) for i in range(N)], 0.3)

# chime: a sparkly arpeggio for the moonflower (C6 E6 G6 C7 E7)
notes = [1046.5, 1318.5, 1568.0, 2093.0, 2637.0]
save("chime", mix(*[(n(0.075 * k), bell(f, 1.6, decay=3.0)) for k, f in enumerate(notes)]), 0.4)

# sparkle: three quick twinkles
save("sparkle", mix(*[(n(0.06 * k), bell(f, 0.5, decay=9.0)) for k, f in enumerate([2349.3, 3136.0, 2793.8])]), 0.3)

# ding: a soft "correct answer" bell (two notes)
save("ding", mix((0, bell(1318.5, 1.4, decay=3.5)), (n(0.12), bell(1975.5, 1.4, decay=3.5))), 0.38)

print("done")
