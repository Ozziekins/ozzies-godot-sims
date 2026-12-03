"""Turns a recorded voice-over (+ its word timings) into a reel plan.

- finds the pauses and cuts them down (an edit list over the source video)
- fixes the words the transcriber misheard and builds caption chunks
- marks where the reel cuts to the camera (the person talking)
- writes plan.json for the reel (reel.gd) and the cut voice track

Usage: python3 plan.py <voice.wav> <words.json> <out dir>
"""
import array, json, math, sys, wave

voice_path, words_path, out_dir = sys.argv[1:4]
FPS = 30
MAX_PAUSE = 0.30        # a pause longer than this is cut down...
PAD = 0.12              # ...keeping this much air either side of the speech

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
FIX = {"30": "thirty", "months.": "moths.", "Unfast": "On fast", "alil": "allele", "Globe": "Glow",
       "mods": "moths", "100000000": "a hundred million", "debateable.": "debatable.", "Is": "is",
       "Night": "night-shift", "nectar": "nectar,"}
text = [FIX.get(x["w"], x["w"]) for x in words]
NUM = {39: "two", 42: "seven", 128: "two", 134: "four", 307: "yeah,", 100: "Very"}
for i, v in NUM.items():
    text[i] = v
DROP = {102}                       # "shift" (merged into "night-shift")
text[252] = "moonflowers"          # "moon flowers"
DROP.add(253)

HIGHLIGHT = {21, 26, 39, 40, 53, 63, 72, 85, 97, 98, 109, 110, 112, 132, 133, 134, 140, 147,
             166, 167, 187, 197, 199, 200, 207, 209, 210, 228, 246, 247, 252, 261, 262, 272, 273, 282, 283}

# never cut a pause that contains the start of a word
starts = [x["t"] for x in words]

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
    if b - a > MAX_PAUSE and k < n:
        cut0, cut1 = a + PAD, b - PAD
        if not any(cut0 + 0.3 < s < cut1 - 0.3 for s in starts):
            keep.append([cur, cut0])
            cur = cut1
    j = k
keep.append([cur, src_len])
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


camera = [
    [0.0, W[9] - 0.06],                 # "Hi, I did a simulation I wanted to share."
    [W[131] - 0.05, wend(140) + 0.1],   # "and one in four of their babies... is a moonflower"
    [W[183] - 0.05, wend(187) + 0.12],  # "nothing glows like a moonflower"
    [W[271] - 0.05, wend(273) + 0.1],   # "That's gene flow."
    [W[284] - 0.05, duration],          # "I just gave them a cuter colour palette..." to the end
]
frames = []                              # [output frame number, source time]
for a, b in camera:
    for f in range(int(math.floor(a * FPS)), int(math.ceil(b * FPS)) + 1):
        frames.append([f, round(src_time(f / FPS), 4)])

plan = {"fps": FPS, "duration": round(duration, 3), "words": [round(x, 3) for x in W],
        "ends": [round(wend(i), 3) for i in range(len(words))],
        "captions": cap, "camera": [[round(a, 3), round(b, 3)] for a, b in camera]}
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
peak = max(1, max(abs(x) for x in out))
k = 0.89 * 32767 / peak
out = array.array("h", (int(x * k) for x in out))
ow = wave.open(f"{out_dir}/voice_cut.wav", "wb")
ow.setnchannels(1)
ow.setsampwidth(2)
ow.setframerate(RATE)
ow.writeframes(out.tobytes())
ow.close()

print(f"source {src_len:.1f}s -> {duration:.1f}s ({len(keep)} pieces), threshold {thr:.1f} dB")
print("camera:", [[round(a, 2), round(b, 2)] for a, b in camera], f"{len(frames)} frames")
