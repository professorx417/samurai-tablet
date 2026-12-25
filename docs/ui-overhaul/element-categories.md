# SamuraiOS UI overhaul: element categories

Every kind of thing SamuraiOS draws, grouped so each group gets ONE look built from
the game's own shapes (`base\gameplay\gui\common\shapes\atlas_shapes_sync.inkatlas`,
see `game-frames-buttons.png` and `game-accents.png`). Inventoried from the code on
2026-11-30. Sizes are design px on the 3840 x 2160 canvas. T = border thickness, 6.

Today every frame is `SamuraiOSStyle.Frame` (Core.reds:184): a faint full outline plus
four corner brackets. There are 24 call sites. Hover and press only re-tint a child
rectangle named "bg" (Core.reds:1053, 1078), so a new frame must keep a "bg" or update
`Hover`/`Flash`.

| # | Category | Where | Size today | States today |
|---|---|---|---|---|
| 1 | **Grid tile**: a selectable item with picture/icon, name, a red tag top-right, a yellow marker top-left | Home app tiles (Core.reds:780); contacts (Phone.reds:429); radio stations (Radio.reds:282); vehicles (Vehicles.reds:291) | home ~741 sq; contacts/stations 566 sq; vehicles 726x484 | hover, pressed, selected (contact, vehicle) or live (station) = yellow overlay frame |
| 2 | **Info panel**: a non-pressable container with a header | Phone SELECTED (Phone.reds:487), Radio NOW PLAYING (Radio.reds:346), Vehicles SELECTED (Vehicles.reds:341) = red brackets on dark fill; Messages columns (Messages.reds:325) = cyan, no fill; call portrait (Call.reds:254) = yellow = live; floating reply panel (Panel.reds:312) | panels ~1200x1760; call portrait ~1536 sq | colour only |
| 3 | **Image well**: avatar or picture box inside a tile or panel | contact initials box, panel avatar box (Phone.reds:449, 527) | proportional | none |
| 4 | **Primary action button**: the main thing to do on a screen | CALL (Phone, Vehicles, Messages), ANSWER (green) / REJECT (red) (Call.reds:336) | e.g. Phone CALL ~1000x280, Font 150 | hover, pressed, disabled, quest "!" before the label |
| 5 | **Secondary button**: text button | back button (Core.reds:643), MESSAGES (Phone.reds:587), SHOW/HIDE READ, Radio - / + | back 560x190 | hover, pressed, disabled |
| 6 | **Icon button**: chevrons and icons instead of text | page prev/next (Core.reds:406), Messages arrows and scroll (Messages.reds:395), Radio << power >> (Radio.reds:418) | page 420x190; scroll 220x260; radio ~336x282 | hover, pressed, disabled; power on/off |
| 7 | **Notification banner** | status strip: RETURN TO CALL, NEW MESSAGE // NAME (Core.reds:669) | full width x 190 | hover, pressed, shown/hidden |
| 8 | **List row**: coloured left edge strip plus text, no frame today | Messages thread rows (Messages.reds:438), tablet reply rows (Messages.reds:561), floating-panel choice rows (Panel.reds:409); message lines use the same edge-strip idea (Messages.reds:628) | thread row ~w x 310; reply row ~w x 240 | hover, pressed, selected, quest (yellow), read (dimmed), possessed (red) |
| 9 | **Badge / chip**: small counts and markers, bare text today | home badge (Core.reds:834), contact unread and quest "!", "! QUEST" / "n UNREAD" row, thread unread / REPLY / time, radio "CH nn", vehicle type tag, LIVE, ACTIVE | text only | shown/hidden |
| 10 | **Plain text and dividers**: no frame needed | bar title and clock, section labels, status lines, call screen text, empty states, dividers, bar underline | - | - |

Also, the top bar (Core.reds:626) is a flat filled strip with a red underline, not a framed element.

## Decisions

- **2026-11-30: contacts, vehicles and radio stations share ONE tile shape (category 1).**
  "Selected" (the item the side panel shows) is a shared tile state. "Live/active" is
  each app's own extra flare on top: the playing station, the contact you are in a call
  with, the vehicle on its way. Today both use the same yellow overlay; they become
  two distinct looks. Home app tiles use the same shape too (decided 2026-11-30).
- **2026-11-30: tile frame = game part `item` (`item_bg` fill + `item_fg` outline) at 2x
  frame scale** (drawn at half size and scaled up, so the bottom-right cut and the line
  are twice the native size). See `tile-candidates-2x.png`.
- **2026-11-30: info panel frame = game part `tooltip_side` (`tooltip_side_bg` +
  `tooltip_side_fg`) at 3x frame scale** (left-side notch, top-right cut, small bottom
  step). See `panel-candidates-3x.png`. Panel outline colour is still today's red until
  the colour/states step.
- **2026-11-30: ALL buttons (primary, secondary, icon) = game part `cell` (`cell_bg` +
  `cell_fg`) at 2x frame scale** (small bottom-right cut, echoing the tile's cut). One
  shape for every button; primary actions (CALL, ANSWER, REJECT) stand out by emphasis
  (to be defined in the states step), not by a different shape. See
  `button-candidates-2x.png`.
- **2026-11-30, smaller categories (all 2x frame scale; see `small-categories-2x.png`):**
  - **Notification banner = `notification_bracket`** (the game's own notification piece,
    notched right end).
  - **List row = `cell` + the coloured left edge strip** (strip kept for quest/selected).
  - **Badge / chip = `label_frame_line`** (thin box). Tentative: the user may go back to
    bare text.
  - **Image well (avatar box) = `cell`**, drawn faint.

- **2026-11-30, states (see `states-proposal.png`): approved as proposed.** Primary
  emphasis = **option A** (the button's `cell` frame at 3x instead of 2x, and a dark fill
  in the button's own colour). One green: the call screen's (0.30, 0.86, 0.46).

## Chosen shapes at a glance

| Category | Game part | Frame scale |
|---|---|---|
| Tile (contacts, vehicles, stations, home apps) | `item` | 2x |
| Info panel | `tooltip_side` | 3x |
| Button (primary, secondary, icon) | `cell` | 2x |
| Notification banner | `notification_bracket` | 2x |
| List row | `cell` + left edge strip | 2x |
| Badge / chip | `label_frame_line` (tentative) | 2x |
| Image well | `cell` (faint) | 2x |
| Plain text / dividers | none | - |

## Inconsistencies to settle in the redesign

- **"Disabled" is drawn five ways today.** It should become one look per button category:
  - hidden live button + a non-pressable copy at 30% (Phone CALL / MESSAGES);
  - a non-pressable copy with no opacity change (Call REJECT when the call can't be rejected);
  - a non-pressable copy at 35% (Messages arrows, conversation CALL);
  - a live button at 35% that still takes presses (page chevrons at the ends, Radio controls, Vehicles CALL);
  - icon opacity only (Radio power).
- **Two different greens:** Call (0.30, 0.86, 0.46) and Messages (0.36, 1.0, 0.72).
- **Panels use three bracket colours:** red (Phone/Radio/Vehicles), cyan (Messages, floating panel), yellow (call portrait = live).
- **After a press flash** the button returns to normal colour even if it is still hovered.
