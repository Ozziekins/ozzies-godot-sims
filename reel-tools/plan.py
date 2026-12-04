"""Turns a recorded voice-over (+ its word timings) into a reel plan.

- finds the pauses and cuts them down (an edit list over the source video)
- fixes the words the transcriber misheard and builds caption chunks
- marks where the reel cuts to the camera (the person talking)
- writes plan.json for the reel (reel.gd) and the cut voice track

Usage: python3 plan.py <voice.wav> <words.json> <out dir> <reel config.json>

The config (one per reel) says which misheard words to fix, which words to
highlight in the captions, and when to cut to the camera:
  {"fix": {"30": "thirty"},            misheard word -> right word (everywhere)
   "fix_at": {"39": "two"},            ...or at one word index
   "merge": [[101, 102, "night-shift"]],   words a..b become one
   "cut": [["someone misheard", "okay"]],  fluffed bits to take out: first..last word
   "highlight": ["DNA", "moon gene", 21],  phrases (every time) or word indices
   "camera": [["START", "share"], ["and one in four", "moonflower"], ["I just gave", "END"]]}
Camera ranges run from the first word of the start phrase to the last word of
the end phrase (searched in order, after the previous range).
"""
import array, json, math, re, sys, wave

voice_path, words_path, out_dir, config_path = sys.argv[1:5]
cfg = json.load(open(config_path))
FPS = 30
MAX_PAUSE = 0.55        # only pauses longer than this are cut down...
TAIL = 0.25             # ...keeping this much after a word (soft endings like "picky")
HEAD = 0.13             # ...and this much before the next one
MIN_CUT = 0.25          # never remove a sliver shorter than this (it sounds like a glitch)

# ---------------------------------------------------------------- audio
w = wave.open(voice_path, "rb")
RATE = w.getframerate()
assert w.getnchannels() == 1 and w.getsampwidth() == 2
samples = array.array("h", w.readframes(w.getnframes()))
w.close()
src_len = len(samples) / RATE

HOP = RATE // 100       # 10 ms
levels = []
for i in range(0, len(samples) - HOP, HOP):
    chunk = samples[i:i + HOP]
    e = sum(x * x for x in chunk[::4]) / (len(chunk) / 4)
    levels.append(10 * math.log10(e + 1.0))
