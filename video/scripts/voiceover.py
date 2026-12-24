"""Generates the voiceover with ElevenLabs.

    pip install numpy soundfile
    ELEVENLABS_API_KEY=… python scripts/voiceover.py [line id …]

scripts/voiceover.json says which voice reads what. Each phrase there has the second at which it starts within its line:
the animations are timed to the words, so the pauses between phrases are stretched or trimmed to put them there.

Writes public/voice/<id>.wav, all at the same loudness, and puts their lengths into src/timeline.ts. Needs ffmpeg.
"""
import base64
import json
import os
import pathlib
import re
import subprocess
import sys
import urllib.request

import numpy as np
import soundfile as sf

RATE = 44_100
root = pathlib.Path(__file__).parent.parent
out = root / "public" / "voice"
script = json.loads((root / "scripts" / "voiceover.json").read_text())
lines = script["lines"]
key = os.environ.get("ELEVENLABS_API_KEY") or sys.exit("Set ELEVENLABS_API_KEY first.")


def words(line):
    return " ".join(text for _, text in line["phrases"])


def ffmpeg(*args, data=None):
    return subprocess.run(["ffmpeg", "-v", "error", *map(str, args)], input=data, capture_output=True, check=True).stdout


def speak(i):
    """The line as samples, with the start and end of every character. The neighbouring lines keep the delivery flowing."""
    body = {"text": words(lines[i]), "model_id": script["model"], "voice_settings": script["settings"],
            "previous_text": words(lines[i - 1]) if i else "", "next_text": words(lines[i + 1]) if i + 1 < len(lines) else ""}
    request = urllib.request.Request(f"https://api.elevenlabs.io/v1/text-to-speech/{script['voice']}/with-timestamps?output_format=mp3_44100_128",
                                     json.dumps(body).encode(), {"xi-api-key": key, "Content-Type": "application/json"})
    reply = json.loads(urllib.request.urlopen(request, timeout=120).read())
    sound = ffmpeg("-i", "pipe:0", "-ar", RATE, "-ac", 1, "-f", "f32le", "-", data=base64.b64decode(reply["audio_base64"]))
    times = reply["alignment"]
    return np.frombuffer(sound, "<f4"), times["character_start_times_seconds"], times["character_end_times_seconds"]


def phrases(line, sound, starts):
    """Cuts the take at the quietest moment before each phrase and trims the silence around the pieces."""
    window = RATE // 50
    level = np.sqrt(np.convolve(sound ** 2, np.ones(window) / window, "same"))
    text, cuts, at = words(line), [0], 0
    for _, phrase in line["phrases"][1:]:
        at = text.index(phrase, at + 1)
        onset = int(starts[at] * RATE)
        first = max(0, onset - int(0.35 * RATE))
        cuts.append(first + int(np.argmin(level[first:onset + int(0.04 * RATE)])))
    for a, b in zip(cuts, [*cuts[1:], len(sound)]):
        edges = np.flatnonzero(np.diff(np.r_[0, level[a:b] > 0.004, 0]))
        sounds = list(zip(edges[::2], edges[1::2]))
        while len(sounds) > 1 and sounds[-1][0] - sounds[-2][1] > 0.2 * RATE and sounds[-1][1] - sounds[-1][0] < 0.2 * RATE:
            sounds.pop()  # a click or a breath after the last word
        loud = (sounds[0][0], sounds[-1][1])
        piece = sound[a + max(0, loud[0] - RATE // 60):min(b, a + loud[-1] + RATE // 12)].copy()
        tempo = line.get("tempo", 1)
        if tempo != 1:
            piece = np.frombuffer(ffmpeg("-f", "f32le", "-ar", RATE, "-ac", 1, "-i", "pipe:0", "-af", f"atempo={tempo}", "-f", "f32le", "-", data=piece.tobytes()), "<f4").copy()
        ramp = RATE // 200
        piece[:ramp] *= np.linspace(0, 1, ramp)
        piece[-ramp:] *= np.linspace(1, 0, ramp)
        yield piece


def master(path, target=-16.0):
    """Evens out a line and brings it to `target` LUFS, so that no line is quieter than the next."""
    tone = "highpass=f=70,acompressor=threshold=-22dB:ratio=2.5:attack=6:release=110"
    log = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", path, "-af", f"{tone},apad=pad_dur=1,ebur128", "-f", "null", "-"],
                         capture_output=True, text=True, check=True).stderr
    loudness = float(re.findall(r"I:\s+(-?[\d.]+) LUFS", log)[-1])
    even = path.with_suffix(".even.wav")
    ffmpeg("-y", "-i", path, "-af", f"{tone},volume={target - loudness}dB,alimiter=limit=0.84:level=false", "-ar", RATE, even)
    even.replace(path)


out.mkdir(parents=True, exist_ok=True)
timeline = root / "src" / "timeline.ts"
for i, line in enumerate(lines):
    if sys.argv[1:] and line["id"] not in sys.argv[1:]:
        continue
    sound, starts, _ = speak(i)
    track, end, notes = np.zeros(0), 0, []
    for (at, phrase), piece in zip(line["phrases"], phrases(line, sound, starts)):
        begin = max(int(at * RATE), end + int(0.06 * RATE) if end else 0)  # never over the phrase before it
        if begin > at * RATE + 0.01 * RATE:
            notes.append(f"'{phrase}' starts {begin / RATE - at:.2f}s late")
        end = begin + len(piece)
        track = np.concatenate([track, np.zeros(begin - len(track)), piece])
    path = out / f"{line['id']}.wav"
    sf.write(path, track, RATE)
    master(path)
    length = round(len(track) / RATE, 2)
    source, changed = re.subn(rf'(line\("{line["id"]}", [\d.]+, [\d.]+, )[\d.]+', rf"\g<1>{length}", timeline.read_text())
    assert changed == 1, f"{line['id']} is not in {timeline}"
    timeline.write_text(source)
    print(f"{line['id']:14} {length:5.2f}s  {'; '.join(notes)}", flush=True)
