import React from "react";
import { AbsoluteFill } from "remotion";
import { inOut, pop, tween } from "../motion";
import { rounded, scenes, SceneKey, text } from "../theme";
import { glass, Glyph, SceneFrame, Sfx, Tile, useTime, Words } from "../ui";

const tools: [Glyph, SceneKey, string][] = [
  ["sparkle", "checkup", "Checkup"],
  ["trash", "cleanup", "System Junk"],
  ["cloud", "cleanup", "Cloud Space"],
  ["shield", "protection", "Security Audit"],
  ["eyeOff", "protection", "Privacy"],
  ["lock", "protection", "App Permissions"],
  ["power", "performance", "Login Items"],
  ["wrench", "performance", "Maintenance"],
  ["pulse", "performance", "System Monitor"],
  ["apps", "applications", "Uninstaller"],
  ["refresh", "applications", "Updater"],
  ["puzzle", "applications", "Extensions"],
  ["box", "files", "Large Files"],
  ["copies", "files", "Duplicates"],
  ["photo", "files", "Similar Photos"],
  ["pie", "map", "Storage Map"],
];
const promises: [string, number][] = [
  ["No subscription", 1.55],
  ["No account", 2.57],
  ["No telemetry", 3.37],
];

export const Trust: React.FC = () => {
  const t = useTime();
  const away = tween(t, 1.3, 1.75, 0, 1, inOut);
  return (
    <SceneFrame length={4.8}>
      <AbsoluteFill style={{ top: 62, alignItems: "center" }}>
        <Words at={0.2} until={1.25} size={128}>
          16 tools
        </Words>
      </AbsoluteFill>
      <AbsoluteFill style={{ top: 110, placeContent: "center", display: "grid", gridTemplateColumns: "repeat(4, 416px)", gap: 26, opacity: 1 - away * 0.86, scale: String(1 + away * 0.12), filter: away > 0 ? `blur(${away * 9}px)` : undefined }}>
        {tools.map(([glyph, scene, name], i) => {
          const p = pop(t, 0.02 + ((i % 4) + Math.floor(i / 4)) * 0.075, 14);
          return (
            <div key={name} style={{ display: "flex", alignItems: "center", gap: 22, height: 150, padding: "0 24px", borderRadius: 36, scale: String(0.5 + 0.5 * p), opacity: Math.min(1, p * 1.3), ...glass(scenes[scene].glow, 0.13) }}>
              <Tile glyph={glyph} colors={scenes[scene]} size={92} />
              <div style={{ fontFamily: rounded, fontWeight: 750, fontSize: 37, letterSpacing: "-.02em", lineHeight: 1.08, color: text.primary }}>{name}</div>
            </div>
          );
        })}
      </AbsoluteFill>
      <AbsoluteFill style={{ justifyContent: "center", alignItems: "center", gap: 14 }}>
        {promises.map(([line, at]) => (
          <Words key={line} at={at} size={176}>
            {line}
          </Words>
        ))}
      </AbsoluteFill>
      <Sfx name="whoosh-soft" at={0} volume={0.35} />
      {tools.map(([, , name], i) => (i % 2 ? null : <Sfx key={name} name="tick" at={0.05 + i * 0.03} volume={0.14} />))}
      {promises.map(([line, at]) => (
        <Sfx key={line} name="key" at={at} volume={0.55} />
      ))}
    </SceneFrame>
  );
};
