# Hyperframes Composition Brief: Stow

## Objective
Create a short launch-style brag video for Stow.

## Output
- Composition directory: `docs/media/launch/source/composition/`
- Rendered video: `docs/media/launch/stow-launch.mp4`
- Format: landscape — 1920x1080
- Duration: 20 seconds

## Source Material
- Project root: repository root
- Primary files read: `README.md`, `Sources/Stow/Theme.swift`, `Sources/Stow/PanelRootView.swift`, `docs/media/brand/app-icon.png`, `docs/clipboard-features.md`
- Product name: Stow
- Tagline / strongest claim: On-device clipboard history for macOS, ready in a keystroke. / History stays on this Mac.
- Key UI or visual moment to recreate: ⌘⇧C quick panel — search + clip list + preview pane + shortcut footer; slot-style app icon
- Copy that must appear verbatim:
  - Stow
  - On-device clipboard history. Ready in a keystroke.
  - ⌘⇧C. Everything you copied.
  - Search. Preview. Paste.
  - Stays on this Mac.
- Assets: `docs/media/brand/app-icon.png`

## Creative Direction
- Tone preset: polished
- Creative direction: quiet premium Mac utility film — one shortcut, everything you copied
- Interpretation: Fewer scenes, longer holds, soft slides; confidence through restraint; SF-adjacent sans; humor only from “you needed that paste”
- Angle: macOS forgets what you copied. Stow doesn’t — and it never leaves the machine. One shortcut: ⌘⇧C.
- Hook: “You needed that paste.” → ⌘⇧C keycap flash
- Outro / punchline: App icon + Stow + On-device clipboard history. Ready in a keystroke.
- Avoid:
  - Generic SaaS language
  - Abstract filler visuals
  - Unrelated visual redesign
  - Real clipboard / user data (use fictional Meeting notes, example.com links, sample JSON, color #EDDEC2)

## Visual Identity
- Background: `#F6F3EE` warm cream with soft stone atmosphere
- Text: `#1C1917` / secondary `#736B61`
- Accent: `#544536` with soft `#EDDEC2` / pin `#B88547`
- Display font: Plus Jakarta Sans or SF-adjacent geometric sans (semibold)
- Body font: same family, regular/medium
- Visual references: Theme.swift light palette, PanelRootView chrome (icon + Stow + ⌘⇧C chip + search + list|preview + footer keys), docs/media/brand/app-icon.png

LOOK: Warm cream macOS utility film; stone/tan accents; crisp AppKit-inspired quick panel chrome; geometric sans; restrained polished pacing with soft slides.

## Storyboard
Use `docs/media/launch/source/plan.md` as the creative contract.

Scene summary:
1. You needed that paste — 3.0s — empty field + hook line + ⌘⇧C keys
2. Panel opens — 5.0s — quick panel with cascading clip rows + preview + “⌘⇧C. Everything you copied.”
3. Search and see — 4.5s — typed search filters + preview update + “Search. Preview. Paste.”
4. Paste back — 4.0s — ⌥↩ Paste into previous app + “Stays on this Mac.”
5. Outro — 3.5s — icon + Stow + tagline

## Audio
- Audio role: warm bed
- Audio arc: quiet in → steady under panel demo → soft confirm on paste → fade on logo
- Music: `happy-beats-business-moves-vol-11-by-ende-dot-app.mp3`
- Music treatment: low-moderate volume; fade under final logo (~1.5s)
- Music cue guidance: bundled preset `assets/music/cues/happy-beats-business-moves-vol-11-by-ende-dot-app.music-cues.md` (~114.84 BPM); strong cues 1.60 / 3.70 / 5.80 / 8.96 / 12.65 / 17.91
- Audio-reactive treatment: subtle — panel presence / icon glow breathe with RMS; no waveforms
- Audio-coupled moments:
  - Scene 1 — ⌘⇧C keychord
  - Scene 2 — panel whoosh + sequential row ticks (beat-grid)
  - Scene 3 — search typing ticks
  - Scene 4 — paste confirm
  - Scene 5 — optional soft logo presence
- SFX selection guidance: sparse polished UI; prefer low HF-risk from sfx-analysis for repeated ticks
- SFX analysis guidance: `/Users/nehangpatel/.cursor/skills/brag/assets/sfx/sfx-analysis.md`
- Exact SFX choice: Hyperframes should choose filenames, timestamps, density, and volume based on the implemented animation.
- Audio files: copy music and selected SFX into `docs/media/launch/source/composition/assets/`

## Hyperframes Instructions
Load hyperframes (composition contract + data-* timing, format, motion, look), hyperframes-registry, media-use (if available), and hyperframes-cli. Skip storyline/SPEC/REVIEW — brag plan + this brief replace them. `hyperframes check` is the gate. Prefer native Hyperframes conventions.

Requirements:
- Show the recreated Stow quick panel (real product UI recreation) and the real app icon.
- Keep all text readable.
- Keep duration at 20 seconds.
- Include music + sparse SFX.
- Treat music cues as optional timing hints; lock 1–3 major moments; snap sequential rows to beats when readable.
- Run `npx hyperframes check` before render.
- Keep creation and rendering local.
