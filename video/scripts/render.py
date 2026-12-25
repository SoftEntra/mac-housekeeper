"""Renders the promo to out/mac-housekeeper-promo.mp4, with .srt captions beside it.

    npm run render
    npm run render -- --sound    only the sound has changed: keeps the picture of the last render

Chrome sometimes drops a layer for a single frame when the Mac is busy, which shows up as a flicker. So this renders to
separate images first, looks for frames that differ from both of their neighbours, renders those again and only then
encodes. Needs ffmpeg and numpy.
"""
import json
import pathlib
import re
import shutil
import subprocess
import sys

import numpy as np

root = pathlib.Path(__file__).parent.parent
out = root / "out"
frames, bundle = out / "frames", out / "bundle"
final = out / "mac-housekeeper-promo.mp4"
FPS = 60


def run(*args, **kwargs):
    return subprocess.run([str(a) for a in args], check=True, cwd=root, **kwargs)


def small(pattern):
    """All frames as small grey images."""
    data = run("ffmpeg", "-v", "error", "-i", pattern, "-vf", "scale=320:180:flags=area", "-pix_fmt", "gray", "-f", "rawvideo", "-", capture_output=True).stdout
    return np.frombuffer(data, np.uint8).reshape(-1, 180, 320).astype(np.int16)


def suspects(video):
    """Frames with a block of the picture that jumps away and straight back, for one frame or two."""
    def blocks(a, b):
        return np.abs(a - b).reshape(-1, 9, 20, 16, 20).mean((2, 4))

    found = set()
    for gap in (1, 2):
        before, after = blocks(video[1:-gap], video[:-gap - 1]), blocks(video[gap:-1], video[gap + 1:])
        across = blocks(video[gap + 1:], video[:-gap - 1])
        away = np.minimum(before, after)
        odd = ((away > 1.5) & (away > 3 * (across + 0.3))).any((1, 2))
        for n in np.where(odd)[0] + 1:
            found.update(range(n, n + gap))
    return sorted(int(n) for n in found)


def picture():
    shutil.rmtree(frames, ignore_errors=True)
    run("npx", "remotion", "render", bundle, "Promo", frames, "--sequence", "--image-format=jpeg", "--jpeg-quality=97", "--muted",
        "--image-sequence-pattern=[frame].[ext]", "--log=error")
    files = sorted(frames.glob("*.jpeg"))
    pattern = frames / f"%0{len(files[0].stem)}d.jpeg"
    checked = set()
    # Fixing a frame can expose the next one of a longer dropout, so go on until nothing new stands out. What still
    # stands out after a second render is movement.
    while odd := [n for n in suspects(small(pattern)) if n not in checked]:
        print(f"Rendering {len(odd)} of {len(files)} frames again: {odd}", flush=True)
        for n in odd:
            run("npx", "remotion", "still", bundle, "Promo", files[n], f"--frame={n}", "--image-format=jpeg", "--jpeg-quality=97", "--log=error")
        checked.update(odd)
    return pattern


def encode(video):
    sound, new = out / "mix.wav", out / "new.mp4"
    run("npx", "remotion", "render", bundle, "Promo", sound, "--codec=wav", "--log=error")
    # Mastered to about -14 LUFS, the level YouTube and most players aim for, with room left for lossy encoding.
    log = run("ffmpeg", "-hide_banner", "-nostats", "-i", sound, "-af", "ebur128", "-f", "null", "-", capture_output=True, text=True).stderr
    gain = -14 - float(re.findall(r"I:\s+(-?[\d.]+) LUFS", log)[-1])
    codec = ["-c:v", "copy"] if "--sound" in sys.argv else [
        "-vf", "scale=in_range=pc:out_range=tv:in_color_matrix=bt601:out_color_matrix=bt709,format=yuv420p",
        "-c:v", "libx264", "-preset", "slow", "-crf", 18, "-maxrate", "16M", "-bufsize", "32M",
        "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-color_range", "tv"]
    run("ffmpeg", "-v", "error", "-y", *video, "-i", sound, "-map", "0:v", "-map", "1:a", *codec,
        "-af", f"volume={gain}dB,alimiter=limit=0.8:level=false", "-ar", 48000, "-c:a", "aac", "-b:a", "256k",
        "-movflags", "+faststart", "-shortest", new)
    new.replace(final)


def captions():
    """One caption a phrase, timed as the voice speaks it."""
    lines = {line["id"]: line["phrases"] for line in json.loads((root / "scripts" / "voiceover.json").read_text())["lines"]}

    def stamp(s):
        ms = round(s * 1000)
        return f"{ms // 3600000:02}:{ms // 60000 % 60:02}:{ms // 1000 % 60:02},{ms % 1000:03}"

    blocks = []
    source = (root / "src" / "timeline.ts").read_text()
    for key, beat, offset, length in re.findall(r'line\("([\w-]+)", ([\d.]+), ([\d.]+), ([\d.]+)\)', source):
        start = float(beat) * 0.6 + float(offset)
        ends = [at for at, _ in lines[key][1:]] + [float(length)]
        for (at, text), end in zip(lines[key], ends):
            blocks.append(f"{len(blocks) + 1}\n{stamp(start + at)} --> {stamp(start + end)}\n{text}\n")
    final.with_suffix(".srt").write_text("\n".join(blocks))


def bundled():
    run("npx", "remotion", "bundle", f"--out-dir={bundle}", stdout=subprocess.DEVNULL)


bundled()
if "--sound" in sys.argv:
    video = ["-i", final]
else:
    video = ["-framerate", FPS, "-i", picture()]
encode(video)
captions()
print("Wrote", final)