srt = sorted(levels)
floor = srt[len(srt) // 10]
loud = srt[int(len(srt) * 0.95)]
thr = max(floor + 20.0, loud - 28.0)
speech = [l > thr for l in levels]
# breaths, clicks and other blips shorter than 0.15 s don't count as speech
i = 0
while i < len(speech):
    if speech[i]:
        k = i
        while k < len(speech) and speech[k]:
            k += 1
        if k - i < 15:
            for q in range(i, k):
                speech[q] = False
        i = k
    else:
        i += 1

# ---------------------------------------------------------------- words
words = json.load(open(words_path))["words"]
words = [x for x in words if x["w"].strip()]
for x in words:
    x["w"] = x["w"].strip()

# fix what the transcriber misheard, and match the script's spelling
FIX = cfg.get("fix", {})
text = [FIX.get(x["w"], x["w"]) for x in words]
for i, v in cfg.get("fix_at", {}).items():
    text[int(i)] = v
DROP = set()
for a, b, v in cfg.get("merge", []):
    text[a] = v
    DROP.update(range(a + 1, b + 1))


def norm(t):
    return re.sub(r"[^a-z0-9']", "", t.lower())


def find(phrase, after=0):
    """First (start, end) word indices of a phrase at or after a word index."""
    toks = [norm(t) for t in phrase.split()]
    idx = [i for i in range(len(text)) if i not in DROP]
    for p in range(len(idx)):
        if idx[p] < after:
            continue
        if all(p + k < len(idx) and norm(text[idx[p + k]]).startswith(toks[k]) for k in range(len(toks))):
            return idx[p], idx[p + len(toks) - 1]
    raise SystemExit(f"phrase not found after word {after}: {phrase!r}")


# fluffed bits come out of the audio and the captions
CUTS = []
for a_ph, b_ph in cfg.get("cut", []):
    a0, _ = find(a_ph)
    _, b1 = find(b_ph, a0)
    c0 = words[a0]["t"] - 0.04
    c1 = words[b1 + 1]["t"] - 0.08 if b1 + 1 < len(words) else src_len
    CUTS.append((c0, c1))
    DROP.update(range(a0, b1 + 1))
    print(f"cut {c0:.2f}-{c1:.2f}s: {' '.join(text[a0:b1 + 1])}")

HIGHLIGHT = set()
for h in cfg.get("highlight", []):
    if isinstance(h, int):
        HIGHLIGHT.add(h)
        continue
    at = 0
    while True:
        try:
            a, b = find(h, at)
        except SystemExit:
            break
        HIGHLIGHT.update(range(a, b + 1))
        at = b + 1

# quiet words ("of", "a", the end of "bit") can look like silence to the level
# detector, so every transcribed word is protected, with a little room either side
WORD_PRE, WORD_POST = 0.08, 0.15
# (the transcriber's timings are approximate: a word's "duration" often spans the
# pause before or after it. So each word protects two windows: its first 0.35 s,
# and the part of its span that is clearly speech)
def spans(x):
    out = [(x["t"] - WORD_PRE, x["t"] + min(x["d"], 0.35) + 0.1)]
    i0, i1 = int(x["t"] * 100), int((x["t"] + x["d"]) * 100) + 1
    i = max(i0, 0)
    while i < min(i1, len(levels)):          # each run of clear speech inside it
        if levels[i] > thr:
            k = i
            while k < len(levels) and levels[k] > thr:
                k += 1
            out.append((i / 100.0 - WORD_PRE, k / 100.0 + WORD_POST))
            i = k
        else:
            i += 1
    return out


protect = sorted(sp_ for x in words for sp_ in spans(x))


def free_part(c0, c1):
    """The longest stretch of (c0, c1) that no word touches."""
    gaps = [(c0, c1)]
    for p0, p1 in protect:
        nxt = []
        for g0, g1 in gaps:
            if p1 <= g0 or p0 >= g1:
                nxt.append((g0, g1))
                continue
            if p0 > g0:
                nxt.append((g0, p0))
            if p1 < g1:
                nxt.append((p1, g1))
        gaps = nxt
    return max(gaps, key=lambda g: g[1] - g[0], default=(c0, c0))

# ---------------------------------------------------------------- edit list
keep = []                            # [src_start, src_end]
first = max(0.0, words[0]["t"] - 0.18)
i = int(first * 100)
cur = first
n = len(speech)
j = i
while j < n:
    if speech[j]:
        j += 1
        continue
    k = j
    while k < n and not speech[k]:
        k += 1
    a, b = j / 100.0, k / 100.0
    if b - a > MAX_PAUSE and k < n and (b - HEAD) - (a + TAIL) >= MIN_CUT:
        cut0, cut1 = free_part(a + TAIL, b - HEAD)
        if cut1 - cut0 >= MIN_CUT:
            keep.append([cur, cut0])
            cur = cut1
    j = k
keep.append([cur, src_len])
for c0, c1 in CUTS:
    nk = []
    for a, b in keep:
        if b <= c0 or a >= c1:
            nk.append([a, b])
        else:
            if a < c0:
                nk.append([a, c0])
            if b > c1:
                nk.append([c1, b])
    keep = nk
keep = [s for s in keep if s[1] - s[0] > 0.02]


def out_time(t):
    acc = 0.0
    for a, b in keep:
        if t < a:
            return acc
        if t <= b:
            return acc + (t - a)
        acc += b - a
    return acc


def src_time(t):
    acc = 0.0
    for a, b in keep:
        if t <= acc + (b - a):
            return a + (t - acc)
        acc += b - a
    return keep[-1][1]


duration = sum(b - a for a, b in keep)

# ---------------------------------------------------------------- captions
W = [out_time(x["t"]) for x in words]
cap_words = [(text[i], i in HIGHLIGHT, W[i], i) for i in range(len(words)) if i not in DROP]
chunks = []
cur_c = []
for idx, (wd, hl, t, wi) in enumerate(cap_words):
    cur_c.append((wd, hl, t, wi))
    left = len(cap_words) - idx - 1
    punct = wd[-1] in ".,?!:"
    if left > 0 and (len(cur_c) >= 5 or (len(cur_c) >= 2 and punct)):
        chunks.append(cur_c)
        cur_c = []
if cur_c:
    chunks.append(cur_c)
cap = []
for ci, c in enumerate(chunks):
    t0 = c[0][2] - 0.05
    nxt = chunks[ci + 1][0][2] - 0.05 if ci + 1 < len(chunks) else duration
    last_wi = c[-1][3]
    t1 = min(nxt, out_time(words[last_wi]["t"] + min(words[last_wi]["d"], 0.7)) + 0.35)
    cap.append({"t0": round(t0, 3), "t1": round(t1, 3), "words": [[x[0], x[1]] for x in c]})


# ---------------------------------------------------------------- camera cuts
def wend(i):
    return out_time(words[i]["t"] + min(words[i]["d"], 0.6))


camera = []
at = 0
for start, end in cfg.get("camera", []):
    if start == "START":
        c0, a_idx = 0.0, 0
    elif isinstance(start, int):
        a_idx = start
        c0 = W[a_idx] - 0.05
    else:
        a_idx, _ = find(start, at)
        c0 = W[a_idx] - 0.05
    if end == "END":
        c1, b_idx = duration, len(words) - 1
    else:
        b_idx = end if isinstance(end, int) else find(end, a_idx)[1]
        c1 = wend(b_idx) + 0.1
    camera.append([max(0.0, c0), min(duration, c1)])
    at = b_idx + 1
frames = []                              # [output frame number, source time]
for a, b in camera:
    for f in range(int(math.floor(a * FPS)), int(math.ceil(b * FPS)) + 1):
        frames.append([f, round(src_time(f / FPS), 4)])

plan = {"fps": FPS, "duration": round(duration, 3), "words": [round(x, 3) for x in W],
        "ends": [round(wend(i), 3) for i in range(len(words))],
        "text": text, "captions": cap, "camera": [[round(a, 3), round(b, 3)] for a, b in camera]}
json.dump(plan, open(f"{out_dir}/plan.json", "w"))
json.dump({"frames": frames}, open(f"{out_dir}/camera_frames.json", "w"))
json.dump({"keep": keep}, open(f"{out_dir}/edit_list.json", "w"))

# ---------------------------------------------------------------- the cut voice track
FADE = int(0.008 * RATE)
out = array.array("h")
for a, b in keep:
    seg = samples[int(a * RATE):int(b * RATE)]
    n_s = len(seg)
    for q in range(n_s):
        g = 1.0
        if q < FADE:
            g = q / FADE
        elif q > n_s - FADE:
            g = (n_s - q) / FADE
        out.append(int(seg[q] * g))
# ---------------------------------------------------------------- voice clean-up
x = [v / 32768.0 for v in out]

# 1) high-pass at 90 Hz: removes the low thump of breath and plosives hitting the mic
def biquad_hp(sig, f0, q=0.707):
    w0 = 2 * math.pi * f0 / RATE
    al = math.sin(w0) / (2 * q)
    cw = math.cos(w0)
    b0, b1, b2 = (1 + cw) / 2, -(1 + cw), (1 + cw) / 2
    a0, a1, a2 = 1 + al, -2 * cw, 1 - al
    b0, b1, b2, a1, a2 = b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0
    y = [0.0] * len(sig)
    x1 = x2 = y1 = y2 = 0.0
    for i, v in enumerate(sig):
        o = b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1, y2, y1 = x1, v, y1, o
        y[i] = o
    return y
x = biquad_hp(x, 90.0)

# 2) breath softener: between phrases (no speech) the level drops by 14 dB,
#    opening 40 ms before speech so no word onset is clipped
hop = RATE // 100
lv = []
for i in range(0, len(x), hop):
    c = x[i:i + hop:4]
    lv.append(10 * math.log10(sum(v * v for v in c) / max(len(c), 1) * 32768.0 ** 2 + 1.0))
sp = [l > thr for l in lv]
i = 0
while i < len(sp):                      # blips under 0.15 s (breaths, clicks) are not speech
    if sp[i]:
        k2 = i
        while k2 < len(sp) and sp[k2]:
            k2 += 1
        if k2 - i < 15:
            for q2 in range(i, k2):
                sp[q2] = False
        i = k2
    else:
        i += 1
open_ = [False] * len(sp)
for wi, w_ in enumerate(words):             # never soften a word, however quietly it's said
    if wi in DROP:
        continue
    for a_, b_ in spans(w_):
        o0 = out_time(a_)
        o1 = out_time(b_)
        for q2 in range(max(0, int(o0 * 100)), min(len(sp), int(o1 * 100) + 1)):
            open_[q2] = True
for i, v in enumerate(sp):
    if v:
        for q2 in range(max(0, i - 4), min(len(sp), i + 13)):   # 40 ms before, 120 ms after
            open_[q2] = True
floor_gain = 10 ** (-14 / 20)
g = 1.0
gains = []
for v in open_:
    target = 1.0 if v else floor_gain
    g += (target - g) * (0.6 if target > g else 0.12)       # fast open, gentle close
    gains.append(g)
for i in range(len(x)):
    j2 = i // hop
    j3 = min(j2 + 1, len(gains) - 1)
    f = (i % hop) / hop
    x[i] *= gains[j2] * (1 - f) + gains[j3] * f

# 3) gentle levelling: 2.5:1 above -20 dBFS (RMS over 30 ms), then normalise
env = 0.0
att, rel = math.exp(-1 / (0.005 * RATE)), math.exp(-1 / (0.15 * RATE))
thr_lin = 10 ** (-20 / 20)
for i, v in enumerate(x):
    a2v = v * v
    env = att * env + (1 - att) * a2v if a2v > env else rel * env + (1 - rel) * a2v
    lvl = math.sqrt(env)
    if lvl > thr_lin:
        x[i] = v * (thr_lin * (lvl / thr_lin) ** (1 / 2.5)) / lvl
peak = max(1e-9, max(abs(v) for v in x))
k = 0.89 / peak
out = array.array("h", (int(max(-1.0, min(1.0, v * k)) * 32767) for v in x))
ow = wave.open(f"{out_dir}/voice_cut.wav", "wb")
ow.setnchannels(1)
ow.setsampwidth(2)
ow.setframerate(RATE)
ow.writeframes(out.tobytes())
ow.close()

print(f"source {src_len:.1f}s -> {duration:.1f}s ({len(keep)} pieces), threshold {thr:.1f} dB")
print("camera:", [[round(a, 2), round(b, 2)] for a, b in camera], f"{len(frames)} frames")
