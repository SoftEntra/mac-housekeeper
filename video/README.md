# Promo video

The 77-second product video for Mac Housekeeper, made with [Remotion](https://www.remotion.dev): 1920×1080 at 60 fps, with a voiceover, music and sound effects.

```sh
npm install
npm run assets   # copies the screenshots, icon and headline font, and makes the music and effects
npm run dev      # preview and scrub in the browser
npm run render   # → out/mac-housekeeper-promo.mp4 and .srt captions
```

You also need `ffmpeg`, and Python with `numpy`, `scipy` and `soundfile`. A render takes about 20 minutes: frames where Chrome dropped a layer are found and rendered again.

| To change | Edit | Then run |
|---|---|---|
| What the voice says, or whose it is | `scripts/voiceover.json` | `ELEVENLABS_API_KEY=… python scripts/voiceover.py`, then `npm run render -- --sound` |
| Music and sound effects | `scripts/audio.py` | `python scripts/audio.py` |
| When a scene starts | `src/timeline.ts` | |
| What a scene shows | `src/scenes/` | |
| App screenshots | `docs/screenshots/` | `npm run assets` |

The screens are the app's real screenshots. The scan progress and the monitor's gauges are redrawn over them so that they move, and end on the values in the screenshot (the scan ends at 100%). The files, sizes and the app in the hook, Uninstaller, My Files and Undo scenes are made up.

## Sources and licences

- The music and effects are synthesised by `scripts/audio.py`. No samples are used.
- The voice is "Eric" from [ElevenLabs](https://elevenlabs.io), made on a paid plan, which allows commercial use. The recordings are in `public/voice/`, so you need a key only to change them.
- SF Pro Rounded comes from macOS and is not in the repository.
- Remotion is free for individuals and for companies of up to three people. [Larger companies need a licence](https://www.remotion.dev/docs/license).
