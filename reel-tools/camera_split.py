"""For a voice-over joined from several clips (combine.py): splits plan.py's
camera_frames.json into one list per clip, with times inside that clip, so
camera_frames can pull each from the right video.

Usage: python3 camera_split.py <camera_frames.json> <segments.json> <out dir>
Prints one line per clip: <video path> <frames json>
"""
import json, os, sys

frames = json.load(open(sys.argv[1]))["frames"]
segs = json.load(open(sys.argv[2]))["segments"]
out_dir = sys.argv[3]
def seg_at(t):
    seg = segs[0]
    for s in segs:
        if t >= s["out0"] - 1e-6:
            seg = s
    return seg


# each camera window (a run of consecutive frames) stays inside the clip that
# holds most of it, so its padding never flashes a frame of the neighbouring clip
runs = []
for n, t in frames:
    if runs and n == runs[-1][-1][0] + 1:
        runs[-1].append((n, t))
    else:
        runs.append([(n, t)])
per = {}
for run in runs:
    seg = seg_at(run[len(run) // 2][1])
    for n, t in run:
        src = seg["src0"] + (t - seg["out0"])
        src = max(seg["src0"], min(src, seg["src1"] - 0.02))
        per.setdefault(seg["video"], []).append([n, round(src, 4)])
for i, (video, fr) in enumerate(per.items()):
    path = os.path.join(out_dir, f"camera_frames_{i}.json")
    json.dump({"frames": fr}, open(path, "w"))
    print(video, path)
