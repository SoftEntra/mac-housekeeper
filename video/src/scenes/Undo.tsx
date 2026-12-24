import React from "react";
import { AbsoluteFill } from "remotion";
import { inOut, into, out, pop, pulse, tween } from "../motion";
import { rounded, sans, scenes, text } from "../theme";
import { Burst, glass, Glyph, Icon, SceneFrame, Sfx, useTime, withAlpha } from "../ui";

const done = 2.4; // beat 100: the music lands here
const press = 5.42; // "just undo"
const disc = { x: 960, y: 360 };
const pieces: Glyph[] = ["doc", "box", "folder", "doc", "box", "photo", "doc", "folder", "box", "doc", "folder", "box"];

const Key: React.FC<{ children: string; down: number; at: number }> = ({ children, down, at }) => {
  const p = pop(useTime(), at, 13);
  return (
    <div
      style={{
        width: 150,
        height: 150,
        borderRadius: 34,
        display: "grid",
        placeItems: "center",
        fontFamily: rounded,
        fontWeight: 700,
        fontSize: 78,
        color: "#0c3a29",
        background: "linear-gradient(#ffffff, #cfeadd)",
        translate: `0 ${down * 12}px`,
        scale: String(p),
        opacity: Math.min(1, p),
        boxShadow: `inset 0 -${4 - down * 3}px 0 rgba(0,60,40,.18), 0 ${14 - down * 12}px 0 #7fb39c, 0 ${30 - down * 16}px 50px rgba(0,0,0,.4)`,
      }}
    >
      {children}
    </div>
  );
};

