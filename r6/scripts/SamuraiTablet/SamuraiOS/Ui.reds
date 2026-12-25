// SamuraiOS UI components: the design system's building blocks
// (docs\ui-overhaul\design-system.md). Apps build their screens from these instead of
// drawing frames themselves.
//
// Every frame is a piece of SamuraiOS's own pixel-art sheet (tools\make-ui-sheet.ps1,
// SamuraiOSStyle.SheetPart): drawn at the tablet screen's own pixel size, 1 sheet pixel =
// 1 screen pixel. A frame is a "_bg" fill under a "_fg" outline, nine-sliced (the corners
// keep their size). On a pressable component the fill is named "bg": the shell's hover
// and press flash tint it (SamuraiOSShell.Hover / Flash). The outline is named "frame".
//
//   Tile     tile     1 px line, 16 px notch   anything picked from a grid
//   Button   button   1 px line, 4 px notch    every pressable action; Row is the same
//   Primary  primary  2 px line, 6 px notch    the screen's main action, in its own colour
//   Banner   banner   1 px line, a jog right   a notification across the top
//   Panel    panel    1 px line, cut corners   a non-pressable container
//   Chip     chip     1 px box                 a small tag or count
//   Well     button outline, faint             an avatar or picture box
//
// The screen's picture is 512 x 288 pixels (7.5 layout units each). Components round
// their own sizes to whole pixels; place them on whole pixels too (SamuraiOSStyle.Snap),
// counted from the screen's top-left corner, and every line is exact.
//
// States: TileSelected (yellow outline + stripes in the notch), TileLive (chip + lit
// strip) and SetEnabled (disabled = 35% and not pressable, the only disabled look).
//
// Same module as Core.reds, so every SamuraiOS file that imports SamuraiOS.Core.* has it.

module SamuraiOS.Core

public abstract class SamuraiOSUi extends IScriptable {

  // ---- pressable components (all start from the shell's Button: name, size, callbacks)

  public static func Tile(shell: ref<SamuraiOSShell>, parent: ref<inkCompoundWidget>, name: String,
    width: Float, height: Float) -> ref<inkCanvas> {
    let w = SamuraiOSStyle.Snap(width);
    let h = SamuraiOSStyle.Snap(height);
    let tile = shell.Button(parent, name, w, h);
    SamuraiOSUi.Dress(tile, "tile", w, h, SamuraiOSStyle.Accent());
    return tile;
  }

  public static func Button(shell: ref<SamuraiOSShell>, parent: ref<inkCompoundWidget>, name: String,
    width: Float, height: Float) -> ref<inkCanvas> {
    let w = SamuraiOSStyle.Snap(width);
    let h = SamuraiOSStyle.Snap(height);
    let button = shell.Button(parent, name, w, h);
    SamuraiOSUi.Dress(button, "button", w, h, SamuraiOSStyle.Accent());
    return button;
  }

  // One line of a list (Messages threads, replies): the button shape. The app adds the
  // coloured left edge strip (quest yellow, selected cyan).
  public static func Row(shell: ref<SamuraiOSShell>, parent: ref<inkCompoundWidget>, name: String,
    width: Float, height: Float) -> ref<inkCanvas> {
    return SamuraiOSUi.Button(shell, parent, name, width, height);
  }

  // The main action of a screen (CALL, ANSWER, REJECT): thicker line and bigger notch,
  // outlined in `color`, its fill a dark shade of that colour. That shade is the button's
  // resting fill (SetRestFill): hover brightens it and the press flash returns to it.
  public static func Primary(shell: ref<SamuraiOSShell>, parent: ref<inkCompoundWidget>, name: String,
    width: Float, height: Float, color: HDRColor) -> ref<inkCanvas> {
    let w = SamuraiOSStyle.Snap(width);
    let h = SamuraiOSStyle.Snap(height);
    let button = shell.Button(parent, name, w, h);
    SamuraiOSUi.Dress(button, "primary", w, h, color);
    SamuraiOSUi.SetRestFill(button, new HDRColor(color.Red * 0.25, color.Green * 0.25, color.Blue * 0.25, 1.0));
    return button;
  }

