# Stow — agent instructions

On-device clipboard history for macOS. Dock + menu bar, ⌘⇧C quick panel, local SQLite. No account.

## Read first

1. [`docs/clipboard-features.md`](./docs/clipboard-features.md) — product catalog and checkboxes (source of truth for what ships)
2. [`README.md`](./README.md) — status, product surface, build/run
3. Match existing patterns in `Sources/Stow/`, `Sources/StowCore/`, and `Tests/StowTests/`

## Product rule

Every extra feature must be faster than scrolling a truncated menu. History stays on this Mac. Transforms and sync run only when the user asks. Password-manager / concealed pasteboard types are never stored.

Leave out: required accounts, shared team clipboards, plugin stores, assistants that rewrite every copy, and global text expansion that fires on every keystroke (abbreviations stay opt-in per snippet).

## Stack

| Layer | Choice |
| --- | --- |
| Platform | macOS 14+ Dock and menu-bar app |
| UI | AppKit panel / status item, SwiftUI views |
| Language | Swift 6 |
| Storage | SQLite in Application Support; images beside the DB |
| Widget | `StowWidget` extension |

## Layout

- `Sources/Stow/` — app shell (panel, ingest, paste, settings, sync UI)
- `Sources/StowCore/` — pure logic (classify, search, transforms, policies, store)
- `Sources/StowWidget/` — snippets widget sources
- `Resources/App/` — app Info.plist, entitlements, Assets
- `Resources/Widget/` — widget Info.plist and entitlements
- `Tests/StowTests/` — XCTest; prefer Core-facing unit tests for new behavior
- `docs/clipboard-features.md` — feature tracker
- `docs/media/` — brand icon and launch video; composition source lives under `docs/media/launch/source/`

## How to work

- Prefer small, shippable increments. Check a catalog box only after the behavior works end-to-end.
- After checking a box, update the Done count in `docs/clipboard-features.md` and the matching Current status / badges prose in `README.md`.
- Keep secrets out of history: concealed types, secret skip, ignore patterns, skip-our-own-copies.
- Accessibility paste and abbreviation expansion need the Accessibility permission; document that when relevant.
- Do not commit `build/`, DerivedData, `.DS_Store`, or `docs/media/launch/source/composition/.hyperframes/`.
- Do not invent marketing claims or put real clipboard / user data in docs, tests fixtures, or launch media — use obvious placeholders.

## Build and test

```bash
xcodebuild -project Stow.xcodeproj -scheme Stow -destination 'platform=macOS' -derivedDataPath build build
xcodebuild -project Stow.xcodeproj -scheme Stow -destination 'platform=macOS' -derivedDataPath build test
```

## Conflict resolution

Product catalog → README product surface → existing code patterns → this file.
