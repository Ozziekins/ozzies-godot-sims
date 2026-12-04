"""Joins several phone clips into one voice-over source, for when a reel was
recorded in pieces.

Each clip's audio comes in twice (from voice_prep): raw, and through Apple's Voice
Isolation. They are blended (mostly isolated, a little raw so it still sounds like a
room and not a robot), trimmed to the speech, and levelled so every clip sits at the
same loudness. The result is one voice.wav that plan.py treats like a single take,
plus segments.json, which says where each piece of it came from, so camera frames
can be pulled from the right clip.

Usage: python3 combine.py <spec.json> <out dir>
spec: {"raw": "dir of raw wavs", "iso": "dir of isolated wavs", "words": "dir of per-clip words.json",
       "videos": "dir of the clips", "blend": 0.85,
       "segments": [["IMG_0151"], ["IMG_0154", null, "rumour"], ["IMG_0155"], ["IMG_0154", "say", null], ...]}
A segment is [clip, from word, to word, (seconds kept before the first word)]: null
means the clip's first / last word.
"""
import array, glob, json, math, os, re, sys, wave

spec = json.load(open(sys.argv[1]))
out_dir = sys.argv[2]
BLEND = spec.get("blend", 0.85)
TARGET = -20.0                 # speech loudness every clip is matched to (dBFS RMS)
PRE, POST = 0.40, 0.45         # room kept before the first word and after the last


def read(path):
    w = wave.open(path, "rb")
    rate = w.getframerate()
    s = array.array("h", w.readframes(w.getnframes()))
    w.close()
    return rate, [v / 32768.0 for v in s]


def norm(t):
    return re.sub(r"[^a-z0-9']", "", t.lower())


def find(words, phrase, last=False):
    toks = [norm(t) for t in phrase.split()]
    for i in range(len(words)):
        if all(i + k < len(words) and norm(words[i + k]["w"]).startswith(toks[k]) for k in range(len(toks))):
            return i + (len(toks) - 1 if last else 0)
    raise SystemExit(f"{phrase!r} not found")


def video_path(clip):
    hits = [p for p in glob.glob(os.path.join(spec["videos"], clip + ".*")) if p.lower().endswith(".mov")]
    return hits[0]


out = []
segments = []
RATE = None
for seg in spec["segments"]:
    clip, a, b, pre = (seg + [None, None, None])[:4]
    rate, raw = read(os.path.join(spec["raw"], clip + ".wav"))
    _, iso = read(os.path.join(spec["iso"], clip + ".wav"))
    RATE = RATE or rate
    n = min(len(raw), len(iso))
    x = [BLEND * iso[i] + (1 - BLEND) * raw[i] for i in range(n)]
    words = [w for w in json.load(open(os.path.join(spec["words"], clip + ".json")))["words"] if w["w"].strip()]
    i0 = 0 if a is None else find(words, a)
    i1 = len(words) - 1 if b is None else find(words, b, last=True)
    t0 = max(0.0, words[i0]["t"] - (PRE if pre is None else pre))
    t1 = min(n / rate, words[i1]["t"] + words[i1]["d"] + POST)
    if i0 > 0:                  # a piece from mid-clip: don't take the end of the word before
        t0 = max(t0, words[i0 - 1]["t"] + words[i0 - 1]["d"] + 0.05)
    if i1 < len(words) - 1:     # ...or the start of the word after
        t1 = min(t1, words[i1 + 1]["t"] - 0.08)
    piece = x[int(t0 * rate):int(t1 * rate)]
    # loudness of the speech in this piece (the louder half of its 10 ms frames)
    hop = rate // 100
    lv = sorted(sum(v * v for v in piece[k:k + hop:4]) / (hop / 4) for k in range(0, len(piece) - hop, hop))
    top = lv[len(lv) // 2:]
    db = 10 * math.log10(sum(top) / len(top) + 1e-12)
    gain = 10 ** (max(-12.0, min(12.0, TARGET - db)) / 20)
    fade = int(0.02 * rate)
    m = len(piece)
    for k in range(m):
        g = gain
        if k < fade:
            g *= k / fade
        elif k > m - fade:
            g *= (m - k) / fade
        piece[k] *= g
    segments.append({"clip": clip, "video": video_path(clip), "src0": round(t0, 4), "src1": round(t1, 4),
                     "out0": round(len(out) / rate, 4)})
    out += piece
    print(f"{clip:10s} {t0:6.2f}-{t1:6.2f}s  speech {db:6.1f} dB -> gain {20 * math.log10(gain):+5.1f} dB")

peak = max(abs(v) for v in out)
k = min(1.0, 0.95 / peak)
w = wave.open(os.path.join(out_dir, "voice.wav"), "wb")
w.setnchannels(1)
w.setsampwidth(2)
w.setframerate(RATE)
w.writeframes(array.array("h", (int(max(-1, min(1, v * k)) * 32767) for v in out)).tobytes())
w.close()
json.dump({"segments": segments}, open(os.path.join(out_dir, "segments.json"), "w"), indent=1)
print(f"voice.wav {len(out) / RATE:.1f}s from {len(segments)} pieces")