  // ---- the fill's resting colour
  // A pressable component's "bg" fill rests at Tile unless given another resting colour:
  // stored on an invisible marker child named "rest", which hover and the press flash read
  // (SamuraiOSShell.Hover / Flash).
  public static func SetRestFill(button: ref<inkCanvas>, rest: HDRColor) -> Void {
    let marker = button.GetWidget(n"rest");
    if !IsDefined(marker) {
      marker = new inkRectangle();
      marker.SetName(n"rest");
      marker.SetSize(0.0, 0.0);
      marker.SetVisible(false);
      marker.SetInteractive(false);
      marker.Reparent(button);
    }
    marker.SetTintColor(rest);
    let bg = button.GetWidget(n"bg");
    if IsDefined(bg) { bg.SetTintColor(rest); }
  }

  public static func RestFill(button: ref<inkCompoundWidget>) -> HDRColor {
    let marker = button.GetWidget(n"rest");
    if IsDefined(marker) { return marker.GetTintColor(); }
    return SamuraiOSStyle.Tile();
  }

  // Hovered: the resting colour brightened (Tile gives the usual TileHover).
  public static func HoverFill(button: ref<inkCompoundWidget>) -> HDRColor {
    let marker = button.GetWidget(n"rest");
    if !IsDefined(marker) { return SamuraiOSStyle.TileHover(); }
    let c = marker.GetTintColor();
    return new HDRColor(MinF(c.Red * 1.8, 1.0), MinF(c.Green * 1.8, 1.0), MinF(c.Blue * 1.8, 1.0), c.Alpha);
  }

  public static func Banner(shell: ref<SamuraiOSShell>, parent: ref<inkCompoundWidget>, name: String,
    width: Float, height: Float) -> ref<inkCanvas> {
    let w = SamuraiOSStyle.Snap(width);
    let h = SamuraiOSStyle.Snap(height);
    let banner = shell.Button(parent, name, w, h);
    SamuraiOSUi.Dress(banner, "banner", w, h, SamuraiOSStyle.Highlight());
    return banner;
  }

  // A tile's name near the bottom: up to two centred lines. Every name starts on the top
  // line (so all names line up); only what doesn't fit there overflows, between words, to
  // the line below, which ends in "..." if it is still too long (the app's panel shows the
  // full name of the selected one).
  //   The bottom line sits 8 px above the tile's bottom edge, where the 16 px notch is
  //   8 px wide: it keeps 10 px clear on each side (2 px of air).
  //   The top line sits higher than the notch: it keeps only 3 px of padding.
  // Ink can't measure text before drawing it, so room is counted in characters: 0.48 of
  // the font size each (Rajdhani's measured average is 0.45; a little more for capitals).
  // Returns the top line.
  public static func TileName(tile: ref<inkCanvas>, text: String, size: Int32, color: HDRColor,
    width: Float) -> ref<inkText> {
    let px = SamuraiOSStyle.Pixel();
    let charW = Cast<Float>(size) * 0.48;
    let bottomChars = Max(FloorF((width - 20.0 * px) / charW), 4);
    let topChars = Max(FloorF((width - 6.0 * px) / charW), 4);
    let top = text;
    let bottom = "";
    if StrLen(text) > topChars {
      // The top line takes whole words while they fit; a first word too long for it is cut.
      let words = StrSplit(text, " ");
      let n = ArraySize(words);
      top = "";
      let j = 0;
      while j < n {
        let next = StrLen(top) == 0 ? words[j] : top + " " + words[j];
        if StrLen(next) > topChars { break; }
        top = next;
        j += 1;
      }
      if StrLen(top) == 0 {
        top = StrLeft(text, topChars);
        bottom = StrMid(text, topChars);
      } else {
        while j < n {
          bottom = StrLen(bottom) == 0 ? words[j] : bottom + " " + words[j];
          j += 1;
        }
      }
      if StrLen(bottom) > bottomChars {
        bottom = StrLeft(bottom, bottomChars - 3);
        while StrLen(bottom) > 0 && Equals(StrRight(bottom, 1), " ") { bottom = StrLeft(bottom, StrLen(bottom) - 1); }
        bottom += "...";
      }
    }
    let lift = 8.0 * px;
    let high = SamuraiOSStyle.Text(tile, top, size, color);
    high.SetAnchor(inkEAnchor.BottomCenter);
    high.SetAnchorPoint(0.5, 1.0);
    high.SetMargin(inkMargin(0.0, 0.0, 0.0, lift + Cast<Float>(size) * 1.1));
    if StrLen(bottom) > 0 {
      let low = SamuraiOSStyle.Text(tile, bottom, size, color);
      low.SetAnchor(inkEAnchor.BottomCenter);
      low.SetAnchorPoint(0.5, 1.0);
      low.SetMargin(inkMargin(0.0, 0.0, 0.0, lift));
    }
    return high;
  }

