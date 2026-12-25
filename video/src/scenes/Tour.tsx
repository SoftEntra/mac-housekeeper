import React from "react";
import { AbsoluteFill } from "remotion";
import { inOut, out, pop, pulse, tween } from "../motion";
import { rounded, sans, status, text } from "../theme";
import { CameraKey, Cursor, FeatureLabel, Outline, Screen, Sfx, Shot, solidGlass, useLeave, useTime, withAlpha } from "../ui";
import { scenes } from "../theme";

const J = 8.4; // System Junk starts here (beat 36)
const click = { scan: 1.95, cleanup: J + 0.12 };

const camera: CameraKey[] = [
  { t: 0, x: 1280, y: 820, s: 0.55 },
  { t: 1.2, x: 1280, y: 800, s: 0.62 },
  { t: 2.0, x: 1330, y: 800, s: 0.64 },
  { t: 3.1, x: 1548, y: 632, s: 1.0 },
  { t: 5.75, x: 1548, y: 640, s: 1.04 },
  { t: 6.75, x: 1547, y: 1330, s: 1.5 },
  { t: 7.55, x: 1547, y: 1330, s: 1.53 },
  { t: J + 0.05, x: 1200, y: 800, s: 0.62 },
  { t: J + 0.35, x: 1220, y: 790, s: 0.63 },
  { t: J + 1.25, x: 1190, y: 690, s: 1.42 },
  { t: J + 2.5, x: 1190, y: 860, s: 1.42 },
  { t: J + 3.3, x: 1400, y: 820, s: 0.86 },
  { t: J + 5.55, x: 1400, y: 820, s: 0.84 },
  { t: J + 6.4, x: 1290, y: 1010, s: 1.06 },
  { t: J + 8.4, x: 1310, y: 1030, s: 1.1 },
];

/** The scan running: bars, rings and percentages redrawn over the screenshot so that they move. */
const Scanning: React.FC = () => {
  const t = useTime();
  const start = 2.15;
  // Each area finishes as the voice names it. My Files was already done in the screenshot.
  const jobs = [
    { y: 532, end: 3.55, ring: [2063, 435], track: "#4a3f86" },
    { y: 623, end: 4.05, ring: [2313, 590], track: "#58406d" },
    { y: 714, end: 4.75, ring: [2217, 840], track: "#544367" },
    { y: 805, end: 5.35, ring: [1910, 840], track: "#3f3a78" },
    { y: 896, end: 2.7, ring: null, track: "" },
  ] as const;
  const total = tween(t, start, 7.3, 0, 1, (n) => n);
  const r = 128;
  const around = 2 * Math.PI * r;
  return (
    <>
      <svg width={2560} height={1600} style={{ position: "absolute", inset: 0 }}>
        <defs>
          <linearGradient id="fill" x1="0" x2="1">
            <stop stopColor="#cfcbe1" />
            <stop offset="1" stopColor="#fff" />
          </linearGradient>
          <linearGradient id="stop" x1="0" y1="1" x2="1" y2="0">
            <stop stopColor="#9d8bf7" />
            <stop offset="1" stopColor="#6a55de" />
          </linearGradient>
        </defs>
        {jobs.map((job, i) => {
          const p = tween(t, start, job.end, 0.02, 1, inOut);
          const done = pop(t, job.end, 12);
          const ringAround = 2 * Math.PI * 67.5;
          return (
            <g key={job.y}>
              <rect x={820} y={job.y - 1} width={781} height={10} rx={5} fill="#4d448c" />
              <rect x={820} y={job.y} width={780 * p} height={8} rx={4} fill="url(#fill)" />
              {job.ring && (
                <>
                  <rect x={1530} y={job.y - 44} width={76} height={34} fill="#3c3180" />
                  {t < job.end ? (
                    <text x={1598} y={job.y - 20} textAnchor="end" fill="rgba(255,255,255,.76)" fontSize={25} fontFamily={sans} style={{ fontVariantNumeric: "tabular-nums" }}>
                      {Math.round(p * 100)}%
                    </text>
                  ) : (
                    <Check x={1584} y={job.y - 28} r={13 * done} />
                  )}
                  <circle cx={job.ring[0]} cy={job.ring[1]} r={67.5} fill="none" stroke={job.track} strokeWidth={7.5} />
                  <circle
                    cx={job.ring[0]}
                    cy={job.ring[1]}
                    r={67.5}
                    fill="none"
                    stroke="#fff"
                    strokeWidth={6}
                    strokeLinecap="round"
                    strokeDasharray={`${ringAround * p} ${ringAround}`}
                    transform={`rotate(-90 ${job.ring[0]} ${job.ring[1]})`}
                  />
                  {done > 0 && <Check x={job.ring[0] + 41} y={job.ring[1] - 41} r={20 * done} ring />}
                </>
              )}
              {i < 4 && done > 0 && (
                <rect x={726} y={job.y - 58} width={892} height={82} rx={18} fill={`rgba(255,255,255,${0.13 * pulse(t, job.end - 0.1, job.end + 0.7)})`} />
              )}
            </g>
          );
        })}
        <circle cx={1547} cy={1362} r={r} fill="none" stroke="#3d396a" strokeWidth={14} />
        <circle cx={1547} cy={1362} r={r} fill="none" stroke="url(#stop)" strokeWidth={12} strokeLinecap="round" strokeDasharray={`${around * total} ${around}`} transform="rotate(-90 1547 1362)" />
      </svg>
      <div style={{ position: "absolute", left: 1500, top: 1366, width: 94, height: 40, background: "linear-gradient(#4839bb, #4132b4)" }} />
      <div style={{ position: "absolute", left: 1480, top: 1366, width: 134, textAlign: "center", fontFamily: sans, fontWeight: 500, fontSize: 27, lineHeight: "32px", color: "rgba(255,255,255,.82)", fontVariantNumeric: "tabular-nums" }}>
        {Math.round(total * 100)}%
      </div>
      {/* "Scans never change anything" */}
      <Outline x={1352} y={1500} w={390} h={72} from={6.3} until={7.75} color={status.mint} radius={36} />
    </>
  );
};

