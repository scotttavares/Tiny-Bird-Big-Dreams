# Field Guide 1.2: three premium looks

Status: waiting for the owner's approval. Nothing is built.

Pictures: [covers](2026-12-30-fieldguide-looks/covers.png), [open book](2026-12-30-fieldguide-looks/open.png), [phone screens](2026-12-30-fieldguide-looks/directions.png). The first phone board shows ferns on every cover; the covers board replaces that.

## Why

The owner wants Field Guide to look better and more premium. Shown three looks (Heirloom, Studio, Naturalist), they asked for all of them, with different designs and not just leaves.

## Goals

- The folded cover, the page, the tools and the Notebooks screen each look made, not assembled from system parts.
- Twelve new covers with twelve different subjects.
- The same quality in every fold: folded, book, laptop and tent, and on iPad, in light and dark.

## Not in this release

- No new drawing tools, no purchases, no cover designer.
- No change to saved drawings, the page size (800 x 1100) or the iCloud schema.

## It would be a failure if

- An existing notebook loses its cover or its paper. (Its desk and toolbar do get the tidier Studio treatment, see below.)
- Texture makes drawing slower, or makes ink harder to read.
- A control gets harder to find than it is today.

## Approaches

1. **Each notebook has its own look, set by its cover (chosen for this design).** Picking a cover picks the desk, page edges and tools that go with it. There is one choice to make, and a shelf can mix them. It needs no new saved field.
2. One look for the whole app, in settings. Simpler, but only one look is ever seen, and a gold-stamped cover could open onto a Studio page.
3. Blend the three into one. Least work, but the owner asked for all of them.

## The looks

| | Heirloom | Studio | Naturalist |
|---|---|---|---|
| Covers | Peaks, Compass, Swallow, Monogram (the notebook's initial) | Tide, Sundown, Open Road, Blocks | Butterfly, Toadstool, Trout, Fern |
| Cover material | Woven cloth, gold stamp, rounded spine | Flat colour, thin hinge line | Paper boards, cloth spine, framed plate |
| Desk | Warm linen | Pale grey | Straw |
| Page | Stacked sheets, spine shadow, ribbon | Plain, soft shadow | Double ruled frame drawn around the page |
| Title | On the page's top margin | Large, above the page | Caption under the drawing |
| Tools | Pens standing in a wooden tray | One dark floating bar | One cream bar with a thin outline |

The seven covers people have now stay and keep today's names. They open with the Studio page and tools, but keep a cream desk.

## Decisions

- **Paper colour and pattern stay the user's.** A look never overrides them. Dots, grid and lines stay as chosen.
- **Frame, title and ribbon are decoration.** They are drawn outside the drawing data and take no touches, so drawings, tracing and page turning behave as now. The Naturalist frame sits in the page margin at low contrast, and is not exported.
- **Every tool stays reachable.** The Studio and Naturalist bars show the current tool; tapping it opens all of them with size and ink. Heirloom shows all the pens. Paper, tracing, stickers and undo keep their place in the bar or its menu. Buttons keep a 44 pt touch area and their VoiceOver names.
- **Nothing sits on the fold.** The existing hinge layout rules stay.
- **Notebooks becomes a shelf:** a two-column grid of large covers (more on iPad), with title and page count. Rename, delete and change cover stay in the press-and-hold menu, and gain a visible "more" button, because swipe actions don't work in a grid.
- **The cover picker is grouped** by Heirloom, Studio, Naturalist and Classics.
- **New notebooks** take the new covers in turn. The starter notebook uses Peaks.
- **Type:** Apple's New York serif for titles, the system font for controls. No bundled fonts. The pictures use a similar font, so letters will differ slightly.
- **Art is drawn in code**, like today's covers, so it stays sharp at every size. Texture is a small tile made once and reused, not redrawn each frame.
- **Dark mode:** desks and trays go dark. Covers keep their colours. Paper follows the user's paper setting.
- **Sample notebook:** a swallow page replaces the stick fern.

## Fix first: the broken folded cover

`CoverScreen` puts a scaled-to-fill page picture behind the cover. That appears to widen the whole stack past the screen, which pushes "Tap to open" off the edge and hides the spine. The page picture must not affect the layout. Covers will also be laid out for the shape they are shown in, instead of being cropped to it.

## Saved data

`Notebook.themeRaw` is already saved text. New covers are new values, so there is no schema change. An older version of the app that syncs a notebook with a new cover shows Wild Pines instead and does not overwrite it unless the user changes the cover there.

## Build order

1. Fix the folded cover, with a layout test.
2. Add the look type, the twelve covers and the grouped picker.
3. Build the shelf.
4. Desk, page edges, titles and tools for each look, in every fold.
5. Sample page, dark mode, then new simulator screenshots of every look for the owner to review.

Tests: each cover draws; saved values are unique and unchanged for the old seven; unknown values fall back; layout stays on screen and off the fold in every posture. Folding itself can only be checked on the owner's iPhone Duo.

## Release

Ships as 1.2, on its own branch, started from the 1.1 branch. 1.1 (PR 114) is unmerged and has screenshot-only conflicts with main.
