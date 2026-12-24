import { Easing, interpolate, spring } from "remotion";
import { FPS } from "./timeline";

const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;

/** All times below are seconds, local to the scene. */
export const out = Easing.bezier(0.16, 1, 0.3, 1);
export const inOut = Easing.bezier(0.65, 0, 0.2, 1);
export const into = Easing.bezier(0.6, 0, 0.9, 0.4);

export const tween = (t: number, start: number, end: number, from = 0, to = 1, easing: (n: number) => number = out) =>
  interpolate(t, [start, end], [from, to], { ...clamp, easing });

/** A spring from 0 to 1 that starts at `at`. Lower damping bounces more. */
export const pop = (t: number, at: number, damping = 14, stiffness = 160, mass = 0.7) =>
  t < at ? 0 : spring({ frame: (t - at) * FPS, fps: FPS, config: { damping, stiffness, mass } });

/** 0 → 1 → 0, for highlights. */
export const pulse = (t: number, start: number, end: number, ramp = 0.25) =>
  interpolate(t, [start, start + ramp, end - ramp, end], [0, 1, 1, 0], clamp);

/** Keyframes with an ease between each pair. */
export const track = (t: number, keys: readonly (readonly [number, number])[], easing: (n: number) => number = inOut) => {
  if (t <= keys[0][0]) return keys[0][1];
  for (let i = 1; i < keys.length; i++) {
    if (t <= keys[i][0]) return interpolate(t, [keys[i - 1][0], keys[i][0]], [keys[i - 1][1], keys[i][1]], { ...clamp, easing });
  }
  return keys[keys.length - 1][1];
};