const Check: React.FC<{ x: number; y: number; r: number; ring?: boolean }> = ({ x, y, r, ring }) => (
  <g transform={`translate(${x} ${y}) scale(${r / 12})`}>
    <circle r={12} fill="#1f9d55" stroke={ring ? "#fff" : "none"} strokeWidth={2} />
    <path d="m-5 .4 3.4 3.4L5.2-4" fill="none" stroke="#fff" strokeWidth={2.6} strokeLinecap="round" strokeLinejoin="round" />
  </g>
);

const levels = [
  { name: "Safe", line: "Selected for you", color: status.safe, at: J + 3.62 },
  { name: "Review", line: "Your call", color: status.review, at: J + 4.18 },
  { name: "Expert", line: "Handle with care", color: status.expert, at: J + 5.05 },
];

/** Rows of the System Junk screenshot: top of the row and whether it is marked Safe. */
const rows: [y: number, safe: boolean][] = [
  [697, true],
  [785, false],
  [873, true],
  [961, true],
  [1145, true],
  [1233, true],
  [1321, false],
  [1409, true],
];

const Junk: React.FC = () => {
  const t = useTime();
  const u = t - J;
  const only = tween(u, 5.85, 6.35);
  return (
    <>
      {/* "explains every category": a light runs down the descriptions */}
      {rows.slice(0, 4).map(([y], i) => (
        <div
          key={y}
          style={{
            position: "absolute",
            left: 566,
            top: y,
            width: 1926,
            height: 84,
            borderRadius: 16,
            background: "rgba(124,245,192,.13)",
            boxShadow: "inset 0 0 0 3px rgba(124,245,192,.6)",
            opacity: pulse(u, 1.0 + i * 0.36, 1.62 + i * 0.36, 0.16),
          }}
        />
      ))}
      {/* "Only the safe ones are selected" */}
      {rows.map(([y, safe], i) =>
        safe ? (
          <div
            key={`s${y}`}
            style={{
              position: "absolute",
              left: 582,
              top: y + 11,
              width: 56,
              height: 56,
              borderRadius: 18,
              opacity: pop(u, 5.95 + i * 0.09, 14),
              scale: String(1.7 - 0.7 * Math.min(1.1, pop(u, 5.95 + i * 0.09, 12))),
              boxShadow: `0 0 0 5px ${status.safe}, 0 0 44px ${status.safe}`,
            }}
          />
        ) : (
          <div key={`s${y}`} style={{ position: "absolute", left: 560, top: y - 2, width: 1960, height: 86, background: "#1f1f1f", opacity: only * 0.72 }} />
        ),
      )}
    </>
  );
};

