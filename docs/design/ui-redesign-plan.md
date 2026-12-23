# UI Redesign Plan: Immersive Design Language

**Goal:** move Mac Housekeeper from a "native System Settings" look to an immersive, illustrated, premium
look in the same class as CleanMyMac, and do better than it where we can: clearer explanations, undo
everywhere, accessibility, keyboard use and no upsell screens.

This plan is split into phases. Each phase has a goal, tasks and exit criteria. Task sizes are rough:
**S** under half a day, **M** 1–2 days, **L** 3–5 days.

---

## 1. Where the UI is today

| Area | Current state | Gap to the target |
|---|---|---|
| Window shell | `NavigationSplitView` with the system sidebar, unified toolbar, `windowBackgroundColor` detail | The window reads as two separate panes. The target is one continuous canvas where the scene flows behind the sidebar and toolbar |
| Navigation | 17 modules in 6 groups (`SidebarGroup` in `Appearance.swift`) | Too many top-level items for a "one big button" product. The target has about 7 areas with tools inside them |
| Colour | Adaptive light/dark, faint hue washes (`IntroBackdrop`, `HeaderBackdrop`) | Washes are too subtle to set a mood. Each area needs its own deep, saturated scene |
| Surfaces | Opaque `controlBackgroundColor` cards (`Panel`, `HoverCard`, `ReviewStyle`) | The target uses frosted glass over the scene |
| Primary action | `.borderedProminent` capsule buttons, `ActionBar` on `.bar` | No signature control. The target has a large circular action button that shows progress while it runs |
| Artwork | One SwiftUI-drawn desktop for Smart Care, glyph tiles for everything else (`ModuleArtwork`) | The target has a large original illustration per area, animated during scans |
| Scan flow | Intro → Scanning (ring) → Results (dense list) → Done | No summary step between scan and review, little animation, plain Done state |
| Review screens | System `List`/`Table`, `DisclosureGroup`, inset style | Dense and functional, but plain. The target uses a two-pane review on glass |
| Menu bar | Light popover, 2×2 metric grid, buttons | The target is a dark glass dashboard whose tiles open detail views |
| Onboarding | 3-step sheet with an icon and text | The target is a cinematic welcome with illustrated permission guides |