  // ---- non-pressable

  // A container with the panel frame (red: information; yellow on the call portrait:
  // live). Children go inside it.
  public static func Panel(parent: ref<inkCompoundWidget>, width: Float, height: Float, color: HDRColor) -> ref<inkCanvas> {
    let w = SamuraiOSStyle.Snap(width);
    let h = SamuraiOSStyle.Snap(height);
    let panel = new inkCanvas();
    panel.SetAnchor(inkEAnchor.TopLeft);
    panel.SetSize(w, h);
    panel.Reparent(parent);
    let back = SamuraiOSStyle.SheetPart(panel, n"panel_bg", w, h, SamuraiOSStyle.Bar());
    back.SetName(n"bg");
    let frame = SamuraiOSStyle.SheetPart(panel, n"panel_fg", w, h, color);
    frame.SetName(n"frame");
    return panel;
  }

  // The floating reply panel's frame (Panel.reds), with its own see-through fill. That
  // panel is a different world screen with a different pixel size, so it keeps the game's
  // own tooltip_side shape (drawn at 1/3 and scaled 3x), not our sheet.
  public static func PanelFilled(parent: ref<inkCompoundWidget>, width: Float, height: Float, fill: HDRColor,
    color: HDRColor) -> ref<inkCanvas> {
    let panel = new inkCanvas();
    panel.SetAnchor(inkEAnchor.TopLeft);
    panel.SetSize(width, height);
    panel.Reparent(parent);
    let back = SamuraiOSStyle.GamePart(panel, n"tooltip_side_bg", width, height, 3.0, fill);
    back.SetName(n"bg");
    let frame = SamuraiOSStyle.GamePart(panel, n"tooltip_side_fg", width, height, 3.0, color);
    frame.SetName(n"frame");
    return panel;
  }

  // An avatar or picture box's frame (the image well): the button outline, faint. Fills
  // `parent` from its top-left corner.
  public static func Well(parent: ref<inkCompoundWidget>, width: Float, height: Float) -> ref<inkImage> {
    let frame = SamuraiOSStyle.SheetPart(parent, n"button_fg", SamuraiOSStyle.Snap(width), SamuraiOSStyle.Snap(height),
      new HDRColor(0.37, 0.96, 1.0, 0.35));
    frame.SetName(n"well");
    return frame;
  }

  // A chip: a short tag or count in a thin box, text and box in `color`. Sized to its
  // text; change the text with ChipText so the box follows.
  public static func Chip(parent: ref<inkCompoundWidget>, text: String, size: Int32, color: HDRColor) -> ref<inkCanvas> {
    let chip = new inkCanvas();
    chip.SetInteractive(false);
    chip.Reparent(parent);
    let frame = SamuraiOSStyle.SheetPart(chip, n"chip_fg", 6.0 * SamuraiOSStyle.Pixel(), 6.0 * SamuraiOSStyle.Pixel(), color);
    frame.SetName(n"frame");
    let label = SamuraiOSStyle.Text(chip, text, size, color);
    label.SetName(n"label");
    SamuraiOSStyle.Centre(label);
    SamuraiOSUi.ChipText(chip, text);
    return chip;
  }

  // New chip text; the box is resized to fit (an estimate from the font size: ink does
  // not report a text's width before it is drawn), in whole pixels.
  public static func ChipText(chip: ref<inkCanvas>, text: String) -> Void {
    let label = chip.GetWidget(n"label") as inkText;
    if !IsDefined(label) { return; }
    label.SetText(text);
    let f = Cast<Float>(label.GetFontSize());
    SamuraiOSUi.Resize(chip, Cast<Float>(StrLen(text)) * f * 0.55 + f * 0.9, f * 1.4);
  }

  // ---- favourites (2026-12-24): the game's own heart, the one beside a favourite in its
  // vehicle list (vehicles_manager.inkwidget, FavIcon), in the same yellow.

  private static func Heart(parent: ref<inkCompoundWidget>, part: CName, width: Float) -> ref<inkImage> {
    let heart = new inkImage();
    heart.SetName(n"heart");
    heart.SetAtlasResource(r"base\\gameplay\\gui\\fullscreen\\ripperdoc\\assets\\cw_bars_assets.inkatlas");
    heart.SetTexturePart(part);
    heart.SetFitToContent(false);
    heart.SetSize(width, SamuraiOSStyle.Snap(width * 0.80));   // the picture is 36 x 29
    heart.SetTintColor(SamuraiOSStyle.Highlight());
    heart.SetInteractive(false);
    heart.Reparent(parent);
    return heart;
  }

