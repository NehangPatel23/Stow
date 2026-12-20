<p align="center">
  <img src="docs/media/brand/app-icon.png" alt="Stow" width="96" height="96" />
</p>

<h1 align="center">Stow</h1>

<p align="center">
  <strong>On-device clipboard history for macOS, ready in a keystroke.</strong>
</p>

<p align="center">
  <a href="./docs/clipboard-features.md">Feature catalog</a>
  &nbsp;·&nbsp;
  <a href="#current-status">Current status</a>
  &nbsp;·&nbsp;
  <a href="#getting-started">Getting started</a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/platform-macOS-0ea5e9?style=flat-square" alt="Platform: macOS" />
  <img src="https://img.shields.io/badge/shortcut-%E2%8C%98%E2%87%A7C-544536?style=flat-square" alt="Shortcut: ⌘⇧C" />
  <img src="https://img.shields.io/badge/history-on_this_Mac-14b8a6?style=flat-square" alt="History stays on this Mac" />
  <img src="https://img.shields.io/badge/account-not_required-6b7280?style=flat-square" alt="Account not required" />
  <img src="https://img.shields.io/badge/secrets-skipped-b45309?style=flat-square" alt="Secrets skipped" />
  <img src="https://img.shields.io/badge/Swift-6-F05138?style=flat-square" alt="Swift 6" />
</p>

<p align="center">
  <a href="./docs/media/launch/stow-launch.mp4">
    <img src="./docs/media/launch/stow-launch.gif" alt="Stow — ⌘⇧C clipboard history on this Mac" width="720" />
  </a>
</p>

---

## Overview

Stow is a Dock and menu-bar clipboard manager for macOS. The library window holds the history, ⌘⇧C opens a quick panel, the selected item is shown in full, and paste returns focus to the previous application. History is stored on the Mac, and the app runs without an account.

The core interaction follows Maccy: incremental search, pinning, pause, and exclusion of concealed pasteboard types, including copies from password managers. Stow presents that history in a panel, with a complete preview, recognition of each clip’s type, and a snippet library kept separate from history.

Every addition is held to the same standard. It must be quicker to use than scrolling a truncated menu. Transforms and synchronization run only when explicitly requested. Password-manager copies are never written to the database.

---

## Current Status

Honest snapshot against [`docs/clipboard-features.md`](./docs/clipboard-features.md).

### In the repo

- **Dock and menu-bar app** — library window, ⌘⇧C quick panel, local SQLite history, and paste back into the previous app. Password-manager and concealed pasteboard types are ignored.
- **First version** — preview, type recognition, search, duplicate folding, snippets with the same type filters, undo on the toast, secret skip, app exclusions, and a first-run splash that explains the shortcut and Accessibility. Fifteen of fifteen.
- **Match Maccy** — seven of seven, including pin, pause, ignore-next-copy, and number keys.
- **Later wave** — clip transforms, multi-paste, snippet collections, fill-in templates, a pinned panel with compact rows, storage rules, optional abbreviations, a local archive, on-device OCR, opt-in encrypted folder sync, Universal Clipboard toggle, and Shortcuts actions. Eleven of eleven.
- **Further ideas** — one-shot paste, named slots, menu of recent items, Frequent, edit-before-paste, split lines, line tools, length in the preview, do the obvious thing (open link, email, Maps, calendar), keep the page URL (paste as Markdown link), inline result (sums, currency, unit conversion), copy bursts, diff two clips, notes and snippet history, per-app and Focus defaults, selection chip, desktop widget, hide contents while presenting, Touch ID after idle, short-code expiry, ignore patterns, large-copy cap, skip-our-own-copies, and accessible panel (VoiceOver, Reduce Motion, large rows, remembered display). Twenty-four of twenty-four.
- **Tests** — history, search, classification, transforms, line split, line tools, text length, obvious actions, page URL, inline result, copy bursts, clip diff, snippet notes and previous wording, context defaults, selection chip policy, widget snapshot ordering, presentation capture detection, history access policy, short-code policy, ignore patterns, large-copy policy, row density, panel display memory, colors, secret detection, syntax highlighting, paste targets, pasteboard policy, pasteboard snapshot (one-shot restore), named slots, Frequent ranking, snippet templates, abbreviations, storage rules, local archive, image OCR, and sync crypto.

### Not in this version

The first version, later wave, and further ideas above are in the app. Sync stays off until you enable it.

---

## What's next

The first version, later wave, and further ideas are in the app. Sync stays off until you enable it and choose a folder.

