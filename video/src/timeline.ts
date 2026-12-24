/** The music runs at 100 BPM, so at 60 fps one beat is exactly 36 frames. Every scene starts on a beat. */
export const FPS = 60;
export const BEAT = 36;
export const TOTAL_BEATS = 128;
/** Each scene stays this many frames into the next one, so that the picture never goes empty between them. */
export const OVERLAP = 15;

/** First beat and length in beats of each scene. The section starts in scripts/audio.py match these. */
export const BEATS = {
  hook: [0, 12],
  meet: [12, 10],
  tour: [22, 28], // Checkup (14), then System Junk (14)
  uninstall: [50, 12],
  map: [62, 10],
  files: [72, 10],
  watch: [82, 14], // Security Audit (6), then System Monitor (8)
  undo: [96, 12],
  trust: [108, 8],
  cta: [116, 12],
} as const;

/** When each voiceover line starts and how long it is, in seconds. */
const line = (id: string, beat: number, offset: number, length: number) => ({ id, start: (beat * BEAT) / FPS + offset, length });

export const VOICE = [
  line("01-hook", 0, 0.5, 6.38),
  line("02-meet", 12, 0.75, 4.06),
  line("03-checkup", 22, 0.5, 7.2),
  line("04-junk", 36, 0.35, 7.54),
  line("05-uninstall", 50, 0.5, 5.84),
  line("06-map", 62, 0.5, 4.12),
  line("07-files", 72, 0.4, 4.85),
  line("08-protect", 82, 0.35, 2.77),
  line("09-monitor", 88, 0.5, 3.22),
  line("10-undo", 96, 1.5, 4.01),
  line("11-trust", 108, 0.25, 4.25),
  line("12-cta", 116, 0.8, 3.31),
];
