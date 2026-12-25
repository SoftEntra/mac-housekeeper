import React from "react";
import { AbsoluteFill } from "remotion";
import { inOut, out, pop, tween } from "../motion";
import { rounded, sans, scenes, text } from "../theme";
import { FeatureLabel, Glyph, Icon, Outline, Screen, Sfx, Shot, SHOT, solidGlass, useLeave, useTime } from "../ui";

const M = 3.6; // System Monitor starts here (beat 88)

const checks: [Glyph, string, number][] = [
  ["power", "Startup items", 0.8],
  ["lock", "Code signatures", 1.5],
  ["puzzle", "Browser extensions", 2.0],
  ["shield", "Firewall and FileVault", 2.4],
];

/** The System Monitor screenshot is 2400×1500; drawing over it in its own pixels keeps the numbers simple. */
const Monitor: React.FC = () => {
  const t = useTime() - M;
  const p = (at: number) => tween(t, at, at + 1.1, 0, 1, out);
  const cpu = p(0.75);
  const memory = p(1.35);
  const disk = p(1.95);
  const ring = (x: number, y: number, value: number, amount: number, colour: string, track: string) => {
    const around = 2 * Math.PI * 44.5;
    return (
      <>
        <circle cx={x} cy={y} r={50} fill="#1c1c1c" />
        <circle cx={x} cy={y} r={44.5} fill="none" stroke={track} strokeWidth={9} />
        <circle cx={x} cy={y} r={44.5} fill="none" stroke={colour} strokeWidth={9} strokeLinecap="round" strokeDasharray={`${around * value * amount} ${around}`} transform={`rotate(-90 ${x} ${y})`} />
        <text x={x} y={y + 7} textAnchor="middle" fill="#a0a0a0" fontSize={20} fontWeight={600} fontFamily={sans}>
          {Math.round(value * amount * 100)}%
        </text>
      </>
    );
  };
  return (
    <svg width={2400} height={1500} style={{ position: "absolute", left: 0, top: 0, transformOrigin: "0 0", scale: String(SHOT.w / 2400) }}>
      <rect x={684} y={452} width={140} height={38} fill="#1c1c1c" />
      <text x={688} y={484} fill="#dedede" fontSize={35} fontWeight={700} fontFamily={sans} style={{ fontVariantNumeric: "tabular-nums" }}>
        {Math.round(47 * cpu)}%
      </text>
      {ring(1353, 454, 0.47, cpu, "#1669c4", "#182c3c")}
      {ring(2234, 454, 0.86, memory, "#d9822b", "#3a2a18")}
      {ring(1353, 1081, 0.79, disk, "#d9822b", "#3a2a18")}
      <rect x={604 + 796 * cpu} y={530} width={800 * (1 - cpu)} height={112} fill="#1c1c1c" />
      <rect x={607} y={1174} width={791} height={16} rx={8} fill="#2d2d2d" />
      <rect x={608} y={1175} width={Math.max(14, 621 * disk)} height={14} rx={7} fill="#27afbc" />
    </svg>
  );
};

export const Watch: React.FC = () => {
  const t = useTime();
  const k = SHOT.w / 2400;
  const card = { w: 852 * k, h: 536 * k };
  const swap = tween(t, M - 0.12, M + 0.16, 0, 1, inOut);
  return (
    <AbsoluteFill style={{ opacity: tween(t, 0, 0.3) * (1 - useLeave(8.4)), scale: String(1.06 - 0.06 * tween(t, 0, 0.6)) }}>
      <Shot
        glow={t < M ? scenes.protection.glow : scenes.performance.glow}
        camera={[
          { t: 0, x: 1500, y: 800, s: 0.7 },
          { t: 1.0, x: 1903, y: 860, s: 1.02 },
          { t: M - 0.35, x: 1903, y: 860, s: 1.05 },
          { t: M + 0.15, x: 1280, y: 800, s: 0.62 },
          { t: M + 1.0, x: 1530, y: 1015, s: 0.85 },
          { t: 8.4, x: 1530, y: 1015, s: 0.87 },
        ]}
      >
        <Screen name="security-audit" />
        <Screen name="system-monitor" opacity={swap}>
          <Monitor />
          <Outline x={576 * k} y={378 * k} w={card.w} h={card.h} from={M + 0.95} until={M + 1.75} color="#4c9bff" radius={30} />
          <Outline x={1457 * k} y={378 * k} w={card.w} h={598 * k} from={M + 1.6} until={M + 2.35} color="#d35cf0" radius={30} />
          <Outline x={576 * k} y={1005 * k} w={card.w} h={328 * k} from={M + 2.15} until={M + 2.85} color="#36d6e0" radius={30} />
          <Outline x={1457 * k} y={1005 * k} w={card.w} h={246 * k} from={M + 2.65} until={M + 3.9} color="#8c7cff" radius={30} />
        </Screen>
      </Shot>
      {/* keeps the label clear of the screenshot's own buttons */}
      <AbsoluteFill style={{ background: "linear-gradient(transparent 68%, rgba(20,8,14,.96) 90%)", opacity: tween(t, 0.4, 0.9) * (1 - swap) }} />
      {t < M + 0.1 && (
        <div style={{ position: "absolute", right: 110, top: 236, display: "grid", gap: 28, justifyItems: "start", width: 700 }}>
          {checks.map(([glyph, label, at], i) => {
            const p = pop(t, at, 14);
            const leave = tween(t, M - 0.4 + i * 0.03, M - 0.1 + i * 0.03, 0, 1, inOut);
            return (
              <div key={label} style={{ display: "flex", alignItems: "center", gap: 28, padding: "24px 50px 24px 28px", borderRadius: 40, opacity: Math.min(1, p * 1.3) * (1 - leave), translate: `${(1 - p) * 240 + leave * 160}px 0`, ...solidGlass(scenes.protection) }}>
                <Icon glyph={glyph} size={66} color="#ffb3c9" tile="#4a1030" />
                <div style={{ fontFamily: rounded, fontWeight: 750, fontSize: 52, letterSpacing: "-.02em", color: text.primary, whiteSpace: "nowrap" }}>{label}</div>
              </div>
            );
          })}
        </div>
      )}
      <FeatureLabel glyph="shield" scene="protection" title="Security Audit" line="Know what runs on your Mac" at={0.45} until={M - 0.4} />
      <FeatureLabel glyph="gauge" scene="performance" title="System Monitor" line="Live status of your Mac" at={M + 0.6} until={8.05} />
      <Sfx name="whoosh" at={0} volume={0.36} />
      {checks.map(([, label, at]) => (
        <Sfx key={label} name="pop" at={at} volume={0.34} />
      ))}
      <Sfx name="whoosh" at={M - 0.3} volume={0.4} />
      {[0.95, 1.6, 2.15, 2.65].map((at) => (
        <Sfx key={at} name="tick" at={M + at} volume={0.28} />
      ))}
    </AbsoluteFill>
  );
};