export const Undo: React.FC = () => {
  const t = useTime();
  const fill = tween(t, 0.35, done, 0, 1, inOut);
  const back = tween(t, press + 0.1, press + 1.0, 0, 1, inOut);
  const check = pop(t, done, 11);
  const amount = 3.48 * tween(t, 0.35, done, 0, 1, inOut) * (1 - back);
  const r = 190;
  const around = 2 * Math.PI * r;
  const flash = t < done ? 0 : tween(t, done, done + 0.9, 0.5, 0);
  const down = pulse(t, press - 0.06, press + 0.3, 0.07);
  const restored = back > 0.5;
  return (
    <SceneFrame length={7.2}>
      <AbsoluteFill style={{ background: `radial-gradient(circle 1100px at ${disc.x}px ${disc.y}px, ${withAlpha(scenes.success.glow, flash)}, transparent)` }} />
      {/* files gather into the ring, then fly back out on undo */}
      {pieces.map((glyph, i) => {
        const angle = Math.PI * (0.94 + (i / (pieces.length - 1)) * 1.12); // from the left, over the top, to the right
        const far = 900 + (i % 3) * 130;
        const inward = tween(t, 0.1 + i * 0.1, 1.15 + i * 0.1, 0, 1, into);
        const outward = tween(t, press + 0.12 + i * 0.02, press + 1.1 + i * 0.02, 0, 1, out);
        const d = outward > 0 ? outward : 1 - inward;
        if (d <= 0 || (outward === 0 && t > done)) return null;
        return (
          <div key={i} style={{ position: "absolute", left: disc.x + Math.cos(angle) * far * d, top: disc.y + Math.sin(angle) * far * 0.72 * d, translate: "-50% -50%", scale: String(0.35 + 0.65 * Math.min(1, d * 1.6)), rotate: `${d * (i % 2 ? 60 : -60)}deg`, opacity: Math.min(1, d * 5) * (outward > 0 ? 1 - outward * 0.75 : 1) }}>
            <div style={{ padding: 24, borderRadius: 30, ...glass(scenes.success.glow, 0.2) }}>
              <Icon glyph={glyph} size={70} color="#c9f7e2" tile="#0a4a34" />
            </div>
          </div>
        );
      })}
      <div style={{ position: "absolute", left: disc.x - 240, top: disc.y - 240, scale: String(1 + Math.max(0, check - 1) * 0.5) }}>
        <svg width={480} height={480} viewBox="-240 -240 480 480" style={{ display: "block", overflow: "visible" }}>
          <defs>
            <linearGradient id="disc" x1="0" y1="0" x2="0" y2="1">
              <stop stopColor="#43c98e" />
              <stop offset="1" stopColor="#0f7f50" />
            </linearGradient>
          </defs>
          <circle r={r} fill="rgba(2,26,18,.4)" stroke="rgba(255,255,255,.16)" strokeWidth={14} />
          <circle r={r} fill="none" stroke="#fff" strokeWidth={14} strokeLinecap="round" strokeDasharray={`${around * fill * (1 - back)} ${around}`} transform="rotate(-90)" opacity={fill > 0.004 && back < 0.99 ? 1 : 0} style={{ filter: `drop-shadow(0 0 18px ${scenes.success.glow})` }} />
          <circle r={158 * Math.min(1.05, check)} fill="url(#disc)" />
          <path d="M-68 6 -20 56 72 -52" fill="none" stroke="#fff" strokeWidth={30} strokeLinecap="round" strokeLinejoin="round" strokeDasharray={260} strokeDashoffset={260 * (1 - tween(t, done + 0.05, done + 0.45))} opacity={t > done && !restored ? 1 : 0} />
          {restored && (
            <g transform="translate(-96 -96) scale(8)" style={{ color: "#fff" }} fill="none">
              <path d="M8.5 4 4 8.5 8.5 13M4.5 8.5H14a5.5 5.5 0 0 1 0 11h-4" stroke="#fff" strokeWidth={2.4} strokeLinecap="round" strokeLinejoin="round" />
            </g>
          )}
        </svg>
      </div>
      <Burst x={disc.x} y={disc.y} at={done} radius={560} count={20} color="#d9ffee" size={66} />
      <AbsoluteFill style={{ top: 606, alignItems: "center" }}>
        <div style={{ display: "flex", alignItems: "baseline", gap: 32, fontFamily: rounded, fontWeight: 800, letterSpacing: "-.03em", color: "#fff" }}>
          <span style={{ fontSize: 168, lineHeight: 1, fontVariantNumeric: "tabular-nums" }}>{amount.toFixed(2)} GB</span>
          <span style={{ fontSize: 92, opacity: 0.8, letterSpacing: "-.02em" }}>{restored ? "in the Trash" : "cleaned up"}</span>
        </div>
      </AbsoluteFill>
      <AbsoluteFill style={{ top: 836, alignItems: "center" }}>
        {t < 4.75 ? (
          <div style={{ fontFamily: sans, fontWeight: 500, fontSize: 52, color: text.secondary, opacity: tween(t, 2.5, 2.9) * (1 - tween(t, 4.4, 4.65)) }}>Moved to the Trash, so you can put it back</div>
        ) : (
          <div style={{ display: "flex", gap: 34, alignItems: "center" }}>
            <Key down={down} at={4.75}>
              ⌘
            </Key>
            <Key down={down} at={4.88}>
              Z
            </Key>
            <div style={{ fontFamily: rounded, fontWeight: 800, fontSize: 84, letterSpacing: "-.02em", color: "#fff", marginLeft: 20, opacity: tween(t, 5.0, 5.3) }}>{restored ? "Files are back" : "Undo"}</div>
          </div>
        )}
      </AbsoluteFill>
      <Sfx name="whoosh-soft" at={0.2} volume={0.35} />
      <Sfx name="whoosh-soft" at={1.0} volume={0.35} />
      <Sfx name="clean-done" at={done - 0.02} volume={0.7} />
      <Sfx name="pop" at={4.75} volume={0.3} />
      <Sfx name="pop" at={4.88} volume={0.3} />
      <Sfx name="key" at={press - 0.03} volume={0.85} />
      <Sfx name="whoosh-back" at={press + 0.08} volume={0.5} />
      <Sfx name="scan-done" at={press + 0.85} volume={0.36} />
    </SceneFrame>
  );
};
