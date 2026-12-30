# Field Guide 1.2 Looks Implementation Plan

**Goal:** Ship three premium looks (Heirloom, Studio, Naturalist), each set by a notebook's cover.

**Architecture:** `NotebookTheme` gains twelve cases, each mapped to a `NotebookLook`. The look reaches the workspace through the environment; `WorkspaceLayout` stays pure geometry and gains a page title and paper sheets. Covers are drawn at the size shown.

**Tech Stack:** SwiftUI, PencilKit, Swift Testing, XcodeGen. Built and tested only on CI (no Mac here).

**Spec:** `docs/superpowers/specs/2026-12-30-fieldguide-looks-design.md`

## Global Constraints

- iOS 26.0, Swift 6 strict concurrency, zero warnings. System fonts only.
- No change to `Models.swift` stored properties, page size (800 x 1100) or the CloudKit schema.
- Saved raw values of the first seven covers never change; tapes and covers are only appended.
- No control on the fold. Buttons keep 44 pt and their VoiceOver names.
- Decoration takes no touches and is not exported.

## Review Focus

- An existing notebook: same cover and paper after updating.
- A title that is empty, emoji only or very long: the cover still draws; the monogram falls back to a star.
- A short, wide window: nothing overlaps, the title moves into the header.
- Undo during the tent drawing game, where the tools are hidden: undo stays on the page.
- Dark or coloured paper: the page title stays readable on it.

## Tasks

1. **Cover layout.** `PageThumbnail` never affects layout; `NotebookCoverArt` lays out to its shape with `bottomInset`. Test: the folded cover's hosted size equals the proposed size.
2. **Looks and covers.** `Shared/NotebookLook.swift` (`NotebookLook`, `Shade`, `titlePlacement`), `NotebookTheme.look`, `newCovers`; `Gallery/SVGPath.swift`; `Gallery/LookCoverPainter.swift`. Tests: raw values, rotation through new covers, path parser, every cover renders at three shapes, contrast.
3. **Shelf.** Grid with a visible More button, delete confirmation, grouped picker; the folded cover's Notebooks button opens on the shelf.
4. **Workspace.** `WorkspaceLayout.frames(... title:titleHeight:)` returns `title`, `page`, `leftSheet`; `App/LookChrome.swift` (desk, sheets, frame, page title); header and `ToolStrip` per look. Tests: every posture and placement stays on screen, off the fold, without overlaps.
5. **Sample, 1.2, screenshots.** Swallow page, version 1.2, screenshots of every look, reviewed by eye.
