#!/bin/sh
# Fills public/ with what the video borrows from the rest of the repo and from macOS, and makes the music and effects.
# Run once before `npm run dev`. Needs ffmpeg, and Python with numpy, scipy and soundfile.
set -e
cd "$(dirname "$0")/.."
mkdir -p public/shots public/fonts
cp ../docs/screenshots/*.webp public/shots/
cp ../docs/branding/mac-housekeeper-hd.svg public/icon.svg
# The app's headline face. It ships with macOS and is not ours to redistribute, so it stays out of git.
cp /System/Library/Fonts/SFNSRounded.ttf public/fonts/
# Film grain, which keeps the dark gradients from banding. Larger than the frame so that it can jump about.
ffmpeg -v error -y -f lavfi -i "color=gray:s=2100x1260,format=gray,noise=alls=70:allf=t,format=gray" -frames:v 1 public/grain.png
python3 scripts/audio.py