  // A favourite's mark in its tile's top-left corner. Hidden; the app shows it.
  public static func TileHeart(tile: ref<inkCanvas>, width: Float, height: Float) -> ref<inkImage> {
    let heart = SamuraiOSUi.Heart(tile, n"fav_heart_small", SamuraiOSStyle.Snap(MaxF(height * 0.11, 8.0 * SamuraiOSStyle.Pixel())));
    SamuraiOSUi.Place(heart, width * 0.06, height * 0.06);
    heart.SetVisible(false);
    return heart;
  }

  // The button that makes something a favourite: in the panel on the right, in the same spot
  // in every app (HeartX from the panel's left, HeartY from its top: under the header's line, the
  // user's wish 2026-12-24). `room` is the height it has there; with too little of it (the largest
  // text under a notice) it is left out: null.
  public static func HeartSize() -> Float { return 26.0 * SamuraiOSStyle.Pixel(); }
  public static func HeartY(m: ref<SamuraiOSMetrics>) -> Float {
    return SamuraiOSStyle.Snap(m.U(40.0) + SamuraiOSMetrics.LineH(m.Font(70.0)) + m.U(35.0));
  }
  public static func HeartX(panelW: Float) -> Float { return SamuraiOSStyle.SnapDown(panelW * 0.96 - SamuraiOSUi.HeartSize()); }
  // The widest a picture centred in the panel gets beside it.
  public static func HeartPictureW(panelW: Float) -> Float {
    return 2.0 * (SamuraiOSUi.HeartX(panelW) - 2.0 * SamuraiOSStyle.Pixel() - panelW / 2.0);
  }
  public static func HeartButton(shell: ref<SamuraiOSShell>, panel: ref<inkCanvas>, name: String, panelW: Float, y: Float,
    room: Float) -> ref<inkCanvas> {
    let size = SamuraiOSStyle.SnapDown(MinF(SamuraiOSUi.HeartSize(), room));
    if size < 16.0 * SamuraiOSStyle.Pixel() { return null; }
    let button = SamuraiOSUi.Button(shell, panel, name, size, size);
    SamuraiOSUi.Place(button, SamuraiOSUi.HeartX(panelW) + SamuraiOSUi.HeartSize() - size, SamuraiOSStyle.Snap(y));
    let heart = SamuraiOSUi.Heart(button, n"fav_heart", SamuraiOSStyle.Snap(size * 0.62));
    heart.SetAnchor(inkEAnchor.Centered);
    heart.SetAnchorPoint(0.5, 0.5);
    return button;
  }
  // Yellow for a favourite, faint for the rest.
  public static func SetHeart(button: ref<inkCanvas>, on: Bool) -> Void {
    if !IsDefined(button) { return; }
    let heart = button.GetWidget(n"heart");
    if IsDefined(heart) { heart.SetTintColor(on ? SamuraiOSStyle.Highlight() : SamuraiOSStyle.Dim()); }
  }

  // Live: "this one is doing something now" (the playing station, ...). A yellow chip with
  // the app's word top-left (or `centred` at the top, between a heart and a corner tag: the
  // stations, the user's wish 2026-12-24) and a lit strip (2 px) along the bottom edge. Hidden;
  // the app shows it. The strip is named "strip" (Radio and the home screen blink it).
  public static func TileLive(tile: ref<inkCanvas>, word: String, width: Float, height: Float, size: Int32,
    opt centred: Bool) -> ref<inkCanvas> {
    let px = SamuraiOSStyle.Pixel();
    let overlay = new inkCanvas();
    SamuraiOSStyle.Fill(overlay);
    overlay.SetInteractive(false);
    overlay.Reparent(tile);
    let chip = SamuraiOSUi.Chip(overlay, word, size, SamuraiOSStyle.Highlight());
    chip.SetAnchor(inkEAnchor.TopLeft);
    let chipX = centred ? (width - chip.GetWidth()) / 2.0 : width * 0.06;
    chip.SetMargin(inkMargin(SamuraiOSStyle.Snap(chipX), SamuraiOSStyle.Snap(height * 0.05), 0.0, 0.0));
    let strip = new inkRectangle();
    strip.SetName(n"strip");
    strip.SetAnchor(inkEAnchor.TopLeft);
    strip.SetSize(SamuraiOSStyle.Snap(width * 0.55), 2.0 * px);
    strip.SetMargin(inkMargin(SamuraiOSStyle.Snap(width * 0.07), SamuraiOSStyle.Snap(height) - 6.0 * px, 0.0, 0.0));
    strip.SetTintColor(SamuraiOSStyle.Highlight());
    strip.SetInteractive(false);
    strip.Reparent(overlay);
    overlay.SetVisible(false);
    return overlay;
  }

