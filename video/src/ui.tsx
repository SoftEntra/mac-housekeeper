import React from "react";
import { Audio } from "@remotion/media";
import { AbsoluteFill, Img, Sequence, staticFile, useCurrentFrame } from "remotion";
import { out, pop, pulse, track, tween } from "./motion";
import { rounded, sans, Scene, scenes, SceneKey, text } from "./theme";
import { FPS, OVERLAP } from "./timeline";

export const useTime = () => useCurrentFrame() / FPS;

/** A sound effect at `at` seconds. */
export const Sfx: React.FC<{ name: string; at: number; volume?: number }> = ({ name, at, volume = 0.5 }) => (
  <Sequence from={Math.round(at * FPS)} name={`♪ ${name}`} layout="none">
    <Audio src={staticFile(`sfx/${name}.wav`)} volume={volume} />
  </Sequence>
);

// ---------- glyphs: drawn for the video, on a 24 px grid ----------
const star = (x: number, y: number, r: number) => {
  const k = r * 0.17;
  return `M${x} ${y - r}C${x + k * 0.65} ${y - k * 2} ${x + k * 2} ${y - k * 0.65} ${x + r} ${y}C${x + k * 2} ${y + k * 0.65} ${x + k * 0.65} ${y + k * 2} ${x} ${y + r}C${x - k * 0.65} ${y + k * 2} ${x - k * 2} ${y + k * 0.65} ${x - r} ${y}C${x - k * 2} ${y - k * 0.65} ${x - k * 0.65} ${y - k * 2} ${x} ${y - r}Z`;
};
const line = { fill: "none", stroke: "currentColor", strokeWidth: 2, strokeLinecap: "round", strokeLinejoin: "round" } as const;

