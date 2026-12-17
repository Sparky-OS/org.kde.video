#!/usr/bin/python3
"""For ci/playlist-gap.sh. Screenshots the workspace as fast as KWin allows for N seconds and classifies the
center pixel region of each: red, green, blue, black or other. Prints a run-length
sequence and the black-frame count. Usage: gapprobe.py SECONDS OUT.tsv"""
import os, sys, time
import dbus
from PIL import Image

bus = dbus.SessionBus()
# QImage formats: ARGB32 and RGB32 (4-6) are BGRA in memory on little-endian; with
# OpenGL compositing KWin sends RGBA8888 (16-18).
def raw_mode(meta):
    return "BGRA" if int(meta.get("format", 5)) in (4, 5, 6) else "RGBA"


shot = dbus.Interface(bus.get_object("org.kde.KWin", "/org/kde/KWin/ScreenShot2"), "org.kde.KWin.ScreenShot2")

def grab():
    r, w = os.pipe()
    meta = shot.CaptureWorkspace({"native-resolution": True}, dbus.types.UnixFd(w))
    os.close(w)
    with os.fdopen(r, "rb") as p:
        data = p.read()
    W, H, S = int(meta["width"]), int(meta["height"]), int(meta["stride"])
    img = Image.frombuffer("RGBA", (W, H), data, "raw", raw_mode(meta), S, 1).convert("RGB")
    box = img.crop((W // 4, H // 4, 3 * W // 4, H // 2)).resize((1, 1), Image.BOX)
    return box.getpixel((0, 0))

def name(c):
    r, g, b = c
    if max(c) < 40: return "black"
    if r > 150 and g < 90 and b < 90: return "red"
    if g > 150 and r < 90 and b < 90: return "green"
    if b > 150 and r < 90 and g < 90: return "blue"
    return "other%s" % (c,)

end = time.time() + float(sys.argv[1])
rows = []
t0 = time.time()
while time.time() < end:
    c = grab()
    rows.append((time.time() - t0, name(c), c))
with open(sys.argv[2], "w") as f:
    for t, n, c in rows:
        f.write("%.3f\t%s\t%s\n" % (t, n, c))
runs = []
for t, n, c in rows:
    if runs and runs[-1][0] == n: runs[-1][1] += 1
    else: runs.append([n, 1, t])
print("frames", len(rows), "interval_ms %.1f" % (1000 * rows[-1][0] / max(1, len(rows) - 1)))
print(" ".join("%s x%d@%.2f" % (n, k, t) for n, k, t in runs))
print("black_frames", sum(1 for r in rows if r[1] == "black"), "other_frames", sum(1 for r in rows if r[1].startswith("other")))