| Wave | Focus |
| --- | --- |
| **Match Maccy** | Hotkey and menu-bar icon, search-as-you-type, number keys, pin, delete and clear, pause and ignore-next-copy, concealed pasteboard types |
| **First version** | Panel, preview, type recognition, filters, shortcut footer and context menu, paste-target awareness, a separate snippets list, undo on the toast, secret skip, app exclusions, source and time, duplicate folding, drag-out images and files, paused icon, first-run splash |
| **Later wave** | Clip transforms and multi-paste, snippet boards, `{{field}}` fill-in templates, keep-open pin, compact rows, storage rules, opt-in abbreviations, local archive, on-device OCR, opt-in encrypted folder sync, Universal Clipboard toggle, Shortcuts (latest clip, search, save as snippet) |
| **Further** | One-shot paste, named slots (customizable shortcuts), menu of recent items, Frequent, edit-before-paste, split lines, line tools, length in the preview, do the obvious thing, keep the page URL, inline result, copy bursts, diff two clips, notes and snippet history, per-app and Focus defaults, selection chip (off by default), desktop snippets widget (with pause), hide contents while presenting, Touch ID after idle (off by default), short-code expiry (off by default), ignore patterns, large-copy cap (on by default), skip-our-own-copies, and accessible panel are in the app |

Polish shipped on top of the catalog: refreshed first-run copy, large-copy cap on by default, `bundle:` / `url:` search, export selection, slot shortcut recording, OCR backlog in Storage, and sync bookmark refresh.

---

## Product surface

Full wording and checkboxes live in the catalog. This is the map.

| Area | Shipped | Still later |
| --- | --- | --- |
| **See it** | Preview pane, type recognition (text, rich text, code, link, email, color, image, file), characters / words / lines on text clips and snippets, inline result for sums / currency / unit conversion, drag-out thumbnails, source app and Today / Yesterday / Older | — |
| **Find it** | Type, pin, and Frequent chips on history; type and pin chips on snippets; operators like `type:image`, `from:today`, `app:Safari`, `bundle:com.apple.Safari`, `url:github`, `board:Support`, and `abbr:addr`; duplicate folding; copy bursts (same-app copies a few seconds apart collapse into one expandable session; off while searching or on Frequent); on-device OCR for text inside screenshots | — |
| **Paste it** | Return copies. Option-Return pastes. Shift-Option-Return pastes plain text. Command-Option-Return pastes once and restores the previous clipboard (a Settings toggle makes Option-Return do the same). Named slots (⌃⌥1–5) paste a saved register with the panel closed. Terminals get plain text. A secure field is copied, not typed into. Edit for Paste changes the preview only; Edit Clip updates the stored clip. Split lines turns a multi-line clip into one history row per line and leaves the original. A link, email, address, or date offers Open Link, Send Email, Open in Maps, or Add to Calendar. A browser selection kept with its page URL offers Paste as Markdown Link | — |
| **Transforms** | HTML to Markdown, pretty JSON, unwrap lines, and strip tracking parameters. Line tools: uppercase, lowercase, title case, sort lines, drop duplicates, trim whitespace, and join with commas. Each copies a new version and leaves the stored clip alone | — |
| **Multi-paste** | Several clips paste in the order they were copied, joined with a newline, a comma, or a separator you type. ⌘-click two text clips, then Diff, for a line comparison in the preview with Paste older / Paste newer before you paste either one | — |
| **Reuse it** | Snippets live apart from history. Boards group them. Optional notes show under the title. Editing a snippet keeps the previous wording so you can restore it. `{{name}}` fields open a fill-in form before paste. Marked abbreviations expand while typing | — |
| **Privacy** | App exclusions, Universal Clipboard toggle, secret skip, skip-our-own-copies (pasting from Stow does not re-ingest the same clip), titles-only while screen sharing or recording, optional Touch ID after idle, short-code expiry, ignore patterns, and large-copy cap on by default (Settings → Trust), a menu-bar icon that shows pause, Mac data protection, separate text and image expiry, storage readout with OCR backlog and trim | — |
| **Window** | Library window plus a quick panel, pin to keep it open while pasting, compact / comfortable / large rows, one undo toast, first-run splash, hideable shortcut footer. Context defaults open a board first and set plain/rich paste from the front app or Focus on/off. Optional selection chip (Settings → Window) offers plain copy and save-as-snippet without opening the panel. Desktop / Notification Center widget lists snippets (tap to copy) and can pause recording. VoiceOver names panel actions; Reduce Motion skips fades; the quick panel reopens on the display where you left it | — |
| **Carry it** | Export and import a `.stowarchive` file you choose. Export can leave clips out, export a multi-selection, and always omits secret-looking clips; import can add new items only or replace everything. Opt-in encrypted sync through a folder you choose (history and snippets separately; secrets never sync; stale folder bookmarks refresh or ask you to choose again). Shortcuts actions for latest clip, search, and save as snippet | — |