export const glyphs = {
  sparkle: <path d={star(12, 12, 10)} />,
  bubbles: (
    <>
      <circle cx="12.4" cy="12.6" r="4.1" />
      <circle cx="17.6" cy="6.8" r="3.2" />
      <circle cx="5" cy="11" r="2.1" />
      <circle cx="8.4" cy="19" r="2.3" />
      <path d={star(8, 5, 2.8)} />
      <path d={star(18, 17.6, 3.2)} />
    </>
  ),
  shield: (
    <>
      <path d="M12 2.2 20.2 5v6.4c0 5-3.3 8.6-8.2 10.4-4.9-1.8-8.2-5.4-8.2-10.4V5Z" />
      <path d="m8.3 11.9 2.7 2.7 4.9-5.5" fill="none" stroke="var(--tile)" strokeWidth="2.1" strokeLinecap="round" strokeLinejoin="round" />
    </>
  ),
  gauge: (
    <>
      <circle cx="12" cy="12" r="9" {...line} strokeWidth={2.2} />
      <path d="M11 13.8 16 7.8 13.2 15Z" stroke="currentColor" strokeWidth="1" strokeLinejoin="round" />
      <circle cx="7" cy="12.5" r="1" />
      <circle cx="8.5" cy="8.6" r="1" />
      <circle cx="12" cy="7" r="1" />
    </>
  ),
  apps: (
    <>
      <rect x="3" y="3" width="8.2" height="8.2" rx="2.2" />
      <rect x="12.8" y="3" width="8.2" height="8.2" rx="2.2" />
      <rect x="3" y="12.8" width="8.2" height="8.2" rx="2.2" />
      <rect x="12.8" y="12.8" width="8.2" height="8.2" rx="2.2" />
    </>
  ),
  folder: (
    <>
      <path d="M2.5 6.5a2 2 0 0 1 2-2h4.3l2 2h8.7a2 2 0 0 1 2 2V18a2 2 0 0 1-2 2h-15a2 2 0 0 1-2-2Z" />
      <path d="M5 9.6h14" stroke="var(--tile)" strokeWidth="1.5" strokeLinecap="round" />
    </>
  ),
  pie: (
    <>
      <path d="M11 3.1a9 9 0 1 0 5.7 15.5L11 12.6Z" />
      <path d="M13 2.9v8.3l7.6-3.5A9 9 0 0 0 13 2.9Z" />
      <path d="M21.3 9.6 14 13l4.3 4.5a9 9 0 0 0 3-7.9Z" />
    </>
  ),
  trash: (
    <>
      <path d="M3.5 6h17M9 6V4.2A1.2 1.2 0 0 1 10.2 3h3.6A1.2 1.2 0 0 1 15 4.2V6" {...line} />
      <path d="M5.2 8h13.6l-1 11.2a2 2 0 0 1-2 1.8H8.2a2 2 0 0 1-2-1.8Z" />
      <path d="M9.8 11v6.8M14.2 11v6.8" stroke="var(--tile)" strokeWidth="1.5" strokeLinecap="round" />
    </>
  ),
  copies: (
    <>
      <path d="M4 8.5A1.5 1.5 0 0 1 5.5 7H7v9.5A2.5 2.5 0 0 0 9.5 19H14v1.5a1.5 1.5 0 0 1-1.5 1.5h-7A1.5 1.5 0 0 1 4 20.5Z" />
      <path d="M8.8 3.5A1.5 1.5 0 0 1 10.3 2H15v4.5A1.5 1.5 0 0 0 16.5 8H21v7.7a1.5 1.5 0 0 1-1.5 1.5h-9.2a1.5 1.5 0 0 1-1.5-1.5Z" />
      <path d="M16.6 2 21 6.4h-4.4Z" />
    </>
  ),
  photo: (
    <>
      <rect x="2.5" y="4.5" width="19" height="15" rx="2.5" />
      <circle cx="8" cy="9.5" r="1.7" fill="var(--tile)" />
      <path d="m5 17 5-4.8 3 2.7 3-3.2 3.5 5.3Z" fill="var(--tile)" />
    </>
  ),
  gear: (
    <>
      <circle cx="12" cy="12" r="6.2" {...line} strokeWidth={3} />
      <path d="M12 1.8v3M12 19.2v3M1.8 12h3M19.2 12h3M4.8 4.8l2.1 2.1M17.1 17.1l2.1 2.1M4.8 19.2l2.1-2.1M17.1 6.9l2.1-2.1" {...line} strokeWidth={2.8} />
    </>
  ),
  doc: (
    <>
      <path d="M5 3.8A1.8 1.8 0 0 1 6.8 2H13v5.2A1.8 1.8 0 0 0 14.8 9H19v11.2a1.8 1.8 0 0 1-1.8 1.8H6.8A1.8 1.8 0 0 1 5 20.2Z" />
      <path d="M14.5 2 19 7.5h-4.5Z" />
    </>
  ),
  box: (
    <>
      <rect x="2.5" y="4" width="19" height="4.6" rx="1.4" />
      <path d="M4 10h16v8.5a1.8 1.8 0 0 1-1.8 1.8H5.8A1.8 1.8 0 0 1 4 18.5Z" />
      <path d="M9.5 13.2h5" stroke="var(--tile)" strokeWidth="1.8" strokeLinecap="round" />
    </>
  ),
  power: <path d="M12 2.8v8.4M6.6 6.2a8 8 0 1 0 10.8 0" {...line} strokeWidth={2.6} />,
  pulse: <path d="M2 12.5h4.2l2.6-7.3 5 14.2 2.9-8.6 1.3 1.7h4" {...line} strokeWidth={2.3} />,
  clock: <path d="M4 7.5a9 9 0 1 1-1 4.5M3 3.8v4.2h4.2M12 7v5.3l3.4 2" {...line} strokeWidth={2.3} />,
  cloud: <path d="M7 19a4.8 4.8 0 0 1-.6-9.5A6.2 6.2 0 0 1 18.3 9 5 5 0 0 1 17.6 19Z" />,
  refresh: <path d="M4 10.5A8.3 8.3 0 0 1 19 7M20 13.5A8.3 8.3 0 0 1 5 17M19.6 3.2V7.4h-4.2M4.4 20.8v-4.2h4.2" {...line} strokeWidth={2.3} />,
  puzzle: <path d="M9.5 4.5a2.3 2.3 0 0 1 4.6 0V6H18a1.5 1.5 0 0 1 1.5 1.5v3.3H18a2.3 2.3 0 0 0 0 4.6h1.5V19a1.5 1.5 0 0 1-1.5 1.5H5.5A1.5 1.5 0 0 1 4 19V7.5A1.5 1.5 0 0 1 5.5 6h4Z" />,
  eyeOff: (
    <>
      <path d="M12 5C6.5 5 2.8 9.3 1.6 12 2.8 14.7 6.5 19 12 19s9.2-4.3 10.4-7C21.2 9.3 17.5 5 12 5Z" />
      <circle cx="12" cy="12" r="3.5" fill="var(--tile)" />
      <path d="m4 20.5 16-17" stroke="var(--tile)" strokeWidth="4" />
      <path d="m4 20.5 16-17" {...line} />
    </>
  ),
  lock: (
    <>
      <rect x="4.5" y="10.2" width="15" height="11" rx="2.4" />
      <path d="M8 10V7a4 4 0 0 1 8 0v3" {...line} strokeWidth={2.3} />
    </>
  ),
  wrench: <path d="M20.7 6.6a5.6 5.6 0 0 1-7.5 7L7 19.8a2.2 2.2 0 0 1-3.1-3.1L10.2 10.5a5.6 5.6 0 0 1 7-7.5L13.9 6.4l.6 2.9 2.9.6Z" />,
  check: <path d="m5 12.8 4.6 4.6L19.2 7" {...line} strokeWidth={3.2} />,
  undo: <path d="M8.5 4 4 8.5 8.5 13M4.5 8.5H14a5.5 5.5 0 0 1 0 11h-4" {...line} strokeWidth={2.5} />,
  note: (
    <>
      <path d="M9 18.2V5.4L19.5 3v12.8" {...line} strokeWidth={2.2} />
      <circle cx="6.5" cy="18.2" r="2.9" />
      <circle cx="17" cy="15.8" r="2.9" />
    </>
  ),
} as const;
export type Glyph = keyof typeof glyphs;

