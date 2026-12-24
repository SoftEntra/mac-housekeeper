import React from "react";
import { AbsoluteFill } from "remotion";
import { inOut, out, pop, tween } from "../motion";
import { rounded, sans, scenes, status, text } from "../theme";
import { glass, Glyph, Icon, SceneFrame, Sfx, Tile, useTime, Words } from "../ui";

const times = { large: 0.62, copies: 1.45, photos: 2.6, keep: 3.94 };

const Card: React.FC<{ at: number; from: number; glyph: Glyph; title: string; children: React.ReactNode }> = ({ at, from, glyph, title, children }) => {
  const t = useTime();
  const p = pop(t, at, 15, 120);
  return (
    <div style={{ width: 550, height: 640, borderRadius: 48, position: "relative", overflow: "hidden", opacity: Math.min(1, p * 1.3), translate: `${(1 - p) * from}px ${(1 - p) * 160}px`, rotate: `${(1 - p) * from * 0.03}deg`, ...glass(scenes.files.glow, 0.12) }}>
      <div style={{ display: "flex", alignItems: "center", gap: 22, padding: "34px 36px" }}>
        <Tile glyph={glyph} colors={scenes.files} size={76} />
        <div style={{ fontFamily: rounded, fontWeight: 800, fontSize: 48, letterSpacing: "-.02em", color: text.primary, whiteSpace: "nowrap" }}>{title}</div>
      </div>
      {children}
    </div>
  );
};

const large: [string, string, number][] = [
  ["Holiday film.mov", "18.4 GB", 1],
  ["Old project.zip", "9.7 GB", 0.55],
  ["Installer.dmg", "6.2 GB", 0.36],
  ["Recording.wav", "2.9 GB", 0.18],
];

const LargeFiles: React.FC = () => {
  const t = useTime();
  return (
    <div style={{ padding: "14px 40px", display: "grid", gap: 34 }}>
      {large.map(([name, size, share], i) => {
        const at = times.large + 0.25 + i * 0.1;
        return (
          <div key={name} style={{ opacity: tween(t, at, at + 0.3) }}>
            <div style={{ display: "flex", justifyContent: "space-between", fontFamily: sans, fontSize: 32, color: text.primary, fontWeight: 550 }}>
              <span>{name}</span>
              <span style={{ color: text.secondary, fontVariantNumeric: "tabular-nums" }}>{size}</span>
            </div>
            <div style={{ height: 16, borderRadius: 8, background: "rgba(255,255,255,.12)", marginTop: 14 }}>
              <div style={{ height: 16, borderRadius: 8, width: `${share * 100 * tween(t, at, at + 0.9, 0, 1, out)}%`, background: `linear-gradient(90deg, ${scenes.files.bottom}, ${scenes.files.glow})`, boxShadow: `0 0 20px ${scenes.files.glow}66` }} />
            </div>
          </div>
        );
      })}
    </div>
  );
};

/** Marks the copy that stays. */
const Kept: React.FC<{ at: number; style: React.CSSProperties }> = ({ at, style }) => (
  <div style={{ position: "absolute", width: 72, height: 72, borderRadius: 36, background: status.safe, display: "grid", placeItems: "center", boxShadow: "0 0 0 5px #fff, 0 0 50px rgba(50,215,75,.7)", scale: String(pop(useTime(), at, 11)), ...style }}>
    <Icon glyph="check" size={48} />
  </div>
);

const Copies: React.FC = () => {
  const t = useTime();
  const keep = tween(t, times.keep, times.keep + 0.45, 0, 1, inOut);
  return (
    <>
      {[2, 1, 0].map((i) => {
        const p = pop(t, times.copies + 0.2 + i * 0.12, 13);
        const spread = (i - 1) * 122 * (1 - (i ? keep * 0.35 : 0));
        return (
          <div
            key={i}
            style={{
              position: "absolute",
              left: 275 - 110 + (i === 0 ? spread + 122 * keep : spread),
              top: 210 + Math.abs(i - 1) * 14 + (i ? keep * 120 : 0),
              width: 220,
              height: 280,
              borderRadius: 22,
              rotate: `${(i - 1) * 9 * (i ? 1 : 1 - keep)}deg`,
              scale: String((0.6 + 0.4 * p) * (i ? 1 - keep * 0.3 : 1 + keep * 0.1)),
              opacity: Math.min(1, p) * (i ? 1 - keep : 1),
              background: "linear-gradient(#f7fbff, #cfe0f2)",
              boxShadow: "0 18px 40px rgba(0,0,0,.4)",
              padding: 26,
              zIndex: 3 - i,
            }}
          >
            <div style={{ height: 18, width: "62%", borderRadius: 9, background: scenes.files.top }} />
            {[92, 100, 84, 96, 60].map((w, k) => (
              <div key={k} style={{ height: 11, width: `${w}%`, borderRadius: 6, background: "#9fb4c9", marginTop: 17 }} />
            ))}
          </div>
        );
      })}
      <Kept at={times.keep + 0.4} style={{ left: 352, top: 178, zIndex: 5 }} />
      <div style={{ position: "absolute", bottom: 46, width: "100%", textAlign: "center", fontFamily: sans, fontWeight: 550, fontSize: 32, color: text.secondary, opacity: tween(t, times.copies + 0.5, times.copies + 0.8) }}>Matched by content, not name</div>
    </>
  );
};

