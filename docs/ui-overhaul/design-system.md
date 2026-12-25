# SamuraiOS design system

The rulebook every SamuraiOS app follows. The look follows the game's own UI shapes,
so SamuraiOS reads as part of Night City's interface. Decided with the user on
2026-11-30; the reasoning, candidates and history are in `element-categories.md` and the
PNGs in this folder.

## Where the shapes come from

The shapes were picked from the game's shared shape sheet
(`base\gameplay\gui\common\shapes\atlas_shapes_sync.inkatlas`, game part names below)
and redrawn as pixel art in SamuraiOS's own sheet, at the tablet screen's own pixel
size (see "Designing around 512" below; `tools\make-ui-sheet.ps1`).

- Each frame is a pair: `<piece>_bg` (the filled shape) under `<piece>_fg` (its outline).
  Both are tinted, and both stretch with fixed corners (nine-slice), so a notch keeps its
  shape at any size.
- Line and notch sizes are chosen per frame in screen pixels.

## Components

Apps never draw frames themselves. They use these pieces (`Ui.reds`, `SamuraiOSUi`).

| Component | Sheet piece (game shape) | Line / notch (px) | Use it for |
|---|---|---|---|
| **Tile** | `tile` (`item`) | 1 / 16 | anything you pick from a grid: home apps, contacts, vehicles, radio stations, and future lists of things |
| **Panel** | `panel` (`tooltip_side`) | 1 / 8 and 4 | a non-pressable container with a header: SELECTED / NOW PLAYING side panels, the Messages columns, the call portrait |
| **Button** | `button` (`cell`) | 1 / 4 | every pressable action: text buttons (MESSAGES, back), icon buttons (page arrows, scroll, radio controls) |
| **Primary button** | `primary` (`cell`) | **2 / 6** | the one main action of a screen: CALL, ANSWER, REJECT. It stands out by its bigger notch, thicker line and a dark fill in its own colour |
| **Banner** | `banner` (`notification_bracket`) | 1 / jog | a notification across the top: RETURN TO CALL, NEW MESSAGE |
| **Row** | `button` + 2 px left edge strip | 1 / 4 | one line of a list: Messages threads, reply choices. The strip shows quest (yellow); selected is the yellow outline (`RowSelected`) |
| **Chip** | `chip` (`label_frame_line`) | 1 / - | a small count or tag: unread count, ! QUEST, CH 05, CAR, LIVE, IN CALL |
| **Image well** | `button` outline, faint | 1 / 4 | an avatar or picture box inside a tile or panel |
| Text, dividers | none | - | titles, labels, status lines, empty states |

**Tile names** (`SamuraiOSUi.TileName`): centred near the bottom, starting on the top line;
only what doesn't fit overflows, between words, to a second line kept clear of the notch,
ending in "..." if still too long. The app's panel shows the full name.

## Colours and what they mean

| Colour | RGB | Means |
|---|---|---|
| **Cyan** (Accent) | 0.37, 0.96, 1.0 | pressable: button and tile outlines and their text |
| **Red** (Label) | 1.0, 0.38, 0.33 | information, not pressable: headers, tags, counts, panel outlines; REJECT |
| **Yellow** (Highlight) | 0.96, 0.90, 0.20 | quest ("!"), selected, live. Never a button's own colour: a quest CALL gets a yellow "!" before a cyan CALL |
| **Green** | 0.30, 0.86, 0.46 | ANSWER only (the one green; replaces the old Messages green) |
| Dim | cyan at 45% | secondary text, disabled outlines |
| Background | 0.02, 0.03, 0.05 | screen |
| Bar | 0.03, 0.10, 0.12 | top bar and panel fill |
| Tile fill | 0.06, 0.20, 0.23 | tile, button and row fill |
| Hover fill | 0.09, 0.36, 0.41 | hovered tile, button or row |
| Pressed fill | 0.30, 0.75, 0.82 | the press flash (text turns dark) |

## States

The same rules for every pressable component (see `states-proposal.png`):

| State | Looks like |
|---|---|
| Normal | tile fill, cyan outline |
| Hover (finger near, or cursor over) | brighter fill |
| Pressed | a short bright cyan flash with dark text; the action follows |
| **Selected** (tiles, rows) | outline in the selection colour (Settings; yellow by default: `SamuraiOSStyle.Selected()`); tiles also light the cut-off corner with the game's `equipped_accent` stripe (rows: outline only, 2026-12-01; the yellow edge strip means quest) |
| **Live** (tiles) | a yellow chip with the app's word (LIVE, IN CALL, ON ITS WAY) top left and a lit strip along the bottom edge; can animate (blink or pulse). Works together with Selected |
| **Disabled** | the whole element at 35% and **not pressable**. The only disabled look; no hidden look-alikes |
| Emphasis (Primary button) | frame scale 3x, dark fill in the button's own colour |

## Text