### How the window should feel

- **Open.** The menu bar opens recent clips; More clips… opens the library. ⌘⇧C toggles the quick panel. Search is focused. Nothing is selected until you choose a clip.
- **Read.** Two lines per clip: a type mark, a preview, then the source app and time. Same-app copies a few seconds apart collapse into one session you can expand and paste as a group. The preview pane shows the whole clip, including images. Text clips and snippets show characters, words, and lines under the transforms row. A sum, currency amount, or simple unit conversion also shows its result there; the stored clip stays unchanged.
- **Act.** The shortcut footer lists Paste, Plain, Once, Copy, Pin, and Delete. The right-click menu adds Edit for Paste, Edit Clip or Edit Snippet, Save as Snippet, Split lines, and Line tools. ⌘-click two text clips, then Diff, for a line comparison in the preview. A browser selection kept with its page URL offers Paste as Markdown Link. A link, email, address, or date also offers Open Link, Send Email, Open in Maps, or Add to Calendar. Rows do not show those buttons.

### Leave these out

A required account, a shared team clipboard, a plugin store, and an assistant that rewrites every copy. Global text expansion that fires for every keystroke is also a poor default; Stow only expands abbreviations you mark on a snippet.

---

## Tech stack

| Layer | What is actually here |
| --- | --- |
| Platform | macOS 14 Dock and menu-bar app |
| UI | AppKit panel and status item, SwiftUI views |
| Language | Swift 6 |
| Storage | SQLite in Application Support, images beside the database |
| Spec | [`docs/clipboard-features.md`](./docs/clipboard-features.md) |

## Repository layout

```text
Sources/Stow          App shell
Sources/StowCore      Pure logic
Sources/StowWidget    Widget sources
Resources/App         App Info.plist, entitlements, assets
Resources/Widget      Widget Info.plist and entitlements
Tests/StowTests       XCTest
docs                  Catalog, brand, and launch media
```

---

## Getting started

### Clone

```bash
git clone https://github.com/NehangPatel23/Stow.git
cd Stow
```

### Build and run

```bash
xcodebuild -project Stow.xcodeproj -scheme Stow -destination 'platform=macOS' -derivedDataPath build build
open build/Build/Products/Debug/Stow.app
```

Stow appears in the Dock and the menu bar. The default shortcut is **⌘⇧C**, which toggles the quick panel. The first launch explains that shortcut and the Accessibility permission paste needs. A click in the menu bar opens recent clips; More clips… opens the library. Nothing is selected until you choose a clip. Return copies it. Option-Return pastes it back. Shift-Option-Return pastes plain text.

```bash
xcodebuild -project Stow.xcodeproj -scheme Stow -destination 'platform=macOS' -derivedDataPath build test
```

Check a box in [`docs/clipboard-features.md`](./docs/clipboard-features.md) only after that behavior works, and update the Done counts in that catalog and the Current status section above.

---

## Known limitations

Specific, and current:

- **Paste needs Accessibility.** The clip is written to the clipboard either way. The keystroke that pastes it into the previous app needs that permission. Abbreviation expansion while typing needs it too.
- **Not notarized.** This is a local build. macOS may ask you to allow it the first time you open it.
- **Large copies are trimmed.** Text is stored up to one million characters. An image over 12 MB is kept at a reduced size. An optional large-copy cap in Settings → Trust can skip or store a reference instead.
- **Sync is off by default.** Enable it in Settings, choose a shared folder, and set the same passphrase on each Mac. History stays local until you do.
- **OCR is local and best-effort.** Text inside new image clips is indexed on the Mac in the background; older screenshots are backfilled on launch.

---

## Documentation

| Doc | Role |
| --- | --- |
| [`docs/README.md`](./docs/README.md) | Documentation index |
| [`docs/clipboard-features.md`](./docs/clipboard-features.md) | Feature spec and status tracker: Maccy behaviors, first version, later wave, further ideas |
| [`CONTRIBUTING.md`](./CONTRIBUTING.md) | Build, test, and pull-request notes |
| [`SECURITY.md`](./SECURITY.md) | How to report a vulnerability |
| [`AGENTS.md`](./AGENTS.md) | Agent instructions for the app |
| [`docs/media/launch/stow-launch.mp4`](./docs/media/launch/stow-launch.mp4) | Launch video (preview GIF above links here) |
| [`docs/media/launch/share-copy.txt`](./docs/media/launch/share-copy.txt) | Short share caption for the launch video |

---

## Author

**Nehang Patel** · University of Southern California

[GitHub](https://github.com/NehangPatel23) · [LinkedIn](https://www.linkedin.com/in/nehangpatel/)