export const Icon: React.FC<{ glyph: Glyph; size: number; color?: string; tile?: string }> = ({ glyph, size, color = "#fff", tile = "#0004" }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill="currentColor" style={{ color, ["--tile" as string]: tile, display: "block", flex: "none" }}>
    {glyphs[glyph]}
  </svg>
);

/** The app's gradient squircle with a white glyph (GlyphTile in Icons.swift). */
export const Tile: React.FC<{ glyph: Glyph; colors: Pick<Scene, "top" | "bottom">; size: number; glow?: number; style?: React.CSSProperties }> = ({
  glyph,
  colors,
  size,
  glow = 0.45,
  style,
}) => (
  <div
    style={{
      width: size,
      height: size,
      flex: "none",
      borderRadius: size * 0.235,
      display: "grid",
      placeItems: "center",
      background: `radial-gradient(circle at 50% -10%, rgba(255,255,255,.28), transparent 85%), linear-gradient(${colors.top}, ${colors.bottom})`,
      boxShadow: `inset 0 ${size / 44}px 0 rgba(255,255,255,.45), inset 0 0 0 ${size / 60}px rgba(255,255,255,.12), 0 ${size * 0.08}px ${size * 0.45}px ${withAlpha(colors.top, glow)}`,
      ...style,
    }}
  >
    <Icon glyph={glyph} size={size * 0.62} tile={mix(colors.top, colors.bottom)} />
  </div>
);

const channels = (hex: string) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16));
export const withAlpha = (hex: string, alpha: number) => `rgba(${channels(hex).join(",")},${alpha})`;
const mix = (a: string, b: string) => `rgb(${channels(a).map((v, i) => Math.round((v + channels(b)[i]) / 2)).join(",")})`;

/** Frosted glass: a lit top edge over the scene's own colour. */
export const glass = (tint = "#ffffff", strength = 0.1): React.CSSProperties => ({
  background: `linear-gradient(${withAlpha(tint, strength * 1.5)}, ${withAlpha(tint, strength * 0.8)})`,
  boxShadow: "inset 0 1.5px 0 rgba(255,255,255,.28), inset 0 0 0 1px rgba(255,255,255,.12), 0 18px 50px rgba(0,0,0,.3)",
});
/** The same, but opaque enough to stay readable on top of a screenshot. */
export const solidGlass = (scene: Scene): React.CSSProperties => ({
  background: `linear-gradient(${withAlpha(scene.a, 0.95)}, ${withAlpha(scene.base, 0.95)})`,
  boxShadow: `inset 0 1.5px 0 rgba(255,255,255,.34), inset 0 0 0 1.5px ${withAlpha(scene.glow, 0.32)}, 0 24px 70px rgba(0,0,0,.55)`,
});

/** Words that rise in one after another. */
export const Words: React.FC<{ children: string; at: number; until?: number; stagger?: number; size: number; style?: React.CSSProperties; accent?: string }> = ({
  children,
  at,
  until,
  stagger = 0.055,
  size,
  style,
  accent,
}) => {
  const t = useTime();
  const leave = until === undefined ? 0 : tween(t, until, until + 0.25);
  return (
    <div
      style={{
        fontFamily: rounded,
        fontWeight: 800,
        fontSize: size,
        lineHeight: 1.08,
        letterSpacing: "-.022em",
        color: text.primary,
        whiteSpace: "nowrap",
        opacity: 1 - leave,
        translate: `0 ${-leave * 26}px`,
        ...style,
      }}
    >
      {children.split(" ").map((word, i) => {
        const p = tween(t, at + i * stagger, at + i * stagger + 0.6);
        const highlighted = accent !== undefined && word.startsWith("*");
        return (
          <span
            key={i}
            style={{
              display: "inline-block",
              marginRight: ".26em",
              paddingBottom: ".12em",
              opacity: p,
              translate: `0 ${(1 - p) * size * 0.55}px`,
              ...(highlighted ? { background: accent, WebkitBackgroundClip: "text", color: "transparent" } : null),
            }}
          >
            {highlighted ? word.slice(1) : word}
          </span>
        );
      })}
    </div>
  );
};

