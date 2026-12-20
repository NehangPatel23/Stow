# Contributing

Stow is an on-device macOS clipboard manager. History stays on the Mac, and extra features have to be faster than scrolling a truncated menu.

## Before you start

1. Read [`docs/clipboard-features.md`](./docs/clipboard-features.md) and [`README.md`](./README.md).
2. Match existing patterns in `Sources/` and `Tests/StowTests/`.
3. Keep secrets out of history, tests, docs, and issue reports. Use obvious placeholders.

## Build and test

```bash
xcodebuild -project Stow.xcodeproj -scheme Stow -destination 'platform=macOS' -derivedDataPath build build
xcodebuild -project Stow.xcodeproj -scheme Stow -destination 'platform=macOS' -derivedDataPath build test
```

## Pull requests

- Prefer a small, shippable change.
- Add or update Core-facing tests when behavior changes.
- Check a catalog box only after the behavior works end-to-end, then update the Done count and README status.
- Do not commit `build/`, DerivedData, or launch-video render caches.

## Layout

| Path | Role |
| --- | --- |
| `Sources/Stow/` | App shell |
| `Sources/StowCore/` | Pure logic |
| `Sources/StowWidget/` | Widget sources |
| `Resources/` | Info.plists, entitlements, asset catalogs |
| `Tests/StowTests/` | XCTest |
| `docs/` | Catalog, brand, and launch media |
