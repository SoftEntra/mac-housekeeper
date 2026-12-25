import React from "react";
import { Composition } from "remotion";
import { Promo } from "./Promo";
import { BEAT, FPS, TOTAL_BEATS } from "./timeline";

export const RemotionRoot: React.FC = () => (
  <Composition id="Promo" component={Promo} width={1920} height={1080} fps={FPS} durationInFrames={TOTAL_BEATS * BEAT} />
);