/** The name of the feature on screen, bottom left. */
export const FeatureLabel: React.FC<{ glyph: Glyph; scene: SceneKey; title: string; line: string; at: number; until: number }> = ({ glyph, scene, title, line, at, until }) => {
  const t = useTime();
  const p = pop(t, at, 17);
  const leave = tween(t, until, until + 0.3, 0, 1);
  return (
    <div
      style={{
        position: "absolute",
        left: 72,
        bottom: 64,
        display: "flex",
        alignItems: "center",
        gap: 28,
        padding: "22px 44px 22px 24px",
        borderRadius: 36,
        opacity: Math.min(1, p) * (1 - leave),
        translate: `${(1 - p) * -90}px ${leave * 40}px`,
        ...solidGlass(scenes[scene]),
      }}
    >
      <Tile glyph={glyph} colors={scenes[scene]} size={96} />
      <div>
        <div style={{ fontFamily: rounded, fontWeight: 800, fontSize: 52, letterSpacing: "-.02em", color: text.primary, lineHeight: 1.1 }}>{title}</div>
        <div style={{ fontFamily: sans, fontWeight: 500, fontSize: 32, color: text.secondary, marginTop: 4 }}>{line}</div>
      </div>
    </div>
  );
};

// ---------- app window ----------
export type CameraKey = { t: number; x: number; y: number; s: number };
export const SHOT = { w: 2560, h: 1600 };
const ShotScale = React.createContext(1);

/**
 * An app window filmed by a moving camera. `x`/`y` is the point of the 2560×1600 screenshot at the centre of the frame
 * and `s` is the zoom. Children are drawn in screenshot pixels, so overlays stick to the interface.
 */
export const Shot: React.FC<{ camera: CameraKey[]; tilt?: number; lift?: number; glow: string; opacity?: number; children: React.ReactNode }> = ({
  camera,
  tilt = 0,
  lift = 0,
  glow,
  opacity = 1,
  children,
}) => {
  const t = useTime();
  const s = Math.exp(track(t, camera.map((k) => [k.t, Math.log(k.s)] as const)));
  const x = track(t, camera.map((k) => [k.t, k.x] as const));
  const y = track(t, camera.map((k) => [k.t, k.y] as const));
  return (
    <AbsoluteFill style={{ perspective: 2200, opacity }}>
      <AbsoluteFill style={{ transform: `translateY(${lift}px) rotateX(${tilt}deg)`, transformOrigin: "50% 100%" }}>
        <div
          style={{
            position: "absolute",
            left: 0,
            top: 0,
            width: SHOT.w,
            height: SHOT.h,
            transformOrigin: "0 0",
            transform: `translate(${960 - x * s}px, ${540 - y * s}px) scale(${s})`,
            borderRadius: 44,
            boxShadow: `0 0 0 2px rgba(255,255,255,.14), 0 60px 160px rgba(0,0,0,.6), 0 0 260px ${withAlpha(glow, 0.32)}`,
          }}
        >
          <div style={{ position: "absolute", inset: 0, overflow: "hidden", borderRadius: 44 }}>
            <ShotScale.Provider value={s}>{children}</ShotScale.Provider>
          </div>
        </div>
      </AbsoluteFill>
    </AbsoluteFill>
  );
};

export const Screen: React.FC<{ name: string; opacity?: number; children?: React.ReactNode }> = ({ name, opacity = 1, children }) =>
  opacity <= 0 ? null : (
    <div style={{ position: "absolute", inset: 0, opacity }}>
      <Img src={staticFile(`shots/${name}.webp`)} style={{ position: "absolute", width: SHOT.w, height: SHOT.h }} />
      {children}
    </div>
  );

