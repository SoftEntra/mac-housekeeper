import React from "react";
import { AbsoluteFill } from "remotion";
import { pop, tween } from "../motion";
import { rounded, sans, text } from "../theme";
import { Burst, SceneFrame, Sfx, useTime, withAlpha, Words } from "../ui";
import { AppIcon, Orbit } from "./Meet";

export const CallToAction: React.FC = () => {
  const t = useTime();
  const p = pop(t, 0, 12, 140);
  const url = pop(t, 2.4, 14);
  const shine = tween(t, 3.4, 4.6, -30, 130, (n) => n);
  const out = tween(t, 6.55, 7.15, 0, 1, (n) => n);
  return (
    <SceneFrame length={7.2} enter={0}>
      <AbsoluteFill style={{ background: `radial-gradient(circle 800px at 960px 290px, ${withAlpha("#8a6cff", 0.4 * Math.min(1, p))}, transparent)` }} />
      <Orbit x={960} y={300} at={0.3} front={false} rx={640} ry={104} size={108} />
      <AppIcon size={380} style={{ position: "absolute", left: 770, top: 94, scale: String(p) }} />
      <Orbit x={960} y={300} at={0.3} front rx={640} ry={104} size={108} />
      <Burst x={960} y={290} at={0.05} radius={480} count={16} size={56} />
      <AbsoluteFill style={{ top: 506, alignItems: "center" }}>
        <Words at={0.75} size={148}>
          Mac Housekeeper
        </Words>
        <Words at={1.95} size={66} style={{ fontWeight: 650, color: text.secondary, letterSpacing: "-.01em", marginTop: 2 }}>
          Free and open source
        </Words>
      </AbsoluteFill>
      <AbsoluteFill style={{ top: 796, alignItems: "center" }}>
        <div
          style={{
            height: 122,
            padding: "0 64px",
            borderRadius: 61,
            display: "flex",
            alignItems: "center",
            fontFamily: rounded,
            fontWeight: 750,
            fontSize: 56,
            letterSpacing: "-.015em",
            color: "#fff",
            scale: String(0.8 + 0.2 * url),
            opacity: Math.min(1, url * 1.3),
            background: `linear-gradient(100deg, transparent ${shine - 14}%, rgba(255,255,255,.38) ${shine}%, transparent ${shine + 14}%), linear-gradient(100deg, #2478e8, #7a35e0)`,
            boxShadow: "inset 0 2px 0 rgba(255,255,255,.4), 0 0 0 9px rgba(255,255,255,.08), 0 20px 90px rgba(110,70,240,.65)",
          }}
        >
          softentra.com/apps/mac-housekeeper
        </div>
        <div style={{ fontFamily: sans, fontWeight: 500, fontSize: 34, color: text.secondary, marginTop: 36, opacity: tween(t, 3.0, 3.5) }}>For macOS 14 or newer, on Apple silicon and Intel</div>
      </AbsoluteFill>
      <AbsoluteFill style={{ background: "#000", opacity: out }} />
      <Sfx name="reveal" at={0} volume={0.6} />
      <Sfx name="pop" at={2.4} volume={0.35} />
      <Sfx name="clean-done" at={2.45} volume={0.4} />
    </SceneFrame>
  );
};