const Levels: React.FC = () => {
  const t = useTime();
  const leave = tween(t, J + 5.65, J + 5.95, 0, 1, inOut);
  const dim = tween(t, J + 3.1, J + 3.5) * (1 - leave);
  if (t < J + 3 || leave >= 1) return null;
  return (
    <>
      <AbsoluteFill style={{ background: "#031410", opacity: dim * 0.72 }} />
      <AbsoluteFill style={{ flexDirection: "row", justifyContent: "center", alignItems: "center", gap: 44, paddingBottom: 90 }}>
        {levels.map((level) => {
          const p = pop(t, level.at, 13);
          return (
            <div
              key={level.name}
              style={{
                width: 470,
                height: 300,
                borderRadius: 48,
                display: "grid",
                placeContent: "center",
                justifyItems: "center",
                gap: 26,
                opacity: Math.min(1, p * 1.4) * (1 - leave),
                scale: String(0.6 + 0.4 * p),
                translate: `0 ${leave * -60}px`,
                ...solidGlass(scenes.cleanup),
              }}
            >
              <div style={{ padding: "10px 46px 14px", borderRadius: 60, fontFamily: rounded, fontWeight: 800, fontSize: 82, letterSpacing: "-.02em", color: level.color, background: withAlpha(level.color, 0.16), boxShadow: `inset 0 0 0 3px ${withAlpha(level.color, 0.5)}, 0 0 70px ${withAlpha(level.color, 0.22)}` }}>
                {level.name}
              </div>
              <div style={{ fontFamily: sans, fontWeight: 500, fontSize: 40, color: text.secondary }}>{level.line}</div>
            </div>
          );
        })}
      </AbsoluteFill>
    </>
  );
};

export const Tour: React.FC = () => {
  const t = useTime();
  const arrive = tween(t, 0, 1.15, 0, 1, out);
  const leave = useLeave(16.8);
  return (
    <AbsoluteFill style={{ opacity: 1 - leave, scale: String(1 + leave * 0.12) }}>
      <Shot camera={camera} tilt={(1 - arrive) * 34} lift={(1 - arrive) * 620} glow={t > J ? scenes.cleanup.glow : scenes.checkup.glow} opacity={Math.min(1, arrive * 7)}>
        <Screen name="checkup" />
        <Screen name="checkup-scanning" opacity={tween(t, click.scan + 0.08, click.scan + 0.36, 0, 1, inOut)}>
          <Scanning />
        </Screen>
        <Screen name="system-junk" opacity={tween(t, click.cleanup + 0.05, click.cleanup + 0.3, 0, 1, inOut)}>
          <Junk />
        </Screen>
        <Cursor
          from={0.9}
          until={2.6}
          clicks={[click.scan]}
          path={[
            [0.9, 1700, 1500],
            [1.8, 2330, 1010],
          ]}
        />
        <Cursor
          from={7.75}
          until={J + 0.7}
          clicks={[click.cleanup]}
          path={[
            [7.7, 900, 900],
            [J + 0.05, 270, 320],
          ]}
        />
      </Shot>
      <Levels />
      <FeatureLabel glyph="sparkle" scene="checkup" title="Checkup" line="One scan, every area" at={2.7} until={5.7} />
      <FeatureLabel glyph="bubbles" scene="cleanup" title="System Junk" line="Every category explained" at={J + 1.0} until={J + 3.0} />
      <FeatureLabel glyph="bubbles" scene="cleanup" title="Safe by default" line="Nothing else is selected for you" at={J + 6.2} until={16.6} />
      <Sfx name="whoosh" at={0} volume={0.34} />
      <Sfx name="click" at={click.scan} volume={0.7} />
      <Sfx name="scan-start" at={click.scan + 0.1} volume={0.45} />
      {[3.55, 4.05, 4.75, 5.35].map((at) => (
        <Sfx key={at} name="tick" at={at} volume={0.32} />
      ))}
      <Sfx name="whoosh-soft" at={5.8} volume={0.26} />
      <Sfx name="scan-done" at={7.3} volume={0.4} />
      <Sfx name="click" at={click.cleanup} volume={0.7} />
      <Sfx name="whoosh-soft" at={J + 0.4} volume={0.26} />
      {levels.map((level) => (
        <Sfx key={level.name} name="pop" at={level.at} volume={0.42} />
      ))}
      {rows.map(([y, safe], i) => (safe ? <Sfx key={y} name="tick" at={J + 5.95 + i * 0.09} volume={0.16} /> : null))}
    </AbsoluteFill>
  );
};