  // ---- states

  // Selected: a tile outline in the selection colour (Settings; yellow by default) over the cyan one, and stripes in the tile's cut-off
  // corner. Hidden; the app shows it on the selected tile.
  public static func TileSelected(tile: ref<inkCanvas>, width: Float, height: Float) -> ref<inkCanvas> {
    let w = SamuraiOSStyle.Snap(width);
    let h = SamuraiOSStyle.Snap(height);
    let overlay = new inkCanvas();
    SamuraiOSStyle.Fill(overlay);
    overlay.SetInteractive(false);
    overlay.Reparent(tile);
    SamuraiOSStyle.SheetPart(overlay, n"tile_fg", w, h, SamuraiOSStyle.Selected());
    SamuraiOSStyle.SheetPart(overlay, n"tile_accent", w, h, SamuraiOSStyle.Selected());
    overlay.SetVisible(false);
    return overlay;
  }

  // A selected row (the open Messages thread): the row's outline in the selection colour, as a
  // selected tile's. Shown at once; draw it only on the selected row.
  public static func RowSelected(row: ref<inkCanvas>, width: Float, height: Float) -> ref<inkImage> {
    let frame = SamuraiOSStyle.SheetPart(row, n"button_fg", SamuraiOSStyle.Snap(width), SamuraiOSStyle.Snap(height),
      SamuraiOSStyle.Selected());
    frame.SetName(n"selected");
    return frame;
  }

  // Disabled = drawn at 35% and not pressable (by touch or cursor).
  public static func SetEnabled(widget: ref<inkWidget>, enabled: Bool) -> Void {
    if !IsDefined(widget) { return; }
    widget.SetOpacity(enabled ? 1.0 : 0.35);
    widget.SetInteractive(enabled);
  }

  // Resizes a component and its frame pieces (e.g. the back button when its label
  // changes), in whole pixels.
  public static func Resize(widget: ref<inkCanvas>, width: Float, height: Float) -> Void {
    let w = SamuraiOSStyle.Snap(width);
    let h = SamuraiOSStyle.Snap(height);
    widget.SetSize(w, h);
    SamuraiOSUi.ResizePiece(widget, n"bg", w, h);
    SamuraiOSUi.ResizePiece(widget, n"frame", w, h);
  }

  // ---- placed buttons (2026-12-04: one copy each; the apps had their own)

  // A button at (x, y) showing the tablet's chevron: "left", "right", "up" or "down".
  public static func ArrowButton(shell: ref<SamuraiOSShell>, parent: ref<inkCompoundWidget>, name: String,
    direction: String, x: Float, y: Float, w: Float, h: Float) -> ref<inkCanvas> {
    let b = SamuraiOSUi.Button(shell, parent, name, w, h);
    SamuraiOSUi.Place(b, x, y);
    // Up and down are the right-pointing chevron turned.
    let right = !Equals(direction, "left");
    let chevron = SamuraiOSStyle.Chevron(b, MinF(w, h) * 0.62, 2.0 * SamuraiOSStyle.Pixel(), SamuraiOSStyle.Accent(), right, false);
    if Equals(direction, "up") { chevron.SetRotation(-90.0); }
    if Equals(direction, "down") { chevron.SetRotation(90.0); }
    return b;
  }

  // A button at (x, y) with a centred text label (named "label").
  public static func LabelButton(shell: ref<SamuraiOSShell>, parent: ref<inkCompoundWidget>, name: String,
    label: String, font: Int32, x: Float, y: Float, w: Float, h: Float) -> ref<inkCanvas> {
    let b = SamuraiOSUi.Button(shell, parent, name, w, h);
    SamuraiOSUi.Place(b, x, y);
    let t = SamuraiOSStyle.Text(b, label, font, SamuraiOSStyle.Accent());
    t.SetName(n"label");
    SamuraiOSStyle.Centre(t);
    return b;
  }

