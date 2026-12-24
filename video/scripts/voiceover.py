"""Generates the voiceover with Kokoro, an open-source (Apache 2.0) text-to-speech model that runs locally.

    pip install kokoro-onnx soundfile numpy
    python scripts/voiceover.py <kokoro-v1.0.onnx> <voices-v1.0.bin>

Model files: https://github.com/thewh1teagle/kokoro-onnx/releases/tag/model-files-v1.0
Writes public/voice/<id>.wav, all at the same loudness, and prints how long each line is. Needs ffmpeg.
"""
import json
import pathlib
import re
import subprocess
import sys

import numpy as np
import soundfile as sf
from kokoro_onnx import Kokoro

here = pathlib.Path(__file__).parent
out = here.parent / "public" / "voice"
out.mkdir(parents=True, exist_ok=True)
script = json.loads((here / "voiceover.json").read_text())
kokoro = Kokoro(sys.argv[1], sys.argv[2])



def level(path, rate, target=-16.0):
    """Evens out a line and brings it to `target` LUFS, so that no line is quieter than the next."""
    tone = "highpass=f=70,acompressor=threshold=-22dB:ratio=3:attack=4:release=90"
    log = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", path, "-af", f"{tone},apad=pad_dur=1,ebur128", "-f", "null", "-"],
                         capture_output=True, text=True, check=True).stderr
    loudness = float(re.findall(r"I:\s+(-?[\d.]+) LUFS", log)[-1])
    even = path.with_suffix(".even.wav")
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", path, "-af", f"{tone},volume={target - loudness}dB,alimiter=limit=0.84:level=false",
                    "-ar", str(rate), even], check=True)
    even.replace(path)


for line in script["lines"]:
    samples, rate = kokoro.create(line["text"], voice=script["voice"], speed=script["speed"], lang="en-us")
    loud = np.where(np.abs(samples) > 0.01)[0]
    samples = samples[max(0, loud[0] - rate // 50): loud[-1] + rate // 8]
    samples = samples / np.max(np.abs(samples)) * 0.89
    sf.write(out / f"{line['id']}.wav", samples, rate)
    level(out / f"{line['id']}.wav", rate)
    print(f"{line['id']:14} {len(samples) / rate:5.2f}s")
