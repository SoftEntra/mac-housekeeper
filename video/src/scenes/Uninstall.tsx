import React from "react";
import { AbsoluteFill } from "remotion";
import { into, inOut, pop, tween } from "../motion";
import { sans, scenes, status, text } from "../theme";
import { Cursor, glass, Glyph, Icon, Sfx, SceneFrame, Tile, useTime, withAlpha, Words } from "../ui";

const bin = { x: 960, y: 590 };
const drop = 1.62;
const sweep = { start: 3.75, end: 4.9 };
const remove = 5.3;

/** The kinds of files the Uninstaller looks for (RelatedFile.Kind). The app and its paths are made up. */
const files: { x: number; y: number; name: string; path: string; glyph: Glyph }[] = [
  { x: 400, y: 345, name: "Preferences", path: "Library/Preferences", glyph: "gear" },
  { x: 960, y: 296, name: "Caches", path: "Library/Caches", glyph: "box" },
  { x: 1520, y: 345, name: "Containers", path: "Library/Containers", glyph: "folder" },
  { x: 1600, y: 600, name: "Launch agents", path: "Library/LaunchAgents", glyph: "power" },
  { x: 1500, y: 870, name: "Logs", path: "Library/Logs", glyph: "doc" },
  { x: 960, y: 950, name: "Application Support", path: "Library/Application Support", glyph: "folder" },
  { x: 420, y: 870, name: "Saved state", path: "Library/Saved Application State", glyph: "clock" },
  { x: 320, y: 600, name: "Receipts", path: "var/db/receipts", glyph: "doc" },
];
const reach = (f: { x: number; y: number }) => Math.hypot(f.x - bin.x, (f.y - bin.y) * 1.5);
const foundAt = (f: { x: number; y: number }) => sweep.start + (reach(f) / 900) * (sweep.end - sweep.start) + 0.1;