Font: the game's Rajdhani (`base\gameplay\gui\fonts\raj\raj.inkfontfamily`). Sizes are
design px at 2160 tall: bar text 130, body 150, tile names about 11% of the tile height,
panel header 70, buttons 90-150.

**Text size (Settings, 2026-12-02).** The player picks small / normal / large / extra large
(0.85 / 1.0 / 1.15 / 1.3). In code:
- `m.Font(design)` is already scaled; a font taken from a box (a tile's name) goes through
  `m.FontOf(size)`.
- `m.T(design)` is a length that holds text (a row, a bar, a text button, the step from one
  line to the next) and scales with the text. `m.U(design)` is everything else (gaps,
  pictures, the map, frames) and does not.
- `SamuraiOSMetrics.LineH(font)` is one line's height (1.3 x the font).
- Lists page instead of overflowing: rows per page come from the row height. Panels lay
  their text out by `LineH` from the top or bottom and give the picture whatever room is
  left; never place text at a fixed fraction of a panel's height.

## Rules for new apps

1. Build screens from the components above. Don't draw frames, brackets or borders.
2. Pick the component by what the thing *is*: something you choose from a set is a Tile,
   an action is a Button, the main action of the screen is the Primary button, a
   container is a Panel.
3. Use colours only for their meaning in the table. Yellow is never decoration.
4. Disabled means not pressable, always drawn the same way.
5. A tile's extra state for "this one is doing something now" is Live, with the app's
   own word on the chip.
6. Size every box that holds text with `T()` / `LineH`, so it works at every text size.

## Where it is used (migration, 2026-11-30)

Built in `r6\scripts\SamuraiOS\Ui.reds` (`SamuraiOSUi`); the old corner-bracket `Frame`
is gone.
- **Tiles:** home apps, contacts, stations and vehicles. Selected on contacts and
  vehicles. Live: the playing station ("LIVE", its strip blinks) and the vehicle on its
  way ("ON ITS WAY", hiding the favorite diamond). The playing station is Live only, not
  also Selected, by choice (2026-12-01): tapping a station tunes it, there is no separate
  pick.
- **Panels:** Phone SELECTED, Radio NOW PLAYING, Vehicles SELECTED, both Messages columns
  (red now; they were cyan), the call portrait (yellow = live, outline over the video)
  and the floating reply panel (red, on its see-through backing).
- **Buttons:** back, page arrows, Radio controls, Messages arrows/scroll/show-read and
  MESSAGES.
- **Primary buttons:** Phone, Vehicles and Messages CALL, plus ANSWER (green) and REJECT
  (red).
- **Banner:** the status strip.
- **Rows:** Messages threads and replies.
- **Chips:** Phone "! QUEST" / "n UNREAD" and Vehicles "ACTIVE".
- **Wells:** contact avatar boxes.
- **Disabled is one look everywhere:** page arrows at the ends, CALL, MESSAGES, the Radio
  controls while off, Messages arrows and scroll buttons, and REJECT when the call can't
  be rejected.

Not converted (still plain): the counts and tags in tile corners (bare text), the
floating panel's choice rows, and the call screen text.

## Open

- Chips may return to bare text.
- How Live animates (blink, pulse, moving level) per app.
- Outline lines render a little uneven on the tablet (thin lines). Being replaced by our
  own pixel-art sheet; see below.

## Designing around 512 (2026-11-30)

The tablet screen's picture is exactly **512 x 288 pixels**: one pixel = 7.5 x 7.5 layout
units, pixel edges on multiples of 7.5 from the screen's top-left corner, one sample at
each pixel's centre (measured with test patterns). Lines thinner than a pixel, or between
pixels, come and go. So:

- **Our own sheet** (`tools\make-ui-sheet.ps1` writes `source\ui\shapes.png` and the
  texture and atlas under `source\archive\samuraios\ui\`): the frames as pixel art,
  1 sheet pixel = 1 screen pixel. `SamuraiOSStyle.SheetPart` shows a piece at 1/7.5 size,
  zoomed 7.5x, because the engine keeps stretched-image corners at 1 sheet pixel = 1
  layout unit.
- **Lines:** 1 px everywhere, 2 px on the Primary button. **Notches** (px): Tile 16,
  Button 4, Primary 6, Panel 8 top right and 4 bottom right. Mockups:
  `pixel-home-compare.png`, `pixel-components.png` (`tools\pixelart\render-mockups.ps1`).
- **Grid:** positions and sizes on whole pixels (`SamuraiOSStyle.Snap` / `SnapDown` /
  `Pixel`).
- **Done:** every component draws from the sheet, and every screen places its frames
  with `SamuraiOSUi.Place` (whole pixels); thin lines are whole pixels (row strips 2 px,
  bar underline 1 px, arrow strokes 2 px). Confirmed even in the headset 2026-11-30.
- **Not on the grid:** the floating reply panel (a different pixel size; it keeps the
  game's tooltip_side via `PanelFilled`), the chips Phone's SELECTED panel lines up in a
  horizontal panel, and text and icons (they stay soft).