/** The pointer. Inside a Shot it moves in screenshot pixels but keeps its size on screen. */
export const Cursor: React.FC<{ path: [t: number, x: number, y: number][]; clicks?: number[]; from: number; until: number }> = ({ path, clicks = [], from, until }) => {
  const t = useTime();
  const s = React.useContext(ShotScale);
  const x = track(t, path.map((p) => [p[0], p[1]] as const));
  const y = track(t, path.map((p) => [p[0], p[2]] as const));
  const press = Math.max(0, ...clicks.map((c) => pulse(t, c - 0.09, c + 0.16, 0.08)));
  const size = 60 / s;
  return (
    <div style={{ position: "absolute", left: x, top: y, opacity: pulse(t, from, until, 0.2) }}>
      {clicks.map((c) => {
        const p = tween(t, c, c + 0.6);
        return t < c || p >= 1 ? null : (
          <div
            key={c}
            style={{
              position: "absolute",
              width: 2 * size * p * 1.3,
              height: 2 * size * p * 1.3,
              left: -size * p * 1.3,
              top: -size * p * 1.3,
              borderRadius: "50%",
              border: `${3 / s}px solid rgba(255,255,255,${0.9 * (1 - p)})`,
            }}
          />
        );
      })}
      <svg width={size} height={size} viewBox="0 0 24 24" style={{ position: "absolute", left: -size * 0.2, top: -size * 0.1, scale: String(1 - press * 0.16), transformOrigin: "20% 10%", filter: `drop-shadow(0 ${3 / s}px ${5 / s}px rgba(0,0,0,.5))` }}>
        <path d="M5 2.5v16.2l4-3.7 2.5 6 3-1.2-2.5-5.9h5.5Z" fill="#000" stroke="#fff" strokeWidth="1.4" strokeLinejoin="round" />
      </svg>
    </div>
  );
};

/** A glowing outline around part of a screenshot. */
export const Outline: React.FC<{ x: number; y: number; w: number; h: number; from: number; until: number; color: string; radius?: number }> = ({ x, y, w, h, from, until, color, radius = 22 }) => {
  const t = useTime();
  const p = pulse(t, from, until, 0.18);
  const grow = (1 - tween(t, from, from + 0.4, 0, 1, out)) * 18;
  return p <= 0 ? null : (
    <div
      style={{
        position: "absolute",
        left: x - grow,
        top: y - grow,
        width: w + grow * 2,
        height: h + grow * 2,
        borderRadius: radius,
        opacity: p,
        background: withAlpha(color, 0.07),
        boxShadow: `inset 0 0 0 4px ${color}, 0 0 60px ${withAlpha(color, 0.55)}`,
      }}
    />
  );
};

/** Four-point brand sparkles thrown out from a point. */
export const Burst: React.FC<{ x: number; y: number; at: number; radius: number; count?: number; color?: string; size?: number }> = ({ x, y, at, radius, count = 14, color = "#fff", size = 46 }) => {
  const t = useTime();
  if (t < at || t > at + 1.5) return null;
  return (
    <>
      {Array.from({ length: count }, (_, i) => {
        const p = tween(t, at, at + 1.1 + (i % 3) * 0.15);
        const angle = (i / count) * Math.PI * 2 + (i % 2) * 0.16;
        const r = radius * (0.45 + 0.55 * p) * (i % 2 ? 1 : 0.76);
        const s = size * (0.45 + ((i * 7) % 5) / 6) * Math.sin(Math.PI * tween(t, at, at + 1.1 + (i % 3) * 0.15, 0.12, 1, (n) => n ** 0.7));
        return (
          <svg key={i} viewBox="0 0 24 24" width={s} height={s} style={{ position: "absolute", left: x + Math.cos(angle) * r - s / 2, top: y + Math.sin(angle) * r - s / 2, filter: `drop-shadow(0 0 10px ${color})` }}>
            <path d={star(12, 12, 12)} fill={color} />
          </svg>
        );
      })}
    </>
  );
};

/** 0 → 1 while the next scene takes over. */
export const useLeave = (length: number) => tween(useTime(), length - 0.03, length + OVERLAP / FPS, 0, 1, (n) => n);

/** Fades a scene in, and out again over the start of the next one, with a slight push. `length` is in seconds. */
export const SceneFrame: React.FC<{ length: number; enter?: number; push?: number; children: React.ReactNode }> = ({ length, enter = 0.35, push = 0.06, children }) => {
  const t = useTime();
  const a = enter === 0 ? 1 : tween(t, 0, enter);
  const b = useLeave(length);
  return <AbsoluteFill style={{ opacity: a * (1 - b), scale: String(1 - (1 - a) * push + b * push * 1.6) }}>{children}</AbsoluteFill>;
};
