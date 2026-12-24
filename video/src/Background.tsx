import React from "react";
import { AbsoluteFill, Img, interpolateColors, staticFile, useCurrentFrame } from "remotion";
import { Scene, SceneKey, scenes } from "./theme";
import { BEAT, BEATS } from "./timeline";

const at = (beat: number) => beat * BEAT;
/** The room's light changes colour between scenes instead of cutting. */
const lights: [number, SceneKey][] = [
  [at(BEATS.hook[0]), "hook"],
  [at(BEATS.meet[0]), "checkup"],
  [at(36), "cleanup"],
  [at(BEATS.uninstall[0]), "applications"],
  [at(BEATS.map[0]), "map"],
  [at(BEATS.files[0]), "files"],
  [at(BEATS.watch[0]), "protection"],
  [at(88), "performance"],
  [at(BEATS.undo[0]), "success"],
  [at(BEATS.trust[0]), "map"],
  [at(BEATS.cta[0]), "checkup"],
];

export const Background: React.FC = () => {
  const frame = useCurrentFrame();
  const color = (key: keyof Scene) => {
    const inputs: number[] = [];
    const outputs: string[] = [];
    lights.forEach(([start, scene], i) => {
      if (i > 0) {
        inputs.push(start - 14);
        outputs.push(scenes[lights[i - 1][1]][key]);
      }
      inputs.push(i === 0 ? 0 : start + 22);
      outputs.push(scenes[scene][key]);
    });
    return interpolateColors(frame, inputs, outputs);
  };
  const drift = (speed: number, phase: number, amount: number) => Math.sin(frame / speed + phase) * amount;
  const blob = (c: string, x: number, y: number, r: number) =>
    `radial-gradient(circle ${r}px at ${x}px ${y}px, ${c} 0%, transparent 100%)`;
  return (
    <AbsoluteFill style={{ backgroundColor: color("base") }}>
      <AbsoluteFill
        style={{
          background: [
            blob(color("a"), 620 + drift(260, 0, 160), 40 + drift(310, 1, 90), 1050),
            blob(color("b"), 1720 + drift(290, 2, 130), 240 + drift(240, 4, 120), 980),
            blob(color("c"), 900 + drift(330, 3, 220), 1120 + drift(270, 5, 80), 900),
          ].join(","),
        }}
      />
      <AbsoluteFill style={{ background: "radial-gradient(ellipse at 50% 45%, transparent 45%, rgba(0,0,0,.42) 100%)" }} />
      <Img
        src={staticFile("grain.png")}
        style={{
          position: "absolute",
          left: -((Math.floor(frame / 3) * 67) % 180),
          top: -((Math.floor(frame / 3) * 101) % 180),
          mixBlendMode: "overlay",
          opacity: 0.16,
        }}
      />
    </AbsoluteFill>
  );
};
