import React from "react";
import { AbsoluteFill } from "remotion";
import { inOut, into, pop, tween } from "../motion";
import { rounded, sans, scenes, text } from "../theme";
import { Cursor, FeatureLabel, Icon, Outline, Screen, Sfx, Shot, solidGlass, useLeave, useTime } from "../ui";

const c = { x: 1118.5, y: 838.5 };
const click = 3.75;
/** Users holds 192.29 of 337.89 GB: this much of the circle. */
const users = (192.29 / 337.89) * 2 * Math.PI;

const arc = (inner: number, outer: number, end: number) => {
  const at = (r: number, a: number) => `${c.x + Math.sin(a) * r} ${c.y - Math.cos(a) * r}`;
  return `M${at(outer, 0)}A${outer} ${outer} 0 ${end > Math.PI ? 1 : 0} 1 ${at(outer, end)}L${at(inner, end)}A${inner} ${inner} 0 ${end > Math.PI ? 1 : 0} 0 ${at(inner, 0)}Z`;
};

export const StorageMap: React.FC = () => {
  const t = useTime();
  const wipe = tween(t, 0.25, 2.1, 0, 360, inOut);
  const chosen = pop(t, click, 16);
  const dive = tween(t, 5.2, 6.25, 0, 1, into);
  const tip = pop(t, click + 0.08, 13);
  const total = tween(t, 0.25, 2.1, 0, 337.89, inOut);
  return (
    <AbsoluteFill style={{ opacity: tween(t, 0, 0.3) * (1 - useLeave(6)), scale: String(1 + dive * 0.9), transformOrigin: "58% 62%" }}>
      <Shot
        glow={scenes.map.glow}
        camera={[
          { t: 0, x: c.x, y: c.y, s: 0.8 },
          { t: 2.0, x: c.x, y: c.y, s: 0.92 },
          { t: 3.1, x: 1500, y: 830, s: 0.78 },
          { t: 4.6, x: 1480, y: 830, s: 0.8 },
          { t: 6, x: 1300, y: 900, s: 1.0 },
        ]}
      >
        <Screen name="storage-map">
          {wipe < 360 && (
            <>
              <div
                style={{
                  position: "absolute",
                  left: c.x - 560,
                  top: c.y - 560,
                  width: 1120,
                  height: 1120,
                  background: "#1c1c1c",
                  maskImage: `conic-gradient(transparent ${wipe}deg, #000 ${wipe + 0.6}deg)`,
                }}
              />
              <svg width={2560} height={1600} style={{ position: "absolute", inset: 0 }}>
                <line x1={c.x} y1={c.y} x2={c.x + Math.sin((wipe * Math.PI) / 180) * 548} y2={c.y - Math.cos((wipe * Math.PI) / 180) * 548} stroke="#fff" strokeWidth={5} strokeLinecap="round" opacity={0.85} style={{ filter: "drop-shadow(0 0 14px #fff)" }} />
                <circle cx={c.x} cy={c.y} r={90} fill="#1a1a1a" />
              </svg>
              <div style={{ position: "absolute", left: c.x - 100, top: c.y - 26, width: 200, textAlign: "center", fontFamily: sans, fontWeight: 700, fontSize: 31, color: "#e6e6e6", fontVariantNumeric: "tabular-nums" }}>{total.toFixed(2)} GB</div>
            </>
          )}
          <svg width={2560} height={1600} style={{ position: "absolute", inset: 0, opacity: chosen }}>
            <path d={arc(91, 541, users)} fill="rgba(255,255,255,.1)" stroke="#fff" strokeWidth={6} strokeLinejoin="round" style={{ filter: "drop-shadow(0 0 20px rgba(255,255,255,.7))" }} />
          </svg>
          <Outline x={1722} y={360} w={802} h={76} from={click + 0.05} until={6.4} color="#8ce06f" radius={18} />
          <div style={{ position: "absolute", left: 1300, top: 1010, scale: String(tip), transformOrigin: "0 0", borderRadius: 32, padding: "22px 40px 22px 26px", display: "flex", gap: 22, alignItems: "center", opacity: Math.min(1, tip * 1.5), ...solidGlass(scenes.map) }}>
            <Icon glyph="folder" size={70} color="#8ce06f" tile="#1c1650" />
            <div>
              <div style={{ fontFamily: rounded, fontWeight: 800, fontSize: 50, color: text.primary, lineHeight: 1.1 }}>Users</div>
              <div style={{ fontFamily: sans, fontSize: 34, color: text.secondary }}>192.29 GB</div>
            </div>
          </div>
          <Cursor
            from={2.7}
            until={5.2}
            clicks={[click]}
            path={[
              [2.7, 1720, 1420],
              [click - 0.12, 1270, 960],
              [5.2, 1275, 965],
            ]}
          />
        </Screen>
      </Shot>
      <FeatureLabel glyph="pie" scene="map" title="Storage Map" line="See what fills your disk" at={0.7} until={4.9} />
      <Sfx name="whoosh-soft" at={0.2} volume={0.4} />
      <Sfx name="scan-done" at={2.05} volume={0.32} />
      <Sfx name="click" at={click} volume={0.7} />
      <Sfx name="pop" at={click + 0.08} volume={0.35} />
      <Sfx name="whoosh" at={5.35} volume={0.42} />
    </AbsoluteFill>
  );
};
