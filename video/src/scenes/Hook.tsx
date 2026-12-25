import React from "react";
import { AbsoluteFill } from "remotion";
import { into, pop, tween } from "../motion";
import { rounded, sans, scenes, text } from "../theme";
import { glass, Glyph, Icon, Sfx, useTime, Words } from "../ui";

/** Clutter that gathers around the disk as the voice names it, then gets pulled in. */
const clutter: { at: number; x: number; y: number; name: string; size: string; glyph: Glyph; tint: string }[] = [
  { at: 2.55, x: 330, y: 250, name: "Browser cache", size: "1.8 GB", glyph: "box", tint: "#7a9cff" },
  { at: 2.7, x: 1590, y: 200, name: "App caches", size: "2.1 GB", glyph: "box", tint: "#7a9cff" },
  { at: 2.85, x: 250, y: 560, name: "Old logs", size: "412 MB", glyph: "doc", tint: "#7a9cff" },
  { at: 3.0, x: 1660, y: 480, name: "npm cache", size: "3.4 GB", glyph: "box", tint: "#7a9cff" },
  { at: 3.7, x: 540, y: 128, name: "Preferences", size: "Deleted app", glyph: "gear", tint: "#ffa640" },
  { at: 3.95, x: 1330, y: 90, name: "Containers", size: "Deleted app", glyph: "folder", tint: "#ffa640" },
  { at: 4.2, x: 470, y: 420, name: "Launch agent", size: "Deleted app", glyph: "power", tint: "#ffa640" },
  { at: 4.45, x: 1440, y: 350, name: "Saved state", size: "Deleted app", glyph: "clock", tint: "#ffa640" },
  { at: 5.75, x: 420, y: 700, name: "Report.pdf", size: "24 MB", glyph: "copies", tint: "#ff7fa0" },
  { at: 5.95, x: 1500, y: 640, name: "Report copy.pdf", size: "24 MB", glyph: "copies", tint: "#ff7fa0" },
  { at: 6.15, x: 1130, y: 730, name: "Report copy 2.pdf", size: "24 MB", glyph: "copies", tint: "#ff7fa0" },
  { at: 6.35, x: 935, y: 118, name: "Report final.pdf", size: "24 MB", glyph: "copies", tint: "#ff7fa0" },
];
const centre = { x: 960, y: 420 };
const pull = 6.72;

const Chip: React.FC<{ item: (typeof clutter)[number]; index: number }> = ({ item, index }) => {
  const t = useTime();
  if (t < item.at) return null;
  const p = pop(t, item.at, 13);
  const gone = tween(t, pull + index * 0.012, pull + 0.42 + index * 0.012, 0, 1, into);
  const fromX = item.x < centre.x ? -260 : 260;
  const x = item.x + fromX * (1 - p) + Math.sin(t * 1.1 + index) * 9;
  const y = item.y + Math.cos(t * 0.9 + index * 2) * 11;
  return (
    <div
      style={{
        position: "absolute",
        left: x + (centre.x - x) * gone,
        top: y + (centre.y - y) * gone,
        translate: "-50% -50%",
        scale: String((0.6 + 0.4 * p) * (1 - gone * 0.95)),
        rotate: `${Math.sin(index * 5) * 4 + gone * 50}deg`,
        opacity: Math.min(1, p * 1.4),
        display: "flex",
        alignItems: "center",
        gap: 18,
        padding: "16px 30px 16px 20px",
        borderRadius: 24,
        ...glass(item.tint, 0.16),
      }}
    >
      <Icon glyph={item.glyph} size={46} color={item.tint} tile="#1a2230" />
      <div>
        <div style={{ fontFamily: sans, fontWeight: 600, fontSize: 30, color: text.primary, whiteSpace: "nowrap" }}>{item.name}</div>
        <div style={{ fontFamily: sans, fontSize: 24, color: text.secondary, whiteSpace: "nowrap" }}>{item.size}</div>
      </div>
    </div>
  );
};

export const Hook: React.FC = () => {
  const t = useTime();
  const drawn = tween(t, 0.15, 1.5);
  const added = clutter.reduce((sum, item) => sum + Math.min(1, pop(t, item.at + 0.12, 20)), 0) / clutter.length;
  const used = 0.46 * drawn + 0.33 * added;
  const collapse = tween(t, pull + 0.1, 7.2, 0, 1, into);
  const r = 172;
  const around = 2 * Math.PI * r;
  const warm = Math.min(1, added * 1.1);
  const colour = `color-mix(in srgb, #ffa640 ${warm * 100}%, ${scenes.map.glow})`;
  return (
    <AbsoluteFill>
      <div style={{ position: "absolute", left: centre.x, top: centre.y, translate: "-50% -50%", scale: String((0.86 + 0.14 * drawn) * (1 - collapse)), opacity: drawn }}>
        <svg width={460} height={460} viewBox="-230 -230 460 460" style={{ display: "block", overflow: "visible" }}>
          <circle r={r} fill="rgba(10,14,20,.55)" stroke="rgba(255,255,255,.13)" strokeWidth={30} />
          <circle
            r={r}
            fill="none"
            stroke={colour}
            strokeWidth={30}
            strokeLinecap="round"
            strokeDasharray={`${around * used} ${around}`}
            transform="rotate(-90)"
            style={{ filter: `drop-shadow(0 0 22px ${colour})` }}
          />
        </svg>
        <div style={{ position: "absolute", inset: 0, display: "grid", placeContent: "center", textAlign: "center" }}>
          <div style={{ fontFamily: rounded, fontWeight: 800, fontSize: 100, letterSpacing: "-.03em", fontVariantNumeric: "tabular-nums", color: "#fff", lineHeight: 1 }}>{Math.round(used * 100)}%</div>
          <div style={{ fontFamily: sans, fontWeight: 500, fontSize: 30, color: text.secondary, marginTop: 6 }}>disk used</div>
        </div>
      </div>
      {clutter.map((item, i) => (
        <Chip key={item.name} item={item} index={i} />
      ))}
      <AbsoluteFill style={{ top: 850, textAlign: "center" }}>
        {(
          [
            ["Your Mac picks up a lot over time", 0.5, 2.35],
            ["Old caches", 2.5, 3.5],
            ["Leftovers from deleted apps", 3.62, 5.6],
            ["Copies of copies", 5.78, 6.85],
          ] as const
        ).map(([line, from, until]) =>
          t >= from && t < until + 0.3 ? (
            <Words key={line} at={from} until={until} size={104} style={{ position: "absolute", width: "100%" }}>
              {line}
            </Words>
          ) : null,
        )}
      </AbsoluteFill>
      {clutter.map((item, i) => (
        <Sfx key={item.name} name="pop" at={item.at} volume={0.13 + (i % 3) * 0.03} />
      ))}
      <Sfx name="whoosh-back" at={6.6} volume={0.4} />
    </AbsoluteFill>
  );
};
