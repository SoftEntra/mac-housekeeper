import { continueRender, delayRender, staticFile } from "remotion";

/** Scene colours from Sources/DesignTokens/Scenes.swift. */
export type Scene = { base: string; a: string; b: string; c: string; glow: string; top: string; bottom: string };

export const scenes = {
  hook: { base: "#0a0e14", a: "#26344a", b: "#1e2a40", c: "#161e2a", glow: "#9ab0d0", top: "#8a9bb8", bottom: "#51627e" },
  checkup: { base: "#0e0b2c", a: "#23207a", b: "#3a1c78", c: "#0b1a52", glow: "#8a6cff", top: "#7e6bff", bottom: "#4b2fd6" },
  cleanup: { base: "#04201b", a: "#054a3c", b: "#0a3f4a", c: "#084638", glow: "#2ee6a0", top: "#2cc08a", bottom: "#0b7f5a" },
  protection: { base: "#22061a", a: "#6a1434", b: "#4a1048", c: "#5c1238", glow: "#ff5a8a", top: "#f0567f", bottom: "#b81f4c" },
  performance: { base: "#221006", a: "#633006", b: "#5a1e10", c: "#5a2a08", glow: "#ffa640", top: "#f59a2a", bottom: "#b24e06" },
  applications: { base: "#07142e", a: "#0e3a86", b: "#182c7a", c: "#123e80", glow: "#55a8ff", top: "#4c9bff", bottom: "#1a5fd8" },
  files: { base: "#041e26", a: "#054552", b: "#0a3a5c", c: "#064a56", glow: "#36e0f0", top: "#25b5c6", bottom: "#087585" },
  map: { base: "#110a30", a: "#2c1a80", b: "#0e3270", c: "#30208a", glow: "#7a9cff", top: "#8c7cff", bottom: "#5038e0" },
  success: { base: "#04221a", a: "#054c34", b: "#08404a", c: "#07432f", glow: "#3cf0a0", top: "#2cbf7e", bottom: "#0b7a4b" },
} satisfies Record<string, Scene>;

export type SceneKey = keyof typeof scenes;

export const text = { primary: "#fff", secondary: "rgba(255,255,255,.76)", tertiary: "rgba(255,255,255,.56)" };
export const status = { safe: "#32d74b", review: "#ff9f0a", expert: "#ff6961", mint: "#7cf5c0" };

/** SF Pro Rounded for headlines and figures, SF Pro for everything else, as in the app. */
export const rounded = "'Promo Rounded', ui-rounded, -apple-system, sans-serif";
export const sans = "-apple-system, BlinkMacSystemFont, sans-serif";

if (typeof document !== "undefined") {
  const handle = delayRender("Loading SF Pro Rounded");
  new FontFace("Promo Rounded", `url(${staticFile("fonts/SFNSRounded.ttf")})`, { weight: "100 900" })
    .load()
    .then((face) => {
      document.fonts.add(face);
      continueRender(handle);
    })
    .catch((error) => {
      console.error("Run scripts/assets.sh first: the headline font is missing.", error);
      continueRender(handle);
    });
}
