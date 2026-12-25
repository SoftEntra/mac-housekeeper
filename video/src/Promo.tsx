import React from "react";
import { Audio } from "@remotion/media";
import { AbsoluteFill, interpolate, Sequence, staticFile, useCurrentFrame } from "remotion";
import { Background } from "./Background";
import { CallToAction } from "./scenes/CallToAction";
import { Files } from "./scenes/Files";
import { Hook } from "./scenes/Hook";
import { Meet } from "./scenes/Meet";
import { StorageMap } from "./scenes/StorageMap";
import { Tour } from "./scenes/Tour";
import { Trust } from "./scenes/Trust";
import { Undo } from "./scenes/Undo";
import { Uninstall } from "./scenes/Uninstall";
import { Watch } from "./scenes/Watch";
import { BEAT, BEATS, FPS, OVERLAP, VOICE } from "./timeline";

const show: [keyof typeof BEATS, React.FC][] = [
  ["hook", Hook],
  ["meet", Meet],
  ["tour", Tour],
  ["uninstall", Uninstall],
  ["map", StorageMap],
  ["files", Files],
  ["watch", Watch],
  ["undo", Undo],
  ["trust", Trust],
  ["cta", CallToAction],
];

/** Music that dips under the voice and swells between lines. */
const Music: React.FC = () => {
  const t = useCurrentFrame() / FPS;
  const speaking = Math.max(
    ...VOICE.map((v) => interpolate(t, [v.start - 0.25, v.start + 0.05, v.start + v.length, v.start + v.length + 0.45], [0, 1, 1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" })),
  );
  return <Audio src={staticFile("music.wav")} volume={0.55 + ((t < 7.2 ? 0.34 : 0.17) - 0.55) * speaking} />; // the hook's music is quiet already
};

export const Promo: React.FC = () => (
  <AbsoluteFill style={{ backgroundColor: "#000" }}>
    <Background />
    {show.map(([key, Scene]) => (
      <Sequence key={key} name={key} from={BEATS[key][0] * BEAT} durationInFrames={BEATS[key][1] * BEAT + (key === "cta" ? 0 : OVERLAP)}>
        <Scene />
      </Sequence>
    ))}
    <Music />
    {VOICE.map((v) => (
      <Sequence key={v.id} name={`Voice ${v.id}`} from={Math.round(v.start * FPS)} layout="none">
        <Audio src={staticFile(`voice/${v.id}.wav`)} volume={1} />
      </Sequence>
    ))}
  </AbsoluteFill>
);
