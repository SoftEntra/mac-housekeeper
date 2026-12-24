import React from "react";
import { AbsoluteFill, Img, staticFile } from "remotion";
import { inOut, pop, tween } from "../motion";
import { rounded, scenes, SceneKey, text } from "../theme";
import { Burst, glass, Glyph, SceneFrame, Sfx, Tile, useTime, withAlpha, Words } from "../ui";

export const areas: [Glyph, SceneKey][] = [
  ["bubbles", "cleanup"],
  ["shield", "protection"],
  ["gauge", "performance"],
  ["apps", "applications"],
  ["folder", "files"],
  ["pie", "map"],
];

export const AppIcon: React.FC<{ size: number; style?: React.CSSProperties }> = ({ size, style }) => (
  <Img src={staticFile("icon.svg")} style={{ width: size, height: size, display: "block", ...style }} />
);

/** The areas of the app circling its icon, as they circle the laptop on the Checkup screen. */
export const Orbit: React.FC<{ x: number; y: number; at: number; front: boolean; rx: number; ry: number; size: number }> = ({ x, y, at, front, rx, ry, size }) => {
  const t = useTime();
  const open = tween(t, at, at + 1.3);
  return (
    <>
      {!front && (
        <svg width={1920} height={1080} style={{ position: "absolute", inset: 0 }}>
          <ellipse cx={x} cy={y} rx={rx * open} ry={ry * open} fill="none" stroke="rgba(255,255,255,.2)" strokeWidth={2} />
        </svg>
      )}
      {areas.map(([glyph, scene], i) => {
        const angle = (i / areas.length) * Math.PI * 2 + (t - at) * 0.42 + (1 - open) * -2.4;
        const depth = Math.sin(angle);
        if (depth > 0 !== front) return null;
        const p = pop(t, at + i * 0.06, 15);
        const s = size * (0.86 + depth * 0.2);
        return (
          <Tile
            key={glyph}
            glyph={glyph}
            colors={scenes[scene]}
            size={s}
            glow={0.6}
            style={{ position: "absolute", left: x + Math.cos(angle) * rx * open - s / 2, top: y + depth * ry * open - s / 2, scale: String(p), filter: `brightness(${0.82 + (depth + 1) * 0.1})` }}
          />
        );
      })}
    </>
  );
};

const promises: [string, number][] = [
  ["Free", 2.52],
  ["Open source", 2.98],
  ["Shows its work", 4.45],
];

export const Meet: React.FC = () => {
  const t = useTime();
  const p = pop(t, 0, 11, 140);
  const rise = tween(t, 0.55, 1.35, 0, 1, inOut);
  const y = 480 - rise * 130;
  const flash = tween(t, 0, 0.9, 1, 0);
  return (
    <SceneFrame length={6} enter={0} push={0.12}>
      <AbsoluteFill style={{ background: `radial-gradient(circle 1000px at 960px ${y}px, ${withAlpha("#c9b8ff", 0.75 * flash)}, transparent)` }} />
      <AbsoluteFill style={{ background: `radial-gradient(circle 620px at 960px ${y}px, ${withAlpha("#8a6cff", 0.42 * Math.min(1, p))}, transparent)` }} />
      <Orbit x={960} y={y + 20} at={0.75} front={false} rx={690} ry={120} size={124} />
      <AppIcon size={440} style={{ position: "absolute", left: 740, top: y - 220, scale: String(p), rotate: `${(1 - p) * -14}deg` }} />
      <Orbit x={960} y={y + 20} at={0.75} front rx={690} ry={120} size={124} />
      <Burst x={960} y={y} at={0.05} radius={520} count={18} size={64} />
      <AbsoluteFill style={{ top: 628, alignItems: "center" }}>
        <Words at={0.95} size={150}>
          Mac Housekeeper
        </Words>
      </AbsoluteFill>
      <AbsoluteFill style={{ top: 858, flexDirection: "row", justifyContent: "center", gap: 28 }}>
        {promises.map(([label, at]) => {
          const q = pop(t, at, 13);
          return (
            <div
              key={label}
              style={{ height: 92, padding: "0 44px", borderRadius: 46, display: "flex", alignItems: "center", fontFamily: rounded, fontWeight: 700, fontSize: 46, color: text.primary, opacity: Math.min(1, q * 1.3), scale: String(0.7 + 0.3 * q), ...glass("#b4a6ff", 0.2) }}
            >
              {label}
            </div>
          );
        })}
      </AbsoluteFill>
      <Sfx name="reveal" at={0} volume={0.6} />
      <Sfx name="whoosh-soft" at={0.65} volume={0.3} />
      {promises.map(([label, at]) => (
        <Sfx key={label} name="tick" at={at} volume={0.35} />
      ))}
    </SceneFrame>
  );
};
