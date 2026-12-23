# Art direction: lit glass on deep scenes

The brief for the immersive redesign ([ui-redesign-plan.md](ui-redesign-plan.md), task P0.1). It sets the look that
the mockups ([mockups/](mockups/), canvas: https://claude.ai/artifact/RSDDZdEyFhyNSqAkHiimgm), the illustrations
(A.1–A.5) and every redesigned screen follow.

## The idea

Each area of the app is a **dark room lit by one coloured light**. In it floats a single **glass object** that stands
for the area. The interface is made of the same frosted glass, so the controls and the illustration feel like one
material. The work happens in the light: the big round button glows, results count up, and a finished cleanup ends
with one bright moment.

It should feel calm, precise and trustworthy: a tool that explains itself, never a game and never an alarm.

## References (mood board)

| Reference | What we take | What we leave |
|---|---|---|
| macOS 26 Liquid Glass and the HIG on materials | Glass only on the navigation and control layer; concentric corner radii; content stays legible | Glass on content itself |
| Apple Weather for Mac | A full-window scene that sets the mood, with text placed straight on it | Photographic skies |
| Apple Fitness and Activity rings | Progress as a gradient ring with a lit end; one ring per job | Multiple competing rings |
| Apple Music, Now Playing | A soft background that drifts slowly in the scene's colours | Fast or audio-reactive motion |
| Raycast | Keyboard-first, dense rows that stay calm, crisp hairlines | Command-palette navigation |
| iStat Menus | A menu bar panel that you read at a glance | Graph overload |
| DaisyDisk | The storage sunburst as the hero of its screen | Its exact palette and layout |
| CleanMyMac (category benchmark) | One big button per area and illustrated scenes, the class we compete in | Its illustrations, characters, feature names (see D3), fear copy and upsells |

## Motif: lit glass objects

One object per area, drawn as 2–4 layered vector PDFs (decision D4) so the layers can move on their own (A.4):

| Area | Object | Layers |
|---|---|---|
| Checkup | Glass core with the five area moons on a tilted orbit (built: `CheckupArtwork`) | halo, back of the orbit, core, front of the orbit with moons |
| Cleanup | A cluster of glass bubbles rising, the largest catching the light | halo, back bubbles, front bubble, glints |
| Protection | A faceted glass shield with a soft inner glow and an etched check | halo, shield, inner light, check |
| Performance | A glass dial; a streak of light traces the needle | halo, dial, needle, light streak |
| Applications | Three glass app tiles fanned like cards | halo, back tiles, front tile |
| My Files | A stack of frosted sheets, the top one lifted | halo, stack, lifted sheet |
| Storage Map | Concentric glass rings seen from above, one segment lit | halo, rings, lit segment |
| Success | A ring that fills, then the brand sparkle bursts | halo, ring, disc and check, sparkles |

The **four-point sparkle** from the app icon (`docs/branding/mac-housekeeper-hd.svg`) is the brand's signature. It
appears only on Checkup and on success, so it keeps its meaning: "this is good news".

The **app icon** is one porcelain house with that sparkle cut out of it, on the brand gradient. The tile follows
Apple's macOS grid (824 px on a 1024 px canvas, continuous corners). At 16 and 32 px it uses
`docs/branding/mac-housekeeper-small.svg`: a pixel-aligned tile, one larger sparkle and no shadows.
The **menu bar glyph** (`MenuBarGlyph` in the asset catalog) is the same house and sparkle as an 18 pt template image.

## Light and material

- **One key light from the top left**, about 35°, as on the app icon. Every object has its highlight on the upper
  left. A **rim light** in the scene's glow colour runs along the lower-right edges.
- Materials: frosted glass (objects and interface), porcelain white (`#F1F6FF`, from the icon) for glyphs and
  sparkles, and glowing cores. No metal, wood, paper, photos or 3D-rendered figures.
- Shadows on a scene take the scene's colour, never flat black under objects. Glass panels cast
  `0 10 30` black at 28%.

## Colour

The scenes are defined in `Sources/DesignTokens/Scenes.swift` and checked for contrast by `ContrastTests`. The area
hue appears as glow; it is never a bright full-bleed colour behind text.

| Area | Base | Button gradient | Glow |
|---|---|---|---|
| Checkup | `#0E0B2C` | `#7E6BFF` → `#4B2FD6` | `#8A6CFF` |
| Cleanup | `#04201B` | `#2CC08A` → `#0B7F5A` | `#2EE6A0` |
| Protection | `#22061A` | `#F0567F` → `#B81F4C` | `#FF5A8A` |
| Performance | `#221006` | `#F59A2A` → `#B24E06` | `#FFA640` |
| Applications | `#07142E` | `#4C9BFF` → `#1A5FD8` | `#55A8FF` |
| My Files | `#041E26` | `#25B5C6` → `#087585` | `#36E0F0` |
| Storage Map | `#110A30` | `#8C7CFF` → `#5038E0` | `#7A9CFF` |
| History | `#10151D` | `#8A9BB8` → `#51627E` | `#9AB0D0` |
| Success | `#04221A` | `#2CBF7E` → `#0B7A4B` | `#3CF0A0` |

- Text on scenes is white at three strengths: primary 100%, secondary 74%, tertiary 54% (hints only).
- Status colours on scenes: done and safe `#7CF5C0`, worth a look `#FFC982`, needs attention `#FF7FA0`. Each always
  comes with a word or an icon, never colour alone.
- The brand gradient (`#20C9F4` → `#0879E8` → `#6740D9`) is for the app mark, the menu bar panel header and
  onboarding only.

## Type

- **SF Pro Rounded, heavy** for headlines (`display`, 44–50 pt) and big figures (summary totals up to 76 pt).
  The number is the picture on summary screens, so set it large, tight (−2 pt tracking) and with tabular digits.
- **SF Pro** for everything else, using the system text styles.
- Sentence case everywhere. No all-caps labels above headlines: the sidebar and the tab strip already say where you
  are, so headlines stand alone.

## Layout

- Window: minimum 960×640 pt, default 1160×810 pt. The scene fills the whole window, behind the sidebar and the
  title bar.
- **Scan screens:** text column on the left (at most 400 pt), illustration on the right (about 400 pt), and an action
  dock at the bottom centre. The dock holds the 104 pt round button, one caption line under it, and optional glass
  tiles at either end.
- **Checkup before a scan:** headline and illustration side by side, then four borderless cards saying what a scan covers
  (or what the last one found there; a click opens the area) with the
  144 pt scan button on their right (blue to violet, inside a bright ring), then one glass status bar: free space, last
  checkup and status. The illustration is a generic laptop drawn in code. Its lid opens once per launch, waves flow
  across the screen, and the five areas circle it in depth. During a scan the areas hold still and show their progress. The status says "All good" only when every check ran and found nothing.
- **Review screens:** tool tabs at the top left, a title row with search and sort, two glass panes (categories
  290 pt, items flexible) and a floating action capsule at the bottom.
- Spacing on an 8 pt grid (8, 12, 16, 24, 40, 56). Radii: window 16, glass panels 18, rows 11, tiles 7–10, pills 999.

### Sidebar

The current sidebar lists 17 modules under 6 faint group headings, scrolls at the default window size and keeps
storage in a separate strip. The new one, a floating glass panel inset 8 pt from the window edge and 252 pt wide,
replaces it (mockup 7):

- 7 areas, then History pinned to the bottom, then one status card (storage ring with the percentage used
  inside, Full Disk Access, helper). When the window is tall enough, the card also shows CPU and memory live. It fits
  without scrolling at 960×640.
- Rows share the panel's height, so there is no gap in the middle: 46 pt when space is short, up to 72 pt. Each has a
  tile in the area's gradient (60% of the row, at most 38 pt), a semibold label (13–14 pt) over a one-line description
  (11–12 pt), and a trailing badge with a figure from the last scan in a small capsule. A fading line sets History apart.
- Tiles glow in their area's colour. On the selected row the tile is white with a coloured glyph, so it stands out from
  the pill.
- Selection is a pill in the area's accent colour (its darker end, so white text keeps 4.5:1) that slides between rows. Hover is white 7%. Keyboard
  focus is a 2 pt `#B4A6FF` ring. "Needs attention" is a rose dot that VoiceOver reads out.
- Collapsed, it becomes a 76 pt rail of tiles with dot badges and tooltips (the mockup shows 60 pt; 76 pt keeps the
  traffic lights inside it).

## Motion

- Ambient motion is slow: scene drift over 20 s or more, glows breathing over 2.4 s. It runs in Core Animation,
  pauses while the window is inactive and holds still under Reduce Motion.
- Responses are quick: springs of 0.24–0.32 s for selection, press and phase changes.
- **One celebration per flow**, on Done: the ring fills, the sparkles burst and the total counts up. Nothing else
  bounces or pops.

- The Checkup laptop is the one exception to "nothing else moves": one orbit takes 44 s, and the scene leans at most
  8° towards the pointer.

## Sound

On by default and very quiet, following the system's "Play user interface sound effects" setting, with a toggle in
Settings (D5). Four original tones: scan start, scan done, cleanup done and error.

## Voice

- A button says what it does, and the line under it says exactly how much it moves: *Clean*, "Moves 6.3 GB of safe
  items to the Trash. You can undo this."
- Be honest about the Trash. Space comes back only when the Trash is emptied, so say "cleaned up" and "moved to the
  Trash", never "freed", until it is.
- No fear. "No threats found" and "Worth a look", not "Your Mac is at risk!". Use red only for a real problem.
- Sentence case, no exclamation marks, numbers always with units. Every removal mentions undo.

## Accessibility fallbacks

- **Increase Contrast:** a flat scene colour, solid white edges on glass and the selection pill, and secondary text
  at 86%.
- **Reduce Transparency:** each scene's opaque panel colour (`solidPanel`) in place of glass.
- **Reduce Motion:** everything appears in its final state, and spinners become dotted rings.
- **Light mode (D1):** scenes stay dark. Native surfaces (the Settings window, alerts, menus and sheets that are not
  on a scene) follow the system appearance.

## Never

- Copy another product's illustrations, characters, icons or feature names.
- Emoji, stock 3D renders or photographic textures.
- A bright full-bleed colour behind text.
- More than one primary button on a screen.
- Colour as the only signal of a state.