/** A small landscape, drawn slightly differently for each shot of the burst. */
const Photo: React.FC<{ shift: number; id: string }> = ({ shift, id }) => (
  <svg width="100%" height="100%" viewBox="0 0 200 150" preserveAspectRatio="xMidYMid slice" style={{ display: "block", borderRadius: 14 }}>
    <defs>
      <linearGradient id={id} x1="0" y1="0" x2="0" y2="1">
        <stop stopColor="#2b3fae" />
        <stop offset=".6" stopColor="#ff8f7a" />
        <stop offset="1" stopColor="#ffd08a" />
      </linearGradient>
    </defs>
    <rect width="200" height="150" fill={`url(#${id})`} />
    <circle cx={136 + shift * 3} cy={74 - shift * 2} r="17" fill="#fff3cf" />
    <path d={`M-10 118 L${48 + shift * 2} 58 L${92 + shift} 104 L${124 + shift * 2} 76 L210 128 V150 H-10Z`} fill="#4b2a78" />
    <path d={`M-10 134 Q60 ${108 + shift * 2} 120 128 T210 122 V150 H-10Z`} fill="#241645" />
  </svg>
);

const Photos: React.FC = () => {
  const t = useTime();
  const keep = tween(t, times.keep + 0.15, times.keep + 0.6, 0, 1, inOut);
  return (
    <>
      {[0, 1, 2, 3].map((i) => {
        const best = i === 1;
        const p = pop(t, times.photos + 0.15 + i * 0.1, 13);
        const x = 34 + (i % 2) * 246;
        const y = 158 + Math.floor(i / 2) * 200;
        return (
          <div
            key={i}
            style={{
              position: "absolute",
              left: x + (best ? (66 - x) * keep : 0),
              top: y + (best ? 42 * keep : 0),
              width: 236 + (best ? 182 * keep : 0),
              height: 188 + (best ? 128 * keep : 0),
              padding: 9,
              borderRadius: 22,
              background: "#fff",
              opacity: Math.min(1, p) * (best ? 1 : 1 - keep),
              scale: String((0.6 + 0.4 * p) * (best ? 1 : 1 - keep * 0.25)),
              rotate: `${(i % 2 ? 2 : -2) * (1 - keep)}deg`,
              boxShadow: "0 16px 36px rgba(0,0,0,.4)",
              zIndex: best ? 2 : 1,
            }}
          >
            <Photo shift={i} id={`sky${i}`} />
          </div>
        );
      })}
      <Kept at={times.keep + 0.55} style={{ left: 450, top: 166, zIndex: 5 }} />
      <div style={{ position: "absolute", bottom: 46, width: "100%", textAlign: "center", fontFamily: sans, fontWeight: 550, fontSize: 32, color: text.secondary, opacity: keep }}>The best shot stays</div>
    </>
  );
};

export const Files: React.FC = () => {
  const t = useTime();
  const swap = 3.75;
  return (
    <SceneFrame length={6}>
      <AbsoluteFill style={{ top: 96, alignItems: "center" }}>
        {t < swap + 0.12 ? (
          <Words at={0.3} until={swap - 0.15} size={104}>
            Find what takes up space
          </Words>
        ) : (
          <Words at={swap + 0.14} size={104}>
            One copy is always kept
          </Words>
        )}
      </AbsoluteFill>
      <AbsoluteFill style={{ top: 316, flexDirection: "row", justifyContent: "center", gap: 40, height: 640 }}>
        <Card at={times.large - 0.1} from={-260} glyph="box" title="Large files">
          <LargeFiles />
        </Card>
        <Card at={times.copies - 0.1} from={0} glyph="copies" title="Duplicates">
          <Copies />
        </Card>
        <Card at={times.photos - 0.1} from={260} glyph="photo" title="Similar photos">
          <Photos />
        </Card>
      </AbsoluteFill>
      {[times.large, times.copies, times.photos].map((at) => (
        <Sfx key={at} name="whoosh-soft" at={at - 0.2} volume={0.3} />
      ))}
      <Sfx name="whoosh-back" at={times.keep - 0.1} volume={0.24} />
      <Sfx name="scan-done" at={times.keep + 0.45} volume={0.36} />
    </SceneFrame>
  );
};