  // "@left" / "@right" / "@up" / "@down" as an arrow button, anything else as a label.
  public static func SmallButton(shell: ref<SamuraiOSShell>, parent: ref<inkCompoundWidget>, name: String,
    label: String, font: Int32, x: Float, y: Float, w: Float, h: Float) -> ref<inkCanvas> {
    if StrBeginsWith(label, "@") {
      return SamuraiOSUi.ArrowButton(shell, parent, name, StrAfterFirst(label, "@"), x, y, w, h);
    }
    return SamuraiOSUi.LabelButton(shell, parent, name, label, font, x, y, w, h);
  }

  // "CALL" in the middle of a call button, a yellow "! " before it for a quest contact: returned,
  // for the app to show or hide (a horizontal panel skips a hidden one, so CALL stays centred).
  public static func CallLabel(button: ref<inkCanvas>, font: Int32) -> ref<inkText> {
    let row = new inkHorizontalPanel();
    row.SetAnchor(inkEAnchor.Centered);
    row.SetAnchorPoint(0.5, 0.5);
    row.SetFitToContent(true);
    row.SetInteractive(false);
    row.Reparent(button);
    let bang = SamuraiOSStyle.Text(row, "! ", font, SamuraiOSStyle.Highlight());
    SamuraiOSStyle.Text(row, "CALL", font, SamuraiOSStyle.Accent());
    return bang;
  }

  // ---- helpers

  // Puts a widget's top-left corner at (x, y) in its parent, rounded to whole screen
  // pixels. With every parent on whole pixels too, its frame lands on the pixel grid.
  public static func Place(widget: ref<inkWidget>, x: Float, y: Float) -> Void {
    widget.SetAnchor(inkEAnchor.TopLeft);
    widget.SetAnchorPoint(0.0, 0.0);
    widget.SetMargin(inkMargin(SamuraiOSStyle.Snap(x), SamuraiOSStyle.Snap(y), 0.0, 0.0));
  }

  // A widget's scale on the screen: its own times those of everything that holds it ((1, 1) for none).
  public static func ScaleOf(widget: ref<inkWidget>) -> Vector2 {
    let out = new Vector2(1.0, 1.0);
    let a: wref<inkWidget> = widget;
    let n = 0;
    while IsDefined(a) && n < 32 {
      let scale = a.GetScale();
      out.X *= scale.X;
      out.Y *= scale.Y;
      a = a.GetParentWidget();
      n += 1;
    }
    return out;
  }

  // The strip down a list row's left edge: quest yellow, selected cyan, or faint.
  public static func RowEdge(row: ref<inkCanvas>, h: Float, colour: HDRColor) -> Void {
    let edge = new inkRectangle();
    edge.SetAnchor(inkEAnchor.LeftFillVerticaly);
    edge.SetSize(2.0 * SamuraiOSStyle.Pixel(), h);
    edge.SetTintColor(colour);
    edge.SetInteractive(false);
    edge.Reparent(row);
  }

  // A thin red line across, `w` wide.
  public static func Divider(parent: ref<inkCompoundWidget>, x: Float, y: Float, w: Float) -> ref<inkRectangle> {
    let line = new inkRectangle();
    line.SetSize(w, SamuraiOSStyle.Pixel());
    line.SetTintColor(SamuraiOSStyle.Label());
    line.SetOpacity(0.6);
    line.SetInteractive(false);
    line.Reparent(parent);
    SamuraiOSUi.Place(line, x, y);
    return line;
  }

  // Gives a shell Button the sheet frame `part`: its fill as "bg" (behind everything), its
  // outline as "frame".
  public static func Dress(button: ref<inkCanvas>, part: String, width: Float, height: Float, line: HDRColor) -> Void {
    let fill = SamuraiOSStyle.SheetPart(button, StringToName(part + "_bg"), width, height, SamuraiOSStyle.Tile());
    fill.SetName(n"bg");
    button.ReorderChild(fill, 0);
    let frame = SamuraiOSStyle.SheetPart(button, StringToName(part + "_fg"), width, height, line);
    frame.SetName(n"frame");
  }

  private static func ResizePiece(parent: ref<inkCanvas>, name: CName, width: Float, height: Float) -> Void {
    let piece = parent.GetWidget(name);
    if !IsDefined(piece) { return; }
    let scale = piece.GetScale();
    if scale.X <= 0.0 || scale.Y <= 0.0 { return; }
    piece.SetSize(width / scale.X, height / scale.Y);
  }
}
