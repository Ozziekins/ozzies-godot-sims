"""Builds the reel's audio from the sound log the reel writes (sounds.json):
every effect at its exact time, gain and pitch. Optionally lays scratch voice
lines (l01.wav...) on top at each line's start, for a pacing guide, or a whole
recorded voice-over (a .wav) from time 0.
Usage: python3 mix_track.py <sounds.json> <sfx dir> <seconds> <out.wav> [vo dir | voice.wav]"""
import array, json, math, sys, wave

RATE = 48000
log_path, sfx_dir, seconds, out_path = sys.argv[1:5]
vo_dir = sys.argv[5] if len(sys.argv) > 5 else None
log = json.load(open(log_path))
shift = log["first_frame_t"]
n = int(float(seconds) * RATE)
left = [0.0] * n
right = [0.0] * n


def load(path):
    w = wave.open(path, "rb")
    ch, width, rate = w.getnchannels(), w.getsampwidth(), w.getframerate()
    raw = w.readframes(w.getnframes())
    w.close()
    assert width == 2, path
    data = array.array("h", raw)
    mono = [data[i] / 32768.0 for i in range(0, len(data), ch)]
    return rate, mono


cache = {}


def place(samples, rate, start, gain, pitch=1.0, pan=0.0):
    step = rate * pitch / RATE
    count = int(len(samples) / step)
    base = int(start * RATE)
    gl = gain * math.cos((pan + 1) * math.pi / 4) * math.sqrt(2)
    gr = gain * math.sin((pan + 1) * math.pi / 4) * math.sqrt(2)
    for j in range(count):
        idx = base + j
        if idx < 0 or idx >= n:
            continue
        x = j * step
        k = int(x)
        s = samples[k] + (samples[min(k + 1, len(samples) - 1)] - samples[k]) * (x - k)
        left[idx] += s * gl
        right[idx] += s * gr


for i, (t, name, db, pitch) in enumerate(log["sounds"]):
    if name not in cache:
        cache[name] = load(f"{sfx_dir}/{name}.wav")
    rate, smp = cache[name]
    pan = ((i * 37) % 9 - 4) / 18.0          # a little stereo spread
    place(smp, rate, t - shift, 10 ** (db / 20.0), pitch, pan)

if vo_dir and vo_dir.endswith(".wav"):
    rate, smp = load(vo_dir)
    place(smp, rate, 0.0, 1.0)
elif vo_dir:
    for i, start in enumerate(log["starts"]):
        rate, smp = load(f"{vo_dir}/l{i + 1:02d}.wav")
        place(smp, rate, start - shift, 0.9)

peak = max(1e-9, max(max(abs(x) for x in left), max(abs(x) for x in right)))
k = min(1.0, 0.95 / peak)
out = array.array("h")
for a, b in zip(left, right):
    out.append(int(max(-1.0, min(1.0, a * k)) * 32767))
    out.append(int(max(-1.0, min(1.0, b * k)) * 32767))
w = wave.open(out_path, "wb")
w.setnchannels(2)
w.setsampwidth(2)
w.setframerate(RATE)
w.writeframes(out.tobytes())
w.close()
print(f"wrote {out_path} (peak {peak:.2f})")