What we keep: the tokens in `Appearance.swift` (`Metrics`, `Motion`, `TilePalette`), the
contrast-safe status colours, the Reduce Motion and contrast handling already in place, the
phase model (`ScanPhase`), and every safety rule in
[S1](../features/README.md#s1-safety-model-non-negotiable).

## 2. Target design language

What we take from the CleanMyMac *style* (not its assets):

1. **Immersive scenes.** Every area has a full-window, deep gradient scene with soft glows. The sidebar
   and toolbar float on top of it as translucent glass.
2. **Hero illustration.** Each area has one large, dimensional illustration that animates while scanning.
3. **One big button.** A circular primary button sits bottom-centre: *Scan* → progress ring with *Stop*
   → *Clean*/*Run*. "Review Details" is a secondary link next to it.
4. **Summary before detail.** A scan ends on a big counting number and a few highlights, not on a long list.
   Detailed review is one click away.
5. **Glass review panes.** Detail screens use a two-pane layout (categories with checkboxes on the left,
   items on the right) on frosted panels.
6. **Rich motion.** Count-up numbers, spring presses, hover glows, scene colour transitions, a success
   moment at the end of a cleanup, and optional subtle sounds.
7. **Dark glass menu bar dashboard** with tiles that open detail views.

Where we aim to be **better**:

| Area | Our approach |
|---|---|
| Transparency | Every item keeps "Why is this here?" (the rule description), its safety level and where it lives on disk |
| Safety | One-click *Clean* on a summary removes only **safe** items, and the button says so. Everything else needs review. Undo stays on every Done screen |
| Accessibility | Every scene has Reduce Motion, Reduce Transparency and Increase Contrast fallbacks. White text keeps 4.5:1 contrast. Every flow works by keyboard and VoiceOver |
| Platform | Native Liquid Glass (`glassEffect`) on macOS 26+, with material fallbacks back to macOS 14 |
| Keyboard | ⌘1–8 switch areas, Return runs the big button, Esc stops, Space opens Quick Look, ⌘A selects all in a review pane |
| Honesty | No upsell screens, no fake urgency, no alarm colours for harmless findings. Any health score uses a documented formula |
| Weight | Animations pause when the window is hidden or inactive. Idle CPU stays near zero |

## 3. Guardrails

- **Original work only.** Do not copy CleanMyMac's illustrations, icons, sounds, copy text or exact layouts.
  Use an original visual theme. Suggested motif for "Mac Housekeeper": soft 3D household objects (a broom,
  a dust pan, a shield-shaped door, a toolbox, a magnifying glass over boxes) lit in the area's colours.
- **Feature names.** "Smart Care", "Space Lens" and "Cloud Cleanup" are also the names of features in
  MacPaw's CleanMyMac. Once the app looks this similar, keeping them invites confusion. See decision D3.
- **Contrast first.** Scenes are **dark-based** gradients that use the area hue as glow, not bright
  full-bleed colour. White on bright orange or green is about 2:1, which fails. Each scene's lightest
  region must keep 4.5:1 for secondary text, checked by a test (task P1.3).
- **macOS 14 baseline.** Newer APIs only behind `if #available`: `MeshGradient` (15+), `glassEffect` (26+).
- **SwiftLint strict** still passes in CI after every phase.

---

## Phase 0: Direction and decisions

**Goal:** settle the choices that change everything after them, and agree on the look before writing code.

- [x] **P0.1 Mood board and direction** (S): collect references for immersive Mac utilities, pick an original illustration motif, write a one-page art direction brief (lighting, materials, palette per area). *Done when:* the brief is in `docs/design/art-direction.md`.
- [x] **P0.2 Key screen mockups** (M): mock up 6 screens: Smart Care intro, Smart Care scanning, Smart Care results, Cleanup review (two-pane), Done, menu bar dashboard. Use Figma or an HTML prototype. *Done when:* the mockups are approved.
- [x] **P0.3 Baseline screenshots** (S): capture every module in its current state, light and dark, for before/after comparison. *Done when:* the screenshots are in `docs/design/baseline/`.
- [x] **P0.4 Record the decisions below** (S). *Done when:* D1–D5 are answered in this file.

### Decisions

Decided on 22 Dec 2026: the recommended option in each case.

| # | Decision | Options | Decided |
|---|---|---|---|
| D1 | Appearance | A) Immersive dark scenes always · B) Dark scenes plus a separate light-tinted set · C) Keep adaptive | **A.** Scenes are dark in both system appearances, with automatic fallbacks for Increase Contrast and Reduce Transparency. Native surfaces that are not on a scene (the Settings window, alerts, menus, sheets) still follow the system. B would double the design and QA work. [S4](../features/README.md#s4-ux-conventions) is updated to match |
| D2 | Navigation | A) 7 areas with tools inside them · B) Keep 17 sidebar items, restyled | **A** (mapping below; sidebar spec in [art-direction.md](art-direction.md#sidebar)) |
| D3 | Feature names | Keep "Smart Care"/"Space Lens"/"Cloud Cleanup", or rename | **Rename:** Smart Care → **Checkup**, Space Lens → **Storage Map**, Cloud Cleanup → **Cloud Space**. The old names are a competitor's feature names. Other tool names stay. The rename lands with P2.4, in the UI, docs and CLI help |
| D4 | Illustration format | A) Layered vector PDFs animated in SwiftUI · B) SwiftUI-drawn (like today's `ModuleArtwork`) · C) Lottie or Rive files | **A**: no new dependency, crisp at any size, and 2–4 layers per illustration can move independently. Exception: art that shows live state (the Checkup orb's per-area progress, the success ring) stays drawn in SwiftUI |
| D5 | Sounds | Off, on by default, or opt-in | **On by default, very subtle**, following the system "Play user interface sound effects" setting, with a toggle in Settings. The four tones are synthesised in memory (Phase 1) |

Area mapping for D2 (A):

| Area | Tools inside it (shown as a tab strip) |
|---|---|
| Checkup | — |
| Cleanup | System Junk · Cloud Space |
| Protection | Security Audit · Privacy · App Permissions |
| Performance | Login Items · Maintenance · System Monitor |
| Applications | Uninstaller · Updater · Extensions |
| My Files | Large & Old Files · Duplicates · Similar Photos |
| Storage Map | — |
| History (pinned to the bottom of the sidebar) | — |

**Exit criteria:** D1–D5 decided, mockups approved, art brief written.

**Status (22 Dec 2026): done.** D1–D5 use the recommended options, and the mockups were approved without a review
round at the owner's request. Comment on the canvas to revise them. Where everything is:

- Art direction: [art-direction.md](art-direction.md).
- Mockups: canvas https://claude.ai/artifact/RSDDZdEyFhyNSqAkHiimgm, with renders in [mockups/](mockups/) and the
  board sources in `mockups/source/`. A seventh board specifies the new sidebar (layouts and every row state).
- Baseline: [baseline/](baseline/), 17 modules in light and dark, taken with the new debug launch argument
  `-StartModule <module>`. Several show data from the Mac they were taken on; see its README before committing.

The mockups change these later tasks:

- **P4.3 Results** is one glass report with a row per area (finding, status, *Include* and *Review*) instead of five
  cards. It reads as a checkup report, scans faster and fits at 960×640. The headline total is only what *Clean*
  moves (safe, included items), not everything found.
- **P3.5 and P4.4 Done** have no round button: the success mark takes its place. The "Next step" card becomes a
  per-area list that shows what moved to the Trash and what is left to review, each with a *Review* button.
- **P3.1 and later:** no all-caps area label above headlines. The sidebar and the tab strip already name the area
  (`Font.eyebrow` stays for the Design Gallery only).
- **P4.1 Intro** (refined 22 Dec 2026):
  - A chip naming the Mac (model, chip, macOS version) sits above the headline.
  - The five checks are a glass list, each row showing what was found last time.
  - The orb has glass moons with area glyphs, the brand sparkle in its core and a light that travels around the
    orbit.
  - The button has rings around it and a *Return* keycap hint under it.
  - The dock's two cards show the last checkup (with a chart of the last six) and automatic checkups (with a switch).
  - Storage and access stay in the sidebar status card (P2.6), so they are not shown twice.
  - Window controls sit in one glass toolbar capsule: Schedule, Help and Settings.
- **Copy rule:** say "cleaned up" and "moved to the Trash", not "freed", because the space returns only when the Trash
  is emptied.

---

## Phase 1: Design system v2

**Goal:** build every token and primitive the new screens need, before touching any screen.
Split `App/Sources/Views/Appearance.swift` into `App/Sources/DesignSystem/` (`Scene.swift`, `Glass.swift`,
`Buttons.swift`, `Typography.swift`, `Motion.swift`, `Controls.swift`).

- [x] **P1.1 Scene model** (M): add `enum Area` (from D2) and `SceneStyle` (base colour, 2–3 glow colours, accent, illustration name). Map every `Module` to its area. `Module.hue` and `palette` stay for icon tiles. *Done when:* each area has a style, and the old `IntroBackdrop` call sites can switch to it.
- [x] **P1.2 `SceneBackground`** (M): full-window background built from a dark base, area glows and fine grain. Use `MeshGradient` on macOS 15+ and layered radial gradients on 14. Add a slow drift with `TimelineView`, which stops under Reduce Motion and when the window is inactive or hidden. *Done when:* it renders on macOS 14 and 15+, and idle CPU stays under 2% with the window visible.
- [x] **P1.3 Text-on-scene colour roles and a contrast test** (S): add `onScenePrimary`, `onSceneSecondary` and `onSceneTertiary`. Add a unit test that computes WCAG contrast between each role and the lightest stop of every scene. *Done when:* the test fails if secondary text drops below 4.5:1.
- [x] **P1.4 Glass surfaces** (M): add a `GlassPanel` modifier that uses `glassEffect` on macOS 26+, a thin material plus a tinted fill and a gradient hairline below that, and an opaque dark fill under Reduce Transparency. It replaces `Panel`, `HoverCard` and `ReviewStyle`. *Done when:* all three variants render correctly in the Design Gallery (P1.10).
- [x] **P1.5 Type scale and counting numbers** (S): add display (≈44 pt, rounded, heavy), hero, title, headline, body and caption styles. Add `CountingText`, which counts a byte or number value up to its target and appears at its final value under Reduce Motion. *Done when:* the existing `.hero` and `.figure` styles map onto the new scale.
- [x] **P1.6 `HeroActionButton`** (L): the signature circular button, about 104 pt. States: idle (gradient fill with a soft breathing glow), hover (slightly larger, brighter), pressed (spring down), running (progress ring around it, label "Stop"), disabled. It is the default action (Return) and Esc stops it. VoiceOver reads its label and progress. *Done when:* every state works by mouse, keyboard and VoiceOver.
- [x] **P1.7 Secondary controls** (M): glass pill button, "Review Details" link button, glass segmented tab strip (for area tools), and `TriStateToggle`, search field and toggles restyled for dark glass. *Done when:* they are in the Gallery and work by keyboard.
- [x] **P1.8 Dark appearance inside scenes** (S): force the dark colour scheme inside immersive scenes so system controls, menus and `NSSearchField` match. *Done when:* no light-styled control appears on a scene.
- [x] **P1.9 Sound player** (S): 3–4 short original sounds (scan start, scan done, cleanup done, error). They follow the system UI sound setting and a toggle in Settings. *Done when:* the sounds are bundled and the toggle works.
- [x] **P1.10 Design Gallery** (M): a debug-only window that shows every component in every area scene, plus the Reduce Motion, Reduce Transparency and Increase Contrast variants. Add `#Preview`s too. *Done when:* the gallery opens from a Debug menu item in debug builds only.

**Exit criteria:** all primitives are in the Gallery in every scene and accessibility variant, the contrast test passes, no screen has changed yet.

**Status (22 Dec 2026): done.** Built with the recommended defaults for D1–D5, which are still open for confirmation. Changes from the plan:
- Ambient motion (scene drift, breathing glows, spinners) runs as Core Animation layer animations instead of a `TimelineView`, so SwiftUI never re-renders for it: about 0.2% CPU with every animation running. It holds still under Reduce Motion and pauses while the window is inactive.
- Sounds are synthesised in memory at first use (original tones) rather than bundled as files.
- The home screen (Smart Care, from Phase 4) was redesigned early on request: checkup orb, area cards, recommendations and a success screen. It uses its own layout until Phase 3's shared scan flow exists.

### Artwork track (runs alongside Phases 1–6)

- [ ] **A.1 Hero illustrations** (L): 8 original illustrations (Checkup, Cleanup, Protection, Performance, Applications, My Files, Storage Map, Success), each as 2–4 vector PDF layers in the asset catalog with "Preserve Vector Data" on.
- [ ] **A.2 Spot illustrations** (M): 6 for empty and error states (nothing found, no permission, offline, helper missing, scan failed, all clean).
- [ ] **A.3 Area icons** (M): a matching icon set for the sidebar and cards. Glyph tiles stay for tools.
- [ ] **A.4 Illustration motion** (M): an `AnimatedIllustration` view that moves the layers (float, pulse, a scanning sweep) and holds still under Reduce Motion.
- [x] **A.5 Brand alignment** (S): check that the app icon (`docs/branding/mac-housekeeper-hd.svg`) and the menu bar glyph match the new style.

---

## Phase 2: App shell and navigation

**Goal:** one continuous, immersive window with the new navigation.

- [x] **P2.1 Shell spike** (M): find out whether the system `NavigationSplitView` sidebar can sit transparently over the scene on macOS 14, 15 and 26. If it cannot, build a custom shell (a sidebar view plus a detail view in an `HStack`) that keeps keyboard focus, VoiceOver rotor and sidebar collapse. *Done when:* the decision and a working prototype are in the branch.
- [x] **P2.2 Window chrome** (S): hidden title bar, content under the traffic lights, transparent toolbar, Settings button as a glass icon. Keep the current minimum size of 960×640. *Done when:* the scene reaches every edge of the window.
- [x] **P2.3 Sidebar redesign** (M): taller rows (about 38 pt), area icons, white text, and a glass selection pill that slides between rows. Rows show live badges (for example "4.2 GB" on Cleanup, a warning dot on Protection). *Done when:* the sidebar works with arrow keys and VoiceOver.
- [ ] **P2.4 Areas and tools** (L, needs D2): replace `SidebarGroup` with `Area`. Change `AppState.selection` to area plus tool. Add the tab strip for tools. Update everything that navigates by module: Smart Care recommendations, the menu bar `open(_:)`, dropping an app on the Dock icon, the Modules menu and ⌘1–8. *Done when:* every old route still opens the right tool.
- [ ] **P2.5 Scene transitions** (S): switching areas animates the scene colours and cross-fades the illustration. Reduce Motion switches instantly. *Done when:* there is no flash of the window background between areas.
- [x] **P2.6 Sidebar status card** (S): storage ring, Full Disk Access and helper status in one glass card, replacing `SidebarStatus`. *Done when:* it matches the mockup and keeps the current VoiceOver labels.
- [ ] **P2.7 Toasts** (S): glass capsule toasts, placed above the action area. *Done when:* they no longer cover the big button.

**Exit criteria:** every module still works inside the new shell. The screens themselves can still be the old ones on top of the new scene.

**Status (22 Dec 2026): sidebar done (P2.1–P2.3, P2.6), P2.4 partly done.**
- **Shell (P2.1):** a custom shell (`MainView`), not `NavigationSplitView`. The window draws one scene behind
  everything. Immersive screens report the scene they want (`RequestedScenePreference`) instead of drawing their own,
  so there is no seam beside the sidebar. Screens not redesigned yet sit in a rounded card in the system look.
- **Window chrome (P2.2):** the unified toolbar stays, because it places the traffic lights inside the sidebar panel.
  Its background and the title are hidden; Settings is a toolbar item at the trailing edge. Content under the toolbar
  band gets no clicks, so the tool tab strip sits just below it.
- **Sidebar (P2.3, `Views/Shell/Sidebar.swift`):** built to mockup 7. ↑/↓ move between areas once it has focus; the
  focus ring only shows for keyboard focus. Figures and the attention dot come from the last checkup
  (`AreaBadges`, saved across launches), and a cleanup in an area clears that area's figure.
  **Change from the mockup:** the collapsed rail is 76 pt, not 60, so the traffic lights fit inside it. Collapse is
  the toolbar button beside the traffic lights, or View ▸ Collapse Sidebar (⌃⌘S).
- **P2.4 so far:** areas replace `SidebarGroup`, a tab strip switches tools, each area remembers its last tool, and
  the Go menu has ⌘1–8 for the areas. `AppState.selection` is still a `Module`, so every old route (recommendations,
  the menu bar, Dock drops) still works unchanged. The D3 renames are done in the app's visible text; the CLI,
  agent notifications and docs still say Smart Care, Space Lens and Cloud Cleanup.

---

## Phase 3: Shared scan flow

**Goal:** one template for every scanning tool:
**Intro → Scanning → Summary → (Review) → Working → Done.**
It replaces `ModuleIntro`, `ScanningView` and `DoneView` in `Components.swift`.

- [ ] **P3.1 `ModuleScene` layout** (L): area label, display headline, description and up to 3 feature bullets on the left; hero illustration on the right; `HeroActionButton` bottom-centre. Below about 900 pt width it stacks vertically. *Done when:* it fits from 960×640 up to full screen on a 6K display without clipping.
- [ ] **P3.2 Scanning state** (M): the same layout. The illustration animates, the button shows the progress ring and "Stop", a ticker shows the path being scanned (updated at most 10 times a second, truncated in the middle), and step chips show each stage of multi-stage scans. *Done when:* the UI stays smooth during the largest Space Lens scan.
- [ ] **P3.3 Summary state** (M, new): a big `CountingText` total ("12.4 GB"), 2–4 highlight chips for the largest categories, a "Review Details" link and the button labelled *Clean Safe Items*. *Done when:* the label states exactly what the button removes, and it removes only items preselected as safe.
- [ ] **P3.4 Working state** (S): the button's ring shows removal progress and the ticker shows what is being moved to the Trash.
- [ ] **P3.5 Done state** (M): an original success animation (a ring that fills and settles, a light sparkle burst; a static image under Reduce Motion), a headline such as "You freed 12.4 GB", an Undo pill, a "Next step" card that links to another area, and a View History link. Plays the done sound. *Done when:* Undo and every link work by keyboard.
- [ ] **P3.6 Migrate the modules** (L): System Junk, Privacy, Security Audit, Large & Old Files, Duplicates, Similar Photos, Cloud Cleanup, the Uninstaller intro, Updater and the Storage Map intro. *Done when:* no screen uses `ModuleIntro`, `ScanningView` or `DoneView`, and these are deleted.

**Exit criteria:** every scanning tool uses the template, and each one works in every accessibility variant.

---

## Phase 4: Checkup (Smart Care) showcase

**Goal:** make the first screen people see the best one in the app.

- [ ] **P4.1 Intro** (M): Checkup hero illustration, the big button, and the glance tiles (storage, last cleanup, access) as glass tiles.
- [ ] **P4.2 Scanning** (M): five area lanes (Cleanup, Protection, Performance, Applications, My Files) that light up in their own colours and turn to a checkmark as each check finishes. The big button shows the overall ring. The ticker sits below it.
- [ ] **P4.3 Results** (L): five large glass cards, one per area: area icon, the main finding in large type ("5.2 GB of junk", "No threats found", "3 login items to review"), a status glyph, a Review link and an "Include in Run" checkbox. One *Run* button cleans only the safe, included items. Recommendations follow below as a list. *Done when:* every card opens the matching tool with its results already loaded, not a fresh scan.
- [ ] **P4.4 Done** (S): a per-area result list with checkmarks, plus anything left to review.
- [ ] **P4.5 Health summary** (M, optional): a short status line or score built from the check results. Document the formula in `docs/features/05-smart-care.md`. *Done when:* the score cannot drop for findings that are harmless.

**Exit criteria:** a full Checkup (scan, review a card, run, done, undo) works by keyboard alone.

---

## Phase 5: Review screens on glass

**Goal:** make the dense data screens as polished as the hero screens without losing any information.

- [ ] **P5.1 `ReviewSplit` component** (L): a left glass pane with categories (checkbox, icon, name, total and selected size) and a right pane with items (header with title, total, sort menu, search and select all; rows with icon or thumbnail, name, path, size, safety tag and an ⓘ "Why is this here?" popover). Space opens Quick Look and ⌘A selects all. *Done when:* it scrolls 50,000 rows smoothly.
- [ ] **P5.2 Floating action bar** (M): a glass bar with the selection total and a primary pill button, replacing `ActionBar`. *Done when:* the total animates with `CountingText` and the button is disabled when nothing is selected.
- [ ] **P5.3 Row styling** (M): hover highlight, selection pill, no alternating rows, soft fade at the scroll edges, for both `List` and `Table` (Login Items).
- [ ] **P5.4 Confirmation sheet** (M): a custom glass sheet that replaces `ConfirmRemoval`: "Move 1,204 items (3.1 GB) to the Trash", a breakdown by category, an undo note, and a second confirmation for permanent deletion. Return confirms and Esc cancels. *Done when:* it keeps the current wording rules for permanent deletion.
- [ ] **P5.5 Apply to tools** (L): System Junk (category → rule → items), Privacy (browser → data type), Uninstaller (app → files), Large & Old Files (kind → files), Duplicates (group → copies with preview), Similar Photos (group → photo grid with a "best shot" badge), Cloud Cleanup, Extensions, App Permissions.
- [ ] **P5.6 Empty and error states** (S): spot illustrations (A.2) with a clear next action, replacing the plain `ContentUnavailableView`s.

**Exit criteria:** every review screen uses `ReviewSplit` or a documented variant of it.

---

## Phase 6: Tool showpieces

- [ ] **P6.1 Storage Map** (L): restyle the sunburst with glows, a glass hover tooltip, animated zoom on drill-in, breadcrumbs as glass chips and a "selected items" tray.
- [ ] **P6.2 System Monitor** (M): dashboard tiles with ring gauges and live sparklines (Swift Charts), and process lists on glass.
- [ ] **P6.3 Uninstaller** (M): switch between a grid of large app icons and a list, sort by size or last opened, multi-select tray, and a Leftovers tab.
- [ ] **P6.4 Updater** (M): update cards (icon, current → new version, source badge, release notes disclosure) and *Update All*.
- [ ] **P6.5 Security Audit** (M): an animated shield status panel, and each check as a row with a status pill.
- [ ] **P6.6 Maintenance** (S): task cards (icon, honest description, last run) and a run queue with progress per task.
- [ ] **P6.7 History** (S): a timeline plus a monthly "space freed" bar chart (Swift Charts).
- [ ] **P6.8 Settings** (S): keep the native Settings form, but use area icons and the new sound and appearance options.

---

## Phase 7: Menu bar dashboard

- [ ] **P7.1 Dark glass popover** (M): a header with the app mark and a one-line status ("Your Mac is in good shape"), then tiles: Storage (ring), Memory (pressure gauge), CPU (sparkline), Battery (charge and health), Network (live up and down), Protection (last audit).
- [ ] **P7.2 Tile detail pages** (M): clicking a tile pushes a detail page inside the popover (top processes, a quick action such as *Clean Junk*) with a back button.
- [ ] **P7.3 Status item** (S): a custom template glyph (built: `MenuBarGlyph`), with an optional live figure (CPU or free space) chosen in Settings.
- [ ] **P7.4 Alerts** (S): low disk space and high memory pressure shown as banners in the popover, and as notifications if enabled.

---

## Phase 8: Onboarding and first run

- [ ] **P8.1 Welcome scene** (M): animated app mark, tagline, and the privacy promise (no telemetry, review before removal, undo) as three glass chips.
- [ ] **P8.2 Full Disk Access guide** (M): an animated illustration of the System Settings toggle. The step advances by itself once access is detected (the app already re-checks when it becomes active).
- [ ] **P8.3 Helper step** (S): the same style, explaining what the helper can and cannot do.
- [ ] **P8.4 Finish** (S): a hero button that starts the first Checkup.
- [ ] **P8.5 What's New** (S): a one-time sheet for existing users that introduces the redesign.

---

## Phase 9: Polish, accessibility, performance and release

- [ ] **P9.1 Accessibility pass** (M): Reduce Motion, Reduce Transparency and Increase Contrast on every screen; VoiceOver labels and rotor order for the new components; full keyboard paths.
- [ ] **P9.2 Performance pass** (M): idle CPU under 2% with a scene visible, animations paused when the window is hidden, no dropped frames during scans, memory budgets from [S5](../features/README.md#s5-performance-budgets) still met.
- [ ] **P9.3 Screenshot checks** (M): a `make screenshots` target that captures key screens in every accessibility variant, compared with the Phase 0 baseline.
- [ ] **P9.4 Localization check** (S): pseudo-localize and test long languages such as German on the display type and buttons.
- [ ] **P9.5 Window sizes** (S): 960×640, 1440×900, full screen, sidebar collapsed.
- [ ] **P9.6 Documentation** (S): new README screenshots, update [S4](../features/README.md#s4-ux-conventions), and add `docs/design/guidelines.md` for contributors (how to build a screen with the design system).

---

## Order of work

```
Phase 0 ─► Phase 1 ─► Phase 2 ─► Phase 3 ─┬─► Phase 4 ─┐
              │                            └─► Phase 5 ─┼─► Phase 6 ─► Phase 7 ─► Phase 8 ─► Phase 9
              └──────────── Artwork track (A.1–A.5) ────┘
```

Suggested releases:

| Release | Contents | What users see |
|---|---|---|
| v1.1 | Phases 0–3 | New window, navigation and scan flow in every tool |
| v1.2 | Phases 4–5 | New Checkup and review screens |
| v1.3 | Phases 6–9 | Tool showpieces, menu bar, onboarding, final polish |

## Definition of done (every task)

- Matches the approved mockup and uses design-system components only (no one-off colours or radii).
- Works with Reduce Motion, Reduce Transparency and Increase Contrast, by keyboard and with VoiceOver.
- No safety rule from S1 is weakened: scan never changes anything, review before removal, Trash by default, undo.
- Builds on macOS 14, and SwiftLint strict passes.
