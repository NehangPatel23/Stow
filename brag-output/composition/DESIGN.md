# DESIGN.md — Stow Brag

## Style Prompt
Cool mist macOS utility film. Graphite ink on pale slate from Stow’s Theme (“one quiet desk surface”). Crisp AppKit-inspired quick panel with brand stack (Stow + Clipboard/Snippets), selection accent bar, rounded chips. Geometric sans, restrained polished pacing. ⌘⇧C is the hero gesture.

## Colors
- Background: `#F0F1F4`
- Surface / panel: `rgba(255,255,255,0.9)`
- Preview wash: `rgba(255,255,255,0.42)`
- Text: `#1C222C`
- Text muted: `#6B7380`
- Accent: `#2E3847`
- Pin: `#B8854D`
- Highlight row: `rgba(46, 56, 71, 0.07)`

## Typography
- Display / UI: `"Plus Jakarta Sans"` (local @font-face; SF-rounded brand feel)
- Mono preview: `"JetBrains Mono", ui-monospace, monospace`

## Motion
- Entrances 0.35–0.55s (`power3.out`, `power2.out`, `expo.out`)
- Soft push slides ~0.4s; outro blur crossfade ~0.55s
- Subtle wash breathe

## What NOT to Do
- No warm cream/stone palette (retired)
- No purple SaaS gradients
- No Inter / Roboto as primary display
- No invented product claims
- No real clipboard contents or secrets on screen