export const Uninstall: React.FC = () => {
  const t = useTime();
  const drag = tween(t, 0.75, drop, 0, 1, inOut);
  const swallowed = tween(t, drop, drop + 0.28, 0, 1, into);
  const appX = 330 + (bin.x - 330) * drag;
  const appY = 590 - Math.sin(drag * Math.PI) * 130;
  const gulps = [drop + 0.2, ...files.map((_, i) => remove + 0.42 + i * 0.05)];
  const gulp = gulps.reduce((v, at) => v + (t > at ? Math.exp(-(t - at) * 9) * Math.sin((t - at) * 24) : 0), 0);
  const ring = tween(t, sweep.start, sweep.end + 0.2, 0, 1, (n) => n);
  const done = pop(t, 6.2, 12);
  return (
    <SceneFrame length={7.2}>
      <AbsoluteFill style={{ top: 66, alignItems: "center" }}>
        {t < 1.98 ? (
          <Words at={0.3} until={1.7} size={96}>
            Drag an app to the Trash…
          </Words>
        ) : t < 3.6 ? (
          <Words at={2.0} until={3.3} size={96}>
            …and files stay behind
          </Words>
        ) : t < 5.2 ? (
          <Words at={3.62} until={4.95} size={96}>
            The Uninstaller finds them
          </Words>
        ) : (
          <Words at={5.25} size={96}>
            And removes them too
          </Words>
        )}
      </AbsoluteFill>

      <svg width={1920} height={1080} style={{ position: "absolute", inset: 0 }}>
        {files.map((f, i) => {
          const p = tween(t, 2.05 + i * 0.09, 2.65 + i * 0.09);
          const gone = tween(t, remove + i * 0.05, remove + 0.2 + i * 0.05);
          const lit = t > foundAt(f);
          return (
            <line key={f.name} x1={bin.x} y1={bin.y} x2={bin.x + (f.x - bin.x) * p} y2={bin.y + (f.y - bin.y) * p} stroke={lit ? scenes.applications.glow : "#fff"} strokeWidth={lit ? 4 : 2.5} strokeDasharray="2 14" strokeLinecap="round" opacity={(lit ? 0.9 : 0.4) * p * (1 - gone)} />
          );
        })}
        {ring > 0 && ring < 1 && (
          <ellipse cx={bin.x} cy={bin.y} rx={900 * ring} ry={600 * ring} fill={withAlpha(scenes.applications.glow, 0.07)} stroke={scenes.applications.glow} strokeWidth={5} opacity={1 - ring * 0.8} style={{ filter: `drop-shadow(0 0 26px ${scenes.applications.glow})` }} />
        )}
      </svg>

      {files.map((f, i) => {
        const p = pop(t, 2.1 + i * 0.09, 13);
        if (p === 0) return null;
        const lit = tween(t, foundAt(f), foundAt(f) + 0.25);
        const tick = pop(t, foundAt(f) + 0.04, 11);
        const gone = tween(t, remove + i * 0.05, remove + 0.45 + i * 0.05, 0, 1, into);
        return (
          <div
            key={f.name}
            style={{
              position: "absolute",
              left: f.x + (bin.x - f.x) * gone,
              top: f.y + (bin.y - f.y) * gone,
              translate: "-50% -50%",
              scale: String((0.5 + 0.5 * p) * (1 - gone * 0.88)),
              rotate: `${gone * (i % 2 ? 40 : -40)}deg`,
              opacity: Math.min(1, p * 1.5) * (gone >= 1 ? 0 : 1),
              display: "flex",
              alignItems: "center",
              gap: 20,
              padding: "20px 32px 20px 22px",
              borderRadius: 28,
              ...glass(lit > 0.5 ? scenes.applications.glow : "#ffffff", 0.1 + lit * 0.12),
              outline: `3px solid ${withAlpha(scenes.applications.glow, lit)}`,
            }}
          >
            <Icon glyph={f.glyph} size={52} color={lit > 0.5 ? "#cfe4ff" : "#aebdd6"} tile="#14305e" />
            <div>
              <div style={{ fontFamily: sans, fontWeight: 650, fontSize: 34, color: text.primary, whiteSpace: "nowrap" }}>{f.name}</div>
              <div style={{ fontFamily: sans, fontSize: 24, color: text.secondary, whiteSpace: "nowrap" }}>{f.path}</div>
            </div>
            <div style={{ position: "absolute", right: -14, top: -14, width: 46, height: 46, borderRadius: 23, background: scenes.applications.bottom, display: "grid", placeItems: "center", scale: String(tick), boxShadow: "0 0 0 3px #fff" }}>
              <Icon glyph="check" size={30} />
            </div>
          </div>
        );
      })}

      <div style={{ position: "absolute", left: bin.x - 110, top: bin.y - 110, scale: `${1 + gulp * 0.1} ${1 - gulp * 0.1}`, transformOrigin: "50% 100%" }}>
        <div style={{ scale: String(pop(t, 0.15, 14)) }}>
          <Tile glyph="trash" colors={done > 0 ? scenes.success : scenes.applications} size={220} glow={0.7} />
        </div>
        <div style={{ position: "absolute", right: -26, top: -26, width: 84, height: 84, borderRadius: 42, background: status.safe, display: "grid", placeItems: "center", scale: String(done), boxShadow: "0 0 0 5px #fff" }}>
          <Icon glyph="check" size={56} />
        </div>
      </div>

      {swallowed < 1 && (
        <Tile
          glyph="note"
          colors={{ top: "#ffb35c", bottom: "#e8457a" }}
          size={190}
          style={{ position: "absolute", left: appX - 95, top: appY - 95, scale: String(pop(t, 0.1, 13) * (1 - swallowed * 0.9)), rotate: `${drag * 8}deg` }}
        />
      )}
      <Cursor
        from={0.3}
        until={2.2}
        clicks={[0.7]}
        path={[
          [0.3, 520, 820],
          [0.68, 372, 640],
          [0.75, 372, 640],
          [1.0, 520, 575],
          [1.3, 800, 555],
          [drop, bin.x + 40, bin.y + 40],
          [2.2, bin.x + 200, bin.y + 190],
        ]}
      />
      <Sfx name="click" at={0.7} volume={0.55} />
      <Sfx name="trash" at={drop + 0.1} volume={0.6} />
      {files.map((f, i) => (
        <Sfx key={f.name} name="pop" at={2.1 + i * 0.09} volume={0.2} />
      ))}
      <Sfx name="whoosh-soft" at={sweep.start - 0.05} volume={0.36} />
      {files.map((f) => (
        <Sfx key={f.path} name="tick" at={foundAt(f)} volume={0.2} />
      ))}
      <Sfx name="whoosh" at={remove - 0.05} volume={0.4} />
      <Sfx name="trash" at={remove + 0.55} volume={0.6} />
      <Sfx name="scan-done" at={6.18} volume={0.36} />
    </SceneFrame>
  );
};
