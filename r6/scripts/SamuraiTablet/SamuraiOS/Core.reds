// SamuraiOS core: the style, the screen metrics, the app template, and the shell
// (status bar, home screen, app screen, and the one click router every button
// goes through).
//
// BUTTON NAMES. Every SamuraiOS button is named "samuraios/<target>/<action>":
//   samuraios/home               -> back to the home screen
//   samuraios/home/open/<appId>  -> open an app
//   samuraios/<appId>/<action>   -> handed to that app's OnPress(<action>)
// Cursor clicks reach the router through Install.reds; finger touches arrive from
// SamuraiOS's CET mod (modules\os\touch.lua) through SamuraiOSShellRegistry.TouchPress.
// Same router for both.
//
// RESPONSIVE LAYOUT. Nothing is sized in fixed screen units. Every size is a
// "design size" for a screen 2160 units tall; SamuraiOSMetrics converts it to the
// actual screen by measuring the canvas when SamuraiOS is shown (and rebuilding if
// the canvas changed). The home grid works out how many tiles fit across, so a
// wide, square or portrait screen each get a sensible layout. Apps draw with
// shell.Metrics() too, so they follow the same rules.

module SamuraiOS.Core
import SamuraiOS.Log.*

// ---------------------------------------------------------------- style
public abstract class SamuraiOSStyle extends IScriptable {
  // DEBUG: pretend the screen is this size (UI units) to preview other tablet
  // shapes, e.g. new Vector2(2160.0, 2160.0) or new Vector2(1080.0, 1920.0).
  // SamuraiOS then draws in a box of that size in the middle of the real screen.
  // (0, 0) = off: use the real screen.
  public static func DebugCanvas() -> Vector2 { return new Vector2(0.0, 0.0); }

  // The screen height the design sizes are written for.
  public static func DesignHeight() -> Float { return 2160.0; }

  public static func Font() -> String { return "base\\gameplay\\gui\\fonts\\raj\\raj.inkfontfamily"; }

  public static func Background() -> HDRColor { return new HDRColor(0.02, 0.03, 0.05, 1.0); }
  public static func Bar() -> HDRColor { return new HDRColor(0.03, 0.10, 0.12, 1.0); }
  public static func Tile() -> HDRColor { return new HDRColor(0.06, 0.20, 0.23, 1.0); }
  public static func TileHover() -> HDRColor { return new HDRColor(0.09, 0.36, 0.41, 1.0); }
  public static func Accent() -> HDRColor { return new HDRColor(0.37, 0.96, 1.0, 1.0); }
  public static func Dim() -> HDRColor { return new HDRColor(0.37, 0.96, 1.0, 0.45); }
  // Cyberpunk's two-tone HUD: cyan = things you can press, red/coral = labels and
  // headers, yellow = highlights (what is live / selected). A future color setting
  // swaps these values.
  public static func Label() -> HDRColor { return new HDRColor(1.0, 0.38, 0.33, 1.0); }
  public static func BarLine() -> HDRColor { return new HDRColor(1.0, 0.38, 0.33, 0.6); }   // the thin line under the bar and the shade
  public static func Body() -> HDRColor { return new HDRColor(0.85, 0.95, 0.96, 1.0); }     // text to read: messages, mails, shards
  public static func Highlight() -> HDRColor { return new HDRColor(0.96, 0.90, 0.20, 1.0); }
  public static func Pressed() -> HDRColor { return new HDRColor(0.30, 0.75, 0.82, 1.0); }
  // The selected look's line (a selected tile or row): the player's colour from Settings,
  // the design system's yellow by default. (Quest and live keep Highlight's yellow.)
  public static func Selected() -> HDRColor { return SamuraiOSPrefs.SelectionColour(); }
  // The one green (design system): ANSWER, and V's own lines in Messages.
  public static func Green() -> HDRColor { return new HDRColor(0.30, 0.86, 0.46, 1.0); }
  public static func FaintEdge() -> HDRColor { return new HDRColor(0.37, 0.96, 1.0, 0.22); }

  public static func Text(parent: ref<inkCompoundWidget>, text: String, size: Int32, color: HDRColor) -> ref<inkText> {
    let t = new inkText();
    t.SetFontFamily(SamuraiOSStyle.Font(), n"Medium");
    t.SetFontSize(size);
    t.SetText(text);
    t.SetTintColor(color);
    t.SetInteractive(false);
    t.Reparent(parent);
    return t;
  }

  public static func Fill(widget: ref<inkWidget>) -> Void {
    widget.SetAnchor(inkEAnchor.Fill);
    widget.SetSizeRule(inkESizeRule.Stretch);
  }

  // Centered text that wraps at width and stops after lines lines with "..."
  // (the game's own wrapping and overflow handling). For left-aligned lines, a caller sets
  // both SetHorizontalAlignment and SetJustificationType to Left (Call, TV).
  // 2026-12-05 (RADIO's two-line station name): the box was not kept at its size, so it grew
  // with the text and a third line showed past it without "..." (fit to content is now off);
  // and only the block was centred, each wrapped line started at the left (the lines'
  // justification is now centred too).
  public static func WrappedText(parent: ref<inkCompoundWidget>, text: String, size: Int32, color: HDRColor,
    width: Float, lines: Int32) -> ref<inkText> {
    let t = SamuraiOSStyle.Text(parent, text, size, color);
    t.SetWrapping(true, width);
    t.SetFitToContent(false);
    t.SetSize(width, SamuraiOSMetrics.LineH(size) * Cast<Float>(lines));
    t.textOverflowPolicy = textOverflowPolicy.DotsEndLastLine;
    t.SetHorizontalAlignment(textHorizontalAlignment.Center);
    t.SetJustificationType(textJustificationType.Center);
    return t;
  }

  // Centred across what holds it, its top at y.
  public static func TopCentre(w: ref<inkWidget>, y: Float) -> Void {
    w.SetAnchor(inkEAnchor.TopCenter);
    w.SetAnchorPoint(0.5, 0.0);
    w.SetMargin(inkMargin(0.0, y, 0.0, 0.0));
  }

  // A label in the middle of what holds it, its text centred both ways.
  public static func Centre(t: ref<inkText>) -> Void {
    t.SetAnchor(inkEAnchor.Centered);
    t.SetAnchorPoint(0.5, 0.5);
    t.SetHorizontalAlignment(textHorizontalAlignment.Center);
    t.SetVerticalAlignment(textVerticalAlignment.Center);
  }

  public static func TwoDigits(value: Int32) -> String {
    if value < 10 { return "0" + ToString(value); }
    return ToString(value);
  }

  // One line of text cut to width w with "..." (no wrapping), left-aligned, one line tall.
  public static func OneLine(parent: ref<inkCompoundWidget>, text: String, font: Int32, colour: HDRColor, w: Float) -> ref<inkText> {
    let t = SamuraiOSStyle.Text(parent, text, font, colour);
    t.SetWrapping(false);
    t.SetFitToContent(false);
    t.SetSize(w, SamuraiOSMetrics.LineH(font));
    t.textOverflowPolicy = textOverflowPolicy.DotsEnd;
    t.SetHorizontalAlignment(textHorizontalAlignment.Left);
    return t;
  }

  // A thin frame just inside the edges of parent (the game's inkBorder cannot be
  // created from scripts, so four thin rectangles stand in for it).
  public static func Border(parent: ref<inkCompoundWidget>, thickness: Float, color: HDRColor) -> Void {
    SamuraiOSStyle.Edge(parent, inkEAnchor.TopFillHorizontaly, 10.0, thickness, color);
    SamuraiOSStyle.Edge(parent, inkEAnchor.BottomFillHorizontaly, 10.0, thickness, color);
    SamuraiOSStyle.Edge(parent, inkEAnchor.LeftFillVerticaly, thickness, 10.0, color);
    SamuraiOSStyle.Edge(parent, inkEAnchor.RightFillVerticaly, thickness, 10.0, color);
  }

  private static func Edge(parent: ref<inkCompoundWidget>, anchor: inkEAnchor, width: Float, height: Float, color: HDRColor) -> Void {
    let edge = new inkRectangle();
    edge.SetAnchor(anchor);
    edge.SetSize(width, height);
    edge.SetTintColor(color);
    edge.SetInteractive(false);
    edge.Reparent(parent);
  }

  // ---- drawing with thin bars (no art files needed; everything scales)

  // A bar centered at (cx, cy) inside parent, tilted by angle degrees (clockwise for
  // positive angles, as the game rotates widgets: chevrons and the power symbol rely on it).
  public static func Stroke(parent: ref<inkCompoundWidget>, cx: Float, cy: Float, length: Float, thickness: Float,
    angle: Float, color: HDRColor) -> ref<inkRectangle> {
    let bar = new inkRectangle();
    bar.SetAnchor(inkEAnchor.TopLeft);
    bar.SetAnchorPoint(0.5, 0.5);
    bar.SetSize(length, thickness);
    bar.SetMargin(inkMargin(cx, cy, 0.0, 0.0));
    bar.SetRenderTransformPivot(new Vector2(0.5, 0.5));
    bar.SetRotation(angle);
    bar.SetTintColor(color);
    bar.SetInteractive(false);
    bar.Reparent(parent);
    return bar;
  }

  // A square, non-interactive canvas of the given size, centered in parent, to
  // draw an icon in.
  public static func IconCanvas(parent: ref<inkCompoundWidget>, size: Float) -> ref<inkCanvas> {
    let icon = new inkCanvas();
    icon.SetAnchor(inkEAnchor.Centered);
    icon.SetAnchorPoint(0.5, 0.5);
    icon.SetSize(size, size);
    icon.SetInteractive(false);
    icon.Reparent(parent);
    return icon;
  }

  // A chevron ">" (pointsRight) or "<", optionally doubled (">>"), centered in a
  // size x size icon.
  public static func Chevron(parent: ref<inkCompoundWidget>, size: Float, thickness: Float, color: HDRColor,
    pointsRight: Bool, double: Bool) -> ref<inkCanvas> {
    let icon = SamuraiOSStyle.IconCanvas(parent, size);
    let arm = size * 0.42;
    let d = arm * 0.7071;          // how far one arm reaches across and down
    let angle = 45.0;
    if !pointsRight { angle = -45.0; }
    let c = size / 2.0;
    let offsets: array<Float>;
    if double {
      ArrayPush(offsets, -d * 0.55);
      ArrayPush(offsets, d * 0.55);
    } else {
      ArrayPush(offsets, 0.0);
    }
    for dx in offsets {
      SamuraiOSStyle.Stroke(icon, c + dx, c - d / 2.0, arm, thickness, angle, color);
      SamuraiOSStyle.Stroke(icon, c + dx, c + d / 2.0, arm, thickness, -angle, color);
    }
    return icon;
  }

  // An angular power symbol: an octagon ring open at the top, with a stem.
  public static func PowerIcon(parent: ref<inkCompoundWidget>, size: Float, thickness: Float, color: HDRColor) -> ref<inkCanvas> {
    let icon = SamuraiOSStyle.IconCanvas(parent, size);
    let c = size / 2.0;
    let radius = size * 0.36;
    let side = 2.0 * radius * SinF(Deg2Rad(22.5));
    let reach = radius * CosF(Deg2Rad(22.5));
    let degrees = 45.0;
    while degrees < 359.0 {            // 45..315: every side except the top one
      let rad = Deg2Rad(degrees);
      SamuraiOSStyle.Stroke(icon, c + reach * SinF(rad), c - reach * CosF(rad), side + thickness * 0.6,
        thickness, degrees, color);
      degrees += 45.0;
    }
    SamuraiOSStyle.Stroke(icon, c, c - radius * 0.55, radius * 1.05, thickness, 90.0, color);
    return icon;
  }

  // ---- the game's own frame shapes (design system: docs\ui-overhaul\design-system.md)
  // Pieces of the game's shared UI shape sheet. A frame is a part's "_bg" fill under its
  // "_fg" outline. Both stretch with fixed corners (nine-slice), and are drawn at
  // 1/scale of the size and scaled up, so the notch and the line grow with `scale`.
  public static func ShapeAtlas() -> ResRef { return r"base\\gameplay\\gui\\common\\shapes\\atlas_shapes_sync.inkatlas"; }

  // SamuraiOS's own shape sheet (tools\make-ui-sheet.ps1): the design system's frames as
  // pixel art, drawn at the tablet screen's own pixel size (1 sheet pixel = 1 screen pixel).
  public static func SheetAtlas() -> ResRef { return r"samuraios\\ui\\shapes.inkatlas"; }

  // One pixel of the tablet screen's picture, in layout units. The picture is exactly
  // 512 x 288 pixels for the 3840 x 2160 layout, its pixel edges on multiples of 7.5 from
  // the screen's top-left corner (measured 2026-11-30). Anything placed on this grid
  // renders exactly; anything between it renders unevenly. (Tablet only: the floating
  // panel's picture has a different pixel size.)
  public static func Pixel() -> Float { return 7.5; }
  // The nearest whole pixel, and the whole pixel at or below (for sizes that must fit).
  public static func Snap(v: Float) -> Float { return Cast<Float>(RoundF(v / SamuraiOSStyle.Pixel())) * SamuraiOSStyle.Pixel(); }
  public static func SnapDown(v: Float) -> Float { return Cast<Float>(FloorF(v / SamuraiOSStyle.Pixel() + 0.001)) * SamuraiOSStyle.Pixel(); }

  // A piece of our own sheet. The engine draws a stretched (nine-slice) image's fixed
  // corners at 1 sheet pixel = 1 layout unit; a screen pixel is 7.5 units, so the piece is
  // laid out at 1/7.5 of its size and shown 7.5x. Then 1 sheet pixel = 1 screen pixel
  // exactly, for every piece: line and notch sizes are whatever the sheet draws.
  public static func SheetPart(parent: ref<inkCompoundWidget>, part: CName, width: Float, height: Float,
    color: HDRColor) -> ref<inkImage> {
    return SamuraiOSStyle.AtlasPart(parent, SamuraiOSStyle.SheetAtlas(), part, width, height, SamuraiOSStyle.Pixel(), color);
  }

  public static func GamePart(parent: ref<inkCompoundWidget>, part: CName, width: Float, height: Float,
    scale: Float, color: HDRColor) -> ref<inkImage> {
    return SamuraiOSStyle.AtlasPart(parent, SamuraiOSStyle.ShapeAtlas(), part, width, height, scale, color);
  }

  public static func AtlasPart(parent: ref<inkCompoundWidget>, atlas: ResRef, part: CName, width: Float, height: Float,
    scale: Float, color: HDRColor) -> ref<inkImage> {
    let image = new inkImage();
    image.SetAtlasResource(atlas);
    image.SetTexturePart(part);
    image.SetNineSliceScale(true);
    image.SetFitToContent(false);
    image.SetAnchor(inkEAnchor.TopLeft);
    image.SetAnchorPoint(0.0, 0.0);
    image.SetSize(width / scale, height / scale);
    image.SetRenderTransformPivot(new Vector2(0.0, 0.0));
    image.SetScale(new Vector2(scale, scale));
    image.SetTintColor(color);
    image.SetInteractive(false);
    image.Reparent(parent);
    return image;
  }
  // (The old corner-bracket Frame is gone: every frame is now a design system component,
  // SamuraiOSUi in Ui.reds.)
}

// ---------------------------------------------------------------- metrics
// The size of the screen SamuraiOS is drawing on, and the conversion from design
// sizes (for a 2160-tall screen) to this screen.
//
// TEXT SIZE (Settings). Font() scales every font by the player's text size; T() is a length
// that belongs to text - a row or button that holds text, the step from one line to the
// next - and scales the same way. U() is everything else (gaps, pictures, the map, frames)
// and stays put. So a layout that sizes its text boxes with T() and lets its lists page
// (fewer rows per page) keeps every text inside its box at every size.
public class SamuraiOSMetrics extends IScriptable {
  public let width: Float;
  public let height: Float;
  public let unit: Float;        // multiply a design size by this
  public let textScale: Float;   // the player's text size (1.0 = normal)
  public let simulated: Bool;    // true when DebugCanvas() is in use

  public static func Make(width: Float, height: Float, simulated: Bool) -> ref<SamuraiOSMetrics> {
    let m = new SamuraiOSMetrics();
    m.width = width;
    m.height = height;
    m.simulated = simulated;
    m.unit = height / SamuraiOSStyle.DesignHeight();
    m.textScale = SamuraiOSPrefs.TextScale();
    return m;
  }

  public final func U(design: Float) -> Float { return design * this.unit; }
  public final func T(design: Float) -> Float { return design * this.unit * this.textScale; }
  public final func Font(design: Float) -> Int32 { return Max(RoundF(design * this.unit * this.textScale), 8); }
  // A font sized from a box (a tile's name, a badge: a share of the tile), scaled by the
  // text size like every other font.
  public final func FontOf(size: Float) -> Int32 { return Max(RoundF(size * this.textScale), 8); }
  // The height one line of text takes at this font size (the game's line spacing, about
  // 1.3 of the font size; the same factor every SamuraiOS text box uses).
  public static func LineH(font: Int32) -> Float { return Cast<Float>(font) * 1.3; }

  // Shared design sizes, so every app looks alike. The bar grows with its text (only at the
  // largest sizes: 240 holds a 130 line up to about 1.15).
  public final func BarHeight() -> Float {
    return SamuraiOSStyle.Snap(MaxF(this.U(240.0), SamuraiOSMetrics.LineH(this.BarText()) + this.U(40.0)));
  }
  public final func BarText() -> Int32 { return this.Font(130.0); }
  public final func BodyText() -> Int32 { return this.Font(150.0); }
  public final func Margin() -> Float { return this.U(160.0); }
  // How much of the screen's width the list on the left takes, in Messages, Email and the Journal
  // alike (the user's wish, 2026-12-23; until then a third in Messages, 0.36 in the others).
  public static func ListShare() -> Float { return 0.40; }
  public final func BorderThickness() -> Float { return MaxF(this.U(6.0), 2.0); }

  public final func Describe() -> String {
    let text = ToString(RoundF(this.width)) + " x " + ToString(RoundF(this.height));
    if this.simulated { text += " (simulated)"; }
    return text + ", unit " + ToString(this.unit) + ", text " + ToString(this.textScale);
  }
}

// ---------------------------------------------------------------- app template
// Every SamuraiOS app extends this. The home screen knows apps only through it.
// Apps size everything through shell.Metrics(), never in fixed screen units.
public abstract class SamuraiOSApp extends IScriptable {
  public func Id() -> String { return ""; }          // used in button names; lowercase, no '/'
  public func KeptId() -> String { return this.Id(); }   // the app to open next time the tablet comes out
  public func Title() -> String { return ""; }       // shown on the tile and the app bar
  public func Letter() -> String { return "?"; }     // tile fallback when there is no icon
  public func SetIcon(image: ref<inkImage>) -> Bool { return false; }  // true = icon set
  // The icon's atlas cell in pixels and the visible (opaque) box inside it - left, top,
  // right, bottom - measured off the texture. The home tile sizes every icon by its visible
  // box, so all icons look the same size (the VR port's menu does the same: its GLYPH table).
  // A zero cell: the icon fills its square as before.
  public func IconCell() -> Vector2 { return new Vector2(0.0, 0.0); }
  public func IconBox() -> Vector4 { return new Vector4(0.0, 0.0, 0.0, 0.0); }
  // The icon's VISUAL centre in its cell, x and y: the centre of its ink (alpha-weighted,
  // alpha > 40), measured off the texture. The home tile centres an icon on this, not on its
  // box (2026-12-16: the radio's antenna stretches its box upward, so a centred box put its body
  // low). Zero: the box's centre.
  public func IconCentre() -> Vector2 { return new Vector2(0.0, 0.0); }
  public func Build(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>) -> Void {}
  public func OnOpen(shell: ref<SamuraiOSShell>) -> Void {}
  public func OnClose() -> Void {}
  public func OnPress(action: String, shell: ref<SamuraiOSShell>) -> Void {}
  // A finger drags one of the app's scrollers (Scroll.reds): `zone` its name after the prefix,
  // `dy` how far the finger moved down in the scroller's own units. True if the list moved (a
  // glide stops when it no longer does). (2026-12-16)
  public func OnTouchScroll(zone: String, dy: Float) -> Bool { return false; }
  // One of the app's scrollers placed its blocks again, once the game had laid out its wrapped
  // text (Scroll.reds THE STACK): its length changed, so the arrows' state and any kept
  // position follow. Only scrollers the app Listen()s to. (2026-12-17)
  public func OnScrollerChanged(zone: String) -> Void {}
  // Another app opened this one at something in particular (OpenAppAt): called just before
  // Build. What `target` means is the app's own (Messages: a contact's journal hash).
  public func Target(target: String) -> Void {}

  // The bar's top-left back button while this app is open: its text, whether it
  // shows at all, and what it does. OnBack returns true when the app handled the
  // press itself; otherwise the button goes home (the default for every app).
  public func BackLabel() -> String { return "< HOME"; }
  public func ShowBack() -> Bool { return true; }
  public func OnBack(shell: ref<SamuraiOSShell>) -> Bool { return false; }

  // Called twice a second for every app, open or not, while the tablet is out, and once more
  // right after it is put away (WatchTick, since 2026-12-04). E.g. the call view watches for
  // calls and takes over the screen.
  public func Watch(shell: ref<SamuraiOSShell>) -> Void {}

  // Called every frame for the open app only, from the CET side (modules\os\companion.lua
  // -> SamuraiOSShellRegistry.FrameTick): for what must follow the game frame by frame
  // (the MAP's heading).
  public func FrameTick(shell: ref<SamuraiOSShell>) -> Void {}

  // The status strip (under the bar, on every screen): an app with something
  // going on reports a short text ("" = nothing). The shell shows the one with the
  // highest priority, except on the screen its tap leads to (StatusTarget, an app
  // id; this app by default). Read every watch tick.
  public func StatusText() -> String { return ""; }
  public func StatusPriority() -> Int32 { return 0; }
  public func StatusTarget() -> String { return this.Id(); }
  // Shown on that screen too: when the tap changes what it shows (the MAP, a crime).
  public func StatusHere() -> Bool { return false; }
  // What in that app the notice is about, passed to its Target when the strip (or the
  // shade) opens it: e.g. Messages a contact's hash, Email a mail's number.
  // "" = just open the app.
  public func StatusItem() -> String { return ""; }

  // A short red count on the app's home tile ("" = none), like a phone's icon badges.
  // Read every watch tick while the home screen shows.
  public func TileBadge() -> String { return ""; }
  // The home tile's live look (SamuraiOSUi.TileLive): RADIO while it plays (2026-12-24). Read with the badge.
  public func TileIsLive() -> Bool { return false; }

  // Grid hooks (see SamuraiOSScrollGrid, Scroll.reds). Apps that show a grid of items
  // override these three; the grid does the fitting, the frames, the scrolling and the arrows.
  public func GridCount() -> Int32 { return 0; }
  public func GridTileName(index: Int32) -> String { return ""; }   // the tile's button name
  public func GridBuildTile(tile: ref<inkCanvas>, index: Int32, width: Float, height: Float, shell: ref<SamuraiOSShell>) -> Void {}
}

// ---------------------------------------------------------------- shell
// Which SamuraiOS screen is the current one. Each time the tablet comes out the
// game builds a new computer screen, and SamuraiOS a new shell on it; the old
// shell is not always freed. Every shell takes the next generation number when it
// is created; a shell whose number is no longer the latest retires itself (closes
// its open app, stops its watch), so only one SamuraiOS acts at a time.
public class SamuraiOSShellRegistry extends ScriptableSystem {
  private let m_generation: Int32;
  private let m_shell: wref<SamuraiOSShell>;   // the latest shell (finger touch reaches it here)

  public static func Get() -> ref<SamuraiOSShellRegistry> {
    return GameInstance.GetScriptableSystemsContainer(GetGameInstance())
      .Get(n"SamuraiOS.Core.SamuraiOSShellRegistry") as SamuraiOSShellRegistry;
  }

  public final func Next() -> Int32 {
    this.m_generation += 1;
    return this.m_generation;
  }

  public final func Latest() -> Int32 { return this.m_generation; }

  public final func Track(shell: ref<SamuraiOSShell>) -> Void { this.m_shell = shell; }

  // ---- kept between tablet opens (2026-12-05). Each time the tablet comes out it gets a new
  // screen with new app objects, so what an app must remember from one time to the next (what
  // Messages and Email had already seen, and their notice) is kept here by name. This system
  // is made anew on each load, so it lasts one game session.
  private let m_keptNames: array<String>;
  private let m_keptValues: array<String>;

  // The game time (seconds, the clock messages are stamped with) when the player was attached,
  // i.e. when this load finished (2026-12-05). Messages' first look after a load counts texts
  // newer than this as new, so a text that arrives before the tablet first comes out still
  // gets the strip. (Mail has no time stamp in our data: see Email.reds CheckMail.)
  private let m_loadedAt: Float;
  private let m_loadedAtSet: Bool;

  private func OnPlayerAttach(request: ref<PlayerAttachRequest>) -> Void {
    this.m_loadedAt = Cast<Float>(GameTime.GetSeconds(GameInstance.GetTimeSystem(this.GetGameInstance()).GetGameTime()));
    this.m_loadedAtSet = true;
  }

  // -1 when not known yet.
  public final func LoadedAt() -> Float { return this.m_loadedAtSet ? this.m_loadedAt : -1.0; }

  // "" when nothing is kept under that name.
  public final func Kept(name: String) -> String {
    let i = 0;
    while i < ArraySize(this.m_keptNames) {
      if Equals(this.m_keptNames[i], name) { return this.m_keptValues[i]; }
      i += 1;
    }
    return "";
  }

  public final func Keep(name: String, value: String) -> Void {
    let i = 0;
    while i < ArraySize(this.m_keptNames) {
      if Equals(this.m_keptNames[i], name) { this.m_keptValues[i] = value; return; }
      i += 1;
    }
    ArrayPush(this.m_keptNames, name);
    ArrayPush(this.m_keptValues, value);
  }

  // Every frame, from the CET side: the open app's FrameTick.
  public final func FrameTick() -> Void {
    let shell = this.m_shell;
    if IsDefined(shell) { shell.FrameTick(); }
  }

  // ---- the grip chords' destinations (TabletButton.reds, 2026-12-03/04): left grip + d-pad
  // left goes HOME, + right to the MAP (and back to the app before it when pressed on the
  // MAP). (+ up went to the newest notification until 2026-12-17: it sets the tablet down now.) With the
  // tablet away, the CET side takes it out first and the screen it opens with goes there
  // at its first watch tick (WatchTick).
  private let m_goTo: String;        // "home" / "map" / "app:<id>" waiting for a screen; "" = none
  private let m_beforeMap: String;   // the app the MAP chord left ("" = the home screen)

  // BACK ON THE SAME SCREEN (2026-12-17 after a game menu; since 2026-12-23 every time it comes out, the
  // user: "that way you can leave it on the map page"). Every tablet taken out is a new one, and its
  // screen opened on HOME. The CET side (modules\tablet\tablet.lua) asks which app is open while the
  // tablet is out (ScreenNow) and names it as the next one comes out (StartOn); a load or a restart starts on HOME.
  // The app reopens as it opens; where in it (a thread, a mail) is not kept.
  // ScreenNow: the open app's id, "" for HOME, "-" when it can't be said now. A call counts as the
  // app under it: a call still going on takes the screen again by itself (SamuraiOSShell.WatchCall).
  public final func ScreenNow() -> String {
    let shell = this.m_shell;
    if !IsDefined(shell) || StrLen(this.m_goTo) > 0 { return "-"; }
    return shell.KeptId();
  }
  public final func StartOn(id: String) -> Void {
    // A chord's HOME or MAP, waiting for the same tablet, comes first.
    if StrLen(id) > 0 && StrLen(this.m_goTo) == 0 { this.m_goTo = "app:" + id; }
  }
  // The app a new tablet screen should open on, taken (Install.reds, as the screen is set up, in
  // the same frame as its HOME: so HOME never shows); "" for none. Applied at the first watch tick
  // instead, HOME showed for up to half a second first (the user, 2026-12-17).
  public final func TakeStartApp() -> String {
    if !StrBeginsWith(this.m_goTo, "app:") { return ""; }
    let id = StrAfterFirst(this.m_goTo, "app:");
    this.m_goTo = "";
    SamuraiOSLog.Info("back on the screen it was on: " + id);
    return id;
  }

  public final func GoTo(destination: String) -> Void {
    this.m_goTo = destination;
    let player = GetPlayer(this.GetGameInstance());
    let shell = this.m_shell;
    if IsDefined(player) && player.samuraiTabletHeld && IsDefined(shell) { this.ApplyGoTo(shell); }
  }

  public final func ApplyGoTo(shell: ref<SamuraiOSShell>) -> Void {
    if StrLen(this.m_goTo) == 0 || !shell.IsCurrentScreen() { return; }
    // Only on a screen in hand: not the last screen of a tablet already put away.
    let player = GetPlayer(this.GetGameInstance());
    if !IsDefined(player) || !player.samuraiTabletHeld { return; }
    let destination = this.m_goTo;
    this.m_goTo = "";
    if Equals(destination, "home") {
      SamuraiOSLog.Info("chord: home");
      shell.ShowHome();
      return;
    }
    if StrBeginsWith(destination, "app:") {
      let id = StrAfterFirst(destination, "app:");
      SamuraiOSLog.Info("back on the screen it was on: " + id);
      shell.OpenApp(id);
      return;
    }
    let current = shell.CurrentId();
    if Equals(current, "minimap") {
      let back = this.m_beforeMap;
      this.m_beforeMap = "";
      SamuraiOSLog.Info("chord: map again - back to " + (StrLen(back) > 0 ? back : "home"));
      if StrLen(back) > 0 { shell.OpenApp(back); } else { shell.ShowHome(); }
      return;
    }
    this.m_beforeMap = current;
    SamuraiOSLog.Info("chord: map (from " + (StrLen(current) > 0 ? current : "home") + ")");
    shell.OpenApp("minimap");
  }

  // ---- finger touch, called every frame by the CET mod's modules\os\touch.lua (VR port 0.2.6+:
  // the port's own touch code only knows the game's computer buttons, not SamuraiOS's).
  // x, y: the fingertip on the tablet screen in the screen's ink units, from the port's
  // VRWorldTouchPointer.

  // The name of the SamuraiOS button under (x, y), or "" for none.
  public final func TouchButtonAt(x: Float, y: Float) -> String {
    let shell = this.m_shell;
    if !IsDefined(shell) { return ""; }
    return shell.ButtonAt(x, y);
  }

  // Lights the named button as hovered ("" for none), and unlights the previous one.
  public final func TouchHover(name: String) -> Void {
    let shell = this.m_shell;
    if IsDefined(shell) { shell.TouchHover(name); }
  }

  // A finger press on the named button: the same router as a cursor click.
  public final func TouchPress(name: String) -> Void {
    let shell = this.m_shell;
    if IsDefined(shell) { shell.Press(name); }
  }

  // ---- touch scrolling (2026-12-16; Scroll.reds)

  // The scroller under (x, y) (its zone, e.g. "messages"), or "" for none.
  public final func TouchScrollAt(x: Float, y: Float) -> String {
    let shell = this.m_shell;
    if !IsDefined(shell) { return ""; }
    return shell.ScrollAt(x, y);
  }

  // The finger dragged the scroller `zone` by `dy` screen ink units down: true if it moved.
  public final func TouchScroll(zone: String, dy: Float) -> Bool {
    let shell = this.m_shell;
    if !IsDefined(shell) { return false; }
    return shell.TouchScroll(zone, dy);
  }

  // ---- the notification shade by swipe (SamuraiOSShell.ShadeGrab and after it)
  public final func ShadeGrab(y: Float, overList: Bool) -> Int32 {
    let shell = this.m_shell;
    return IsDefined(shell) ? shell.ShadeGrab(y, overList) : 0;
  }
  public final func ShadeSpan() -> Float {
    let shell = this.m_shell;
    return IsDefined(shell) ? shell.ShadeSpan() : 0.0;
  }
  public final func ShadeStart() -> Bool {
    let shell = this.m_shell;
    return IsDefined(shell) && shell.ShadeStart();
  }
  public final func ShadeMove(part: Float) -> Bool {
    let shell = this.m_shell;
    return IsDefined(shell) && shell.ShadeMove(part);
  }
  public final func ShadeDone(down: Bool) -> Void {
    let shell = this.m_shell;
    if IsDefined(shell) { shell.ShadeDone(down); }
  }

  // The screen's width in the ink units touch reports (to turn millimetres on the glass into
  // ink units), 0 if not known.
  public final func TouchScreenWidth() -> Float {
    let shell = this.m_shell;
    if !IsDefined(shell) { return 0.0; }
    return shell.ScreenWidth();
  }
}

// The shell's twice-a-second watch (see SamuraiOSShell.WatchTick). Holds the shell
// weakly: when the tablet screen goes away, the watch simply stops.
public class SamuraiOSShellWatch extends DelayCallback {
  public let shell: wref<SamuraiOSShell>;

  public func Call() -> Void {
    let shell = this.shell;
    if IsDefined(shell) { shell.WatchTick(); }
  }
}

// A press's action, a moment after its button flashed (see SamuraiOSShell.Press).
public class SamuraiOSNavLater extends DelayCallback {
  public let shell: wref<SamuraiOSShell>;
  public let name: String;
  public func Call() -> Void {
    let shell = this.shell;
    if IsDefined(shell) { shell.NavLater(this.name); }
  }
}

// Ends a press flash: puts the button's background back.
public class SamuraiOSFlashEnd extends DelayCallback {
  public let bg: wref<inkWidget>;
  public let rest: HDRColor;   // the button's resting fill (SamuraiOSUi.RestFill)
  public func Call() -> Void {
    let bg = this.bg;
    if IsDefined(bg) { bg.SetTintColor(this.rest); }
  }
}

// What SamuraiOSShell.FindNear has found so far.
public class SamuraiOSNearButton extends IScriptable {
  public let reach: Float;
  public let dist: Float;
  public let name: String;
  public let framed: Bool;    // the finger is inside a clipping frame
  public let blocked: Bool;   // the finger is on a greyed-out button
}

public class SamuraiOSShell extends IScriptable {
  private let m_receiver: wref<IScriptable>;   // receives native clicks (see Install.reds)
  private let m_layer: ref<inkCanvas>;         // the full-screen SamuraiOS branch
  private let m_frame: ref<inkCanvas>;         // what everything is drawn in (= layer, or the debug box)
  private let m_metrics: ref<SamuraiOSMetrics>;
  private let m_barTitle: ref<inkText>;
  private let m_barTime: ref<inkText>;
  private let m_homeButton: ref<inkCanvas>;
  private let m_home: ref<inkCanvas>;
  private let m_appScreen: ref<inkCanvas>;
  private let m_apps: array<ref<SamuraiOSApp>>;
  private let m_hidden: array<ref<SamuraiOSApp>>;   // apps without a home tile (e.g. the call view)
  private let m_current: ref<SamuraiOSApp>;
  // Touch scrolling (2026-12-16): the zone last dragged and its scale, so a drag doesn't walk
  // the widget tree every frame (TouchScroll).
  private let m_scrollZone: String;
  private let m_scrollScale: Float;
  private let m_touchedAt: Vector2;   // where the last touch began (ScrollAt)
  private let m_homeLabel: ref<inkText>;
  private let m_watching: Bool;
  private let m_watchedHeld: Bool;   // the tablet was out at the last watch tick
  private let m_generation: Int32;   // see SamuraiOSShellRegistry
  private let m_retired: Bool;
  // The status strip (see SamuraiOSApp.StatusText).
  private let m_strip: ref<inkCanvas>;
  private let m_stripLabel: ref<inkText>;
  private let m_stripTarget: String;
  private let m_stripItem: String;   // what in that app (StatusItem)
  private let m_stripOn: Bool;
  private let m_navPending: Bool;
  // The notification shade (Shade.reds, 2026-12-18), its button (the bar's clock end) and count.
  private let m_shade: ref<SamuraiOSShade>;
  private let m_shadeMoving: Bool;   // a finger pulls it, or it is on its way after one (ShadeStart)
  private let m_shadeDown: Bool;     // it has been all the way down: closing it, its notices are seen
  private let m_bar: wref<inkCanvas>;
  private let m_barIndex: Int32;     // the bar's place in the drawing order, while it is in front (RaiseBar)
  private let m_barCount: ref<inkText>;
  private let m_barLine: wref<inkRectangle>;   // the thin red line under the bar (at the shade's foot while it is down)
  // The home tiles' badges (see SamuraiOSApp.TileBadge).
  private let m_badgeLive: array<ref<inkCanvas>>;   // each home tile's live look, hidden unless its app is live
  private let m_liveTicks: Int32;
  private let m_badgeApps: array<ref<SamuraiOSApp>>;
  private let m_badgeTexts: array<ref<inkText>>;   // a press's action waits for its button's flash
  private let m_touchHover: wref<inkWidget>;       // the button a finger hovers (see TouchHover)
  private let m_prefsVersion: Int32;               // the settings this screen was drawn with (SamuraiOSPrefs.Version)

  public static func Create(receiver: ref<IScriptable>, apps: array<ref<SamuraiOSApp>>,
    hidden: array<ref<SamuraiOSApp>>) -> ref<SamuraiOSShell> {
    let shell = new SamuraiOSShell();
    shell.m_receiver = receiver;
    shell.m_apps = apps;
    shell.m_hidden = hidden;
    let registry = SamuraiOSShellRegistry.Get();
    if IsDefined(registry) { shell.m_generation = registry.Next(); registry.Track(shell); }
    shell.m_layer = new inkCanvas();
    shell.m_layer.SetName(n"samuraios");
    SamuraiOSStyle.Fill(shell.m_layer);
    shell.m_layer.SetInteractive(true);   // clicks stop here, never reach the hidden computer screen
    // The contents are built by ShowHome(), once the layer is on the screen and
    // the screen's size can be measured.
    return shell;
  }

  public final func GetLayer() -> ref<inkCanvas> { return this.m_layer; }
  // The tablet screen's own controller (its ComputerInkGameController), for apps that
  // drive the screen's other features (the TV app: Samurai's TV calls).
  public final func Receiver() -> wref<IScriptable> { return this.m_receiver; }
  public final func Metrics() -> ref<SamuraiOSMetrics> { return this.m_metrics; }

  // The size of the area an app draws in (the screen below the status bar, and
  // below the status strip while it shows).
  public final func AppArea() -> Vector2 {
    return new Vector2(this.m_metrics.width, this.m_metrics.height - this.TopInset());
  }

  // The strip's band: its height (grown to hold its text) plus a gap above and below.
  private final func StripHeight() -> Float {
    let m = this.m_metrics;
    return SamuraiOSStyle.Snap(MaxF(m.U(190.0), SamuraiOSMetrics.LineH(m.Font(110.0)) + m.U(30.0)));
  }
  private final func StripGap() -> Float { return this.m_metrics.U(30.0); }

  // Where the home grid and the app screen start.
  private final func TopInset() -> Float {
    let top = this.m_metrics.BarHeight();
    if this.m_stripOn { top += this.StripHeight() + 2.0 * this.StripGap(); }
    return SamuraiOSStyle.Snap(top);   // on the screen's pixel grid, so the home grid can be
  }

  // ---- measuring and (re)building

  // The canvas to lay out for: the debug size if set, else the screen we are on.
  private final func Measure() -> ref<SamuraiOSMetrics> {
    let debug = SamuraiOSStyle.DebugCanvas();
    if debug.X > 0.0 && debug.Y > 0.0 {
      return SamuraiOSMetrics.Make(debug.X, debug.Y, true);
    }
    let size: Vector2;
    let parent = this.m_layer.GetParentWidget();
    if IsDefined(parent) { size = parent.GetSize(); }
    if size.X < 100.0 || size.Y < 100.0 {
      SamuraiOSLog.Warn("screen size not available yet (" + ToString(size.X) + " x " + ToString(size.Y) + "); assuming 3840 x 2160");
      size = new Vector2(3840.0, 2160.0);
    }
    return SamuraiOSMetrics.Make(size.X, size.Y, false);
  }

  // Rebuild everything if the canvas is new or has changed size, or the settings changed.
  private final func EnsureLayout() -> Void {
    let m = this.Measure();
    if IsDefined(this.m_metrics) && this.m_metrics.width == m.width && this.m_metrics.height == m.height
      && this.m_prefsVersion == SamuraiOSPrefs.Version() {
      return;
    }
    this.m_metrics = m;
    this.m_prefsVersion = SamuraiOSPrefs.Version();
    this.Build();
  }

  // The settings changed (the Settings app, or the saved ones arriving after this screen was
  // drawn): everything is drawn again with them, and the open app reopened where it was.
  public final func ApplyPrefs() -> Void {
    if this.m_prefsVersion == SamuraiOSPrefs.Version() || !IsDefined(this.m_metrics) { return; }
    let open = this.CurrentId();
    let app = this.m_current;
    if IsDefined(app) { app.OnClose(); }
    this.m_current = null;
    this.EnsureLayout();
    if StrLen(open) > 0 { this.OpenApp(open); } else { this.ShowHome(); }
    SamuraiOSLog.Info("settings: the screen was drawn again with them (" + this.m_metrics.Describe() + ")");
  }

  private final func Build() -> Void {
    let m = this.m_metrics;
    this.m_layer.RemoveAllChildren();
    this.m_shadeMoving = false;   // a shade on its way is gone with the rest
    this.m_shadeDown = false;

    let background = new inkRectangle();
    SamuraiOSStyle.Fill(background);
    background.SetTintColor(SamuraiOSStyle.Background());
    background.SetInteractive(true);
    background.Reparent(this.m_layer);

    // Everything else goes in the frame: the whole layer, or a centered box of the
    // simulated size when previewing another screen shape.
    this.m_frame = new inkCanvas();
    if m.simulated {
      this.m_frame.SetAnchor(inkEAnchor.Centered);
      this.m_frame.SetAnchorPoint(0.5, 0.5);
      this.m_frame.SetSize(m.width, m.height);
      SamuraiOSStyle.Border(this.m_frame, MaxF(m.BorderThickness(), 4.0), SamuraiOSStyle.Dim());
    } else {
      SamuraiOSStyle.Fill(this.m_frame);
    }
    this.m_frame.Reparent(this.m_layer);

    this.m_stripOn = false;   // new widgets: the strip starts hidden
    this.BuildBar(m);
    this.BuildStrip(m);
    this.BuildHome(m);

    this.m_appScreen = new inkCanvas();
    SamuraiOSStyle.Fill(this.m_appScreen);
    this.m_appScreen.SetMargin(inkMargin(0.0, m.BarHeight(), 0.0, 0.0));
    this.m_appScreen.Reparent(this.m_frame);

    SamuraiOSLog.Info("layout: canvas " + m.Describe());
  }

  private final func BuildBar(m: ref<SamuraiOSMetrics>) -> Void {
    let bar = new inkCanvas();
    bar.SetAnchor(inkEAnchor.TopFillHorizontaly);
    bar.SetSize(100.0, m.BarHeight());
    bar.Reparent(this.m_frame);
    this.m_bar = bar;
    let barBg = new inkRectangle();
    SamuraiOSStyle.Fill(barBg);
    barBg.SetTintColor(SamuraiOSStyle.Bar());
    barBg.Reparent(bar);
    // A thin red line under the bar.
    let underline = new inkRectangle();
    underline.SetAnchor(inkEAnchor.BottomFillHorizontaly);
    underline.SetSize(10.0, SamuraiOSStyle.Pixel());   // 1 screen pixel
    underline.SetTintColor(SamuraiOSStyle.BarLine());
    underline.SetInteractive(false);
    underline.Reparent(bar);
    this.m_barLine = underline;

    let homeW = m.U(560.0);
    // Easier to hit since 2026-12-15 through a strip below it (HitName). Taller clipped it at the
    // top of the screen (the bar less 20, tried 2026-12-15).
    let homeH = m.BarHeight() - m.U(50.0);
    this.m_homeButton = SamuraiOSUi.Button(this, bar, "samuraios/home", homeW, homeH);
    // Centred in the bar's height, on whole pixels.
    SamuraiOSUi.Place(this.m_homeButton, m.U(40.0), (m.BarHeight() - this.m_homeButton.GetHeight()) / 2.0);
    this.m_homeLabel = SamuraiOSStyle.Text(this.m_homeButton, "< HOME", m.BarText(), SamuraiOSStyle.Accent());
    SamuraiOSStyle.Centre(this.m_homeLabel);

    // Labels and headers in the HUD's red; things you press stay cyan.
    this.m_barTitle = SamuraiOSStyle.Text(bar, "SAMURAI-OS", m.BarText(), SamuraiOSStyle.Label());
    this.m_barTitle.SetAnchor(inkEAnchor.Centered);
    this.m_barTitle.SetAnchorPoint(0.5, 0.5);

    // The bar's right end, the clock, is the NOTIFICATION SHADE's button (Shade.reds, 2026-12-18):
    // as tall as HOME, the time on its right and, while there are notifications, their count.
    let shadeW = m.U(760.0);
    let shadeButton = SamuraiOSUi.Button(this, bar, "samuraios/shade", shadeW, homeH);
    SamuraiOSUi.Place(shadeButton, m.width - m.U(40.0) - shadeW, (m.BarHeight() - shadeButton.GetHeight()) / 2.0);
    this.m_barTime = SamuraiOSStyle.Text(shadeButton, "--:--", m.BarText(), SamuraiOSStyle.Label());
    this.m_barTime.SetAnchor(inkEAnchor.CenterRight);
    this.m_barTime.SetAnchorPoint(1.0, 0.5);
    this.m_barTime.SetMargin(inkMargin(0.0, 0.0, m.U(30.0), 0.0));
    this.m_barCount = SamuraiOSStyle.Text(shadeButton, "", m.BarText(), SamuraiOSStyle.Highlight());
    this.m_barCount.SetAnchor(inkEAnchor.CenterLeft);
    this.m_barCount.SetAnchorPoint(0.0, 0.5);
    this.m_barCount.SetMargin(inkMargin(m.U(40.0), 0.0, 0.0, 0.0));
    this.RefreshShadeCount();
  }

  // ---- the notification shade (Shade.reds)

  public final func ShadeOpen() -> Bool { return IsDefined(this.m_shade) && this.m_shade.IsOpen(); }

  // The bar's count: "• n" while there are notifications, nothing when there are none.
  private final func RefreshShadeCount() -> Void {
    if !IsDefined(this.m_barCount) { return; }
    let notices = SamuraiOSNotices.Get();
    let n = IsDefined(notices) ? notices.Count() : 0;
    this.m_barCount.SetText(n > 0 ? "• " + ToString(Min(n, 99)) : "");
  }

  // Down over the screen, or back up.
  public final func ToggleShade() -> Void {
    if this.ShadeOpen() { this.CloseShade(true); return; }
    this.OpenShade(1.0);
    this.ShowUnderShade(false);
    SamuraiOSLog.Info("shade: down (" + ToString(this.m_shade.Rows()) + " notice(s))");
  }

  private final func OpenShade(part: Float) -> Void {
    if !IsDefined(this.m_shade) { this.m_shade = new SamuraiOSShade(); }
    this.EnsureLayout();
    // The shade is the bar pulled down: the bar's red line moves to its foot (the user's note, 2026-12-18).
    if IsDefined(this.m_barLine) { this.m_barLine.SetVisible(false); }
    this.m_shade.Open(this, this.m_frame, this.m_metrics, part);
  }

  // The screen under the shade. All the way down it is hidden: a touch can't reach the app behind
  // it (HitName skips hidden widgets), and the status strip waits (UpdateStrip).
  private final func ShowUnderShade(show: Bool) -> Void {
    if !show { this.m_shadeDown = true; }
    this.m_appScreen.SetVisible(show && IsDefined(this.m_current));
    this.m_home.SetVisible(show && !IsDefined(this.m_current));
    this.m_strip.SetVisible(show && this.m_stripOn);
  }

  // ---- the shade by swipe (2026-12-23), from modules\os\touch.lua through the registry.

  // What a touch that begins at screen ink unit y could do to the shade: 1 pull it down (it began on
  // the bar), -1 push it up (at the shade's bottom edge), 0 nothing. overList: it began over a list.
  public final func ShadeGrab(y: Float, overList: Bool) -> Int32 {
    let m = this.m_metrics;
    if this.m_retired || this.m_shadeMoving || !IsDefined(m) || !IsDefined(this.m_frame) { return 0; }
    let scale = this.ScreenWidth() / m.width;
    if scale <= 0.0001 { return 0; }
    let at = WidgetUtils.LocalToGlobal(this.m_frame);
    let below = (y - at.Y) / scale;
    if this.ShadeOpen() { return below >= m.height - m.U(overList ? 160.0 : 240.0) ? -1 : 0; }
    return below < m.BarHeight() * (overList ? 1.0 : 1.3) ? 1 : 0;
  }

  // How far the shade travels, in screen ink units.
  public final func ShadeSpan() -> Float {
    let m = this.m_metrics;
    return IsDefined(m) ? (m.height - m.BarHeight()) * this.ScreenWidth() / m.width : 0.0;
  }

  // The finger has it. The bar is drawn in front, so the shade comes out from behind it.
  public final func ShadeStart() -> Bool {
    if this.m_retired || this.m_shadeMoving || !IsDefined(this.m_metrics) { return false; }
    if !this.ShadeOpen() { this.OpenShade(0.0); }
    this.m_shadeMoving = true;
    this.ShowUnderShade(true);
    this.RaiseBar(true);
    return true;
  }

  // false: it isn't moving any more (an app or a call opened meanwhile, which closes it).
  public final func ShadeMove(part: Float) -> Bool {
    if !this.m_shadeMoving || !this.ShadeOpen() { return false; }
    this.m_shade.SetPart(part);
    return true;
  }

  public final func ShadeDone(down: Bool) -> Void {
    if !this.m_shadeMoving { return; }
    if !down || !this.ShadeOpen() { this.CloseShade(true); return; }
    this.m_shadeMoving = false;
    this.m_shade.SetPart(1.0);
    this.RaiseBar(false);
    this.ShowUnderShade(false);
    SamuraiOSLog.Info("shade: down by swipe (" + ToString(this.m_shade.Rows()) + " notice(s))");
  }

  private final func RaiseBar(up: Bool) -> Void {
    let bar = this.m_bar;
    let frame = this.m_frame;
    if !IsDefined(bar) || !IsDefined(frame) { return; }
    if !up { frame.ReorderChild(bar, this.m_barIndex); return; }
    let i = 0;
    while i < frame.GetNumChildren() {
      if frame.GetWidgetByIndex(i) == bar { this.m_barIndex = i; }
      i += 1;
    }
    frame.ReorderChild(bar, frame.GetNumChildren() - 1);
  }

  // rebuild: the app on screen is rebuilt if the status strip came or went meanwhile (CLEAR ALL
  // took its text away), so it fits the space under the bar again; not when an app or HOME is
  // opened next anyway.
  public final func CloseShade(opt rebuild: Bool) -> Void {
    if this.m_shadeMoving { this.m_shadeMoving = false; this.RaiseBar(false); }
    if !this.ShadeOpen() { return; }
    this.m_shade.Close();
    // Before the strip below is worked out. A shade let go of on its way down hasn't been read.
    if this.m_shadeDown {
      this.m_shadeDown = false;
      let notices = SamuraiOSNotices.Get();
      if IsDefined(notices) { notices.SeenAll(); }
    }
    if IsDefined(this.m_barLine) { this.m_barLine.SetVisible(true); }
    this.ShowUnderShade(true);   // back as it was: the app's screen, or home
    this.UpdateStrip(rebuild);
    SamuraiOSLog.Info("shade: up");
  }

  // The notices changed (CLEAR ALL, a watch tick): the shade drawn again, and the count.
  public final func RefreshShade() -> Void {
    if this.ShadeOpen() { this.m_shade.Refresh(this, this.m_frame, this.m_metrics); }
    this.RefreshShadeCount();
  }

  // The status strip: one tap target across the screen under the bar, shown only
  // while an app reports a status (see UpdateStrip).
  private final func BuildStrip(m: ref<SamuraiOSMetrics>) -> Void {
    let side = m.U(80.0);
    let w = m.width - 2.0 * side;
    let h = this.StripHeight();
    this.m_strip = SamuraiOSUi.Banner(this, this.m_frame, "samuraios/strip", w, h);
    SamuraiOSUi.Place(this.m_strip, side, m.BarHeight() + this.StripGap());
    this.m_stripLabel = SamuraiOSStyle.Text(this.m_strip, "", m.Font(110.0), SamuraiOSStyle.Highlight());
    SamuraiOSStyle.Centre(this.m_stripLabel);
    this.m_strip.SetVisible(false);
    this.m_stripTarget = "";
  }

  // The highest-priority status (its text, the app it opens and what in it), leaving out
  // the one that leads to this screen (unless its app says otherwise: StatusHere).
  private final func PickStatus(out text: String, out target: String, out item: String) -> Bool {
    let all: array<ref<SamuraiOSApp>>;
    for app in this.m_apps { ArrayPush(all, app); }
    for app in this.m_hidden { ArrayPush(all, app); }
    let here = this.CurrentId();
    let found = false;
    let best = 0;
    for app in all {
      let t = app.StatusText();
      let goes = app.StatusTarget();
      if StrLen(t) > 0 && (app.StatusHere() || !Equals(goes, here)) && (!found || app.StatusPriority() > best) {
        found = true;
        best = app.StatusPriority();
        text = t;
        target = goes;
        item = app.StatusItem();
      }
    }
    return found;
  }

  // Opens what a notice leads to, at the thing it is about (Messages at the conversation,
  // Email at the mail).
  private final func OpenStatus(target: String, item: String) -> Void {
    if StrLen(item) > 0 { this.OpenAppAt(target, item); } else { this.OpenApp(target); }
  }

  // Shows, updates or hides the strip. When it appears or goes away the space
  // under the bar changes: the home grid is refilled and the open app rebuilt (if
  // rebuildApp), so both fit the new area.
  private final func UpdateStrip(rebuildApp: Bool) -> Void {
    if !IsDefined(this.m_strip) { return; }
    // Waits under the shade (CloseShade); left as it is while the shade moves.
    if this.ShadeOpen() { if !this.m_shadeMoving { this.m_strip.SetVisible(false); } return; }
    let text: String;
    let target: String;
    let item: String;
    let on = this.PickStatus(text, target, item);
    this.m_stripTarget = target;
    this.m_stripItem = item;
    if on { this.m_stripLabel.SetText(text); }
    this.m_strip.SetVisible(on);
    if Equals(on, this.m_stripOn) { return; }
    this.m_stripOn = on;
    let top = this.TopInset();
    this.m_home.SetMargin(inkMargin(0.0, top, 0.0, 0.0));
    this.m_appScreen.SetMargin(inkMargin(0.0, top, 0.0, 0.0));
    this.FillHome(this.m_metrics);
    if on {
      SamuraiOSLog.Info("status strip: '" + text + "' (to " + target + ")");
    } else {
      SamuraiOSLog.Info("status strip: hidden");
    }
    if rebuildApp { this.RebuildCurrent(); }
  }

  // The tile grid: as many columns as fit across, tiles shrunk only if the rows
  // would not fit the height.
  private final func BuildHome(m: ref<SamuraiOSMetrics>) -> Void {
    this.m_home = new inkCanvas();
    SamuraiOSStyle.Fill(this.m_home);
    this.m_home.SetMargin(inkMargin(0.0, this.TopInset(), 0.0, 0.0));
    this.m_home.Reparent(this.m_frame);
    this.FillHome(m);
  }

  private final func FillHome(m: ref<SamuraiOSMetrics>) -> Void {
    this.m_home.RemoveAllChildren();
    ArrayClear(this.m_badgeApps);
    ArrayClear(this.m_badgeTexts);
    ArrayClear(this.m_badgeLive);
    let count = ArraySize(this.m_apps);
    if count == 0 { return; }
    let tile = m.U(760.0);
    let gap = m.U(120.0);
    let margin = m.Margin();
    let availW = m.width - 2.0 * margin;
    let area = this.AppArea();
    let availH = area.Y - 2.0 * margin;

    // The number of columns that gives the biggest tiles (9 apps: 5 + 4 rather than 4 + 4 + 1).
    let columns = 1;
    let rows = count;
    let shrink = 0.0;
    let c = 1;
    while c <= count {
      let r = (count + c - 1) / c;
      let needW = Cast<Float>(c) * tile + Cast<Float>(c - 1) * gap;
      let needH = Cast<Float>(r) * tile + Cast<Float>(r - 1) * gap;
      let s = MinF(1.0, MinF(availW / needW, availH / needH));
      if s > shrink + 0.001 { shrink = s; columns = c; rows = r; }
      c += 1;
    }
    // Tiles, gaps and the grid's corner on whole screen pixels (SamuraiOSStyle.Pixel), so
    // every tile's frame lands on the pixel grid. The home canvas starts on the grid too
    // (TopInset). Tiles round down so the grid still fits.
    tile = SamuraiOSStyle.SnapDown(tile * shrink);
    gap = MaxF(SamuraiOSStyle.Snap(gap * shrink), SamuraiOSStyle.Pixel());
    let gridW = Cast<Float>(columns) * tile + Cast<Float>(columns - 1) * gap;
    let gridH = Cast<Float>(rows) * tile + Cast<Float>(rows - 1) * gap;
    let gx = SamuraiOSStyle.Snap((m.width - gridW) / 2.0);
    let gy = SamuraiOSStyle.Snap((area.Y - gridH) / 2.0);

    let grid = new inkCanvas();
    grid.SetAnchor(inkEAnchor.TopLeft);
    grid.SetMargin(inkMargin(gx, gy, 0.0, 0.0));
    grid.SetSize(gridW, gridH);
    grid.Reparent(this.m_home);
    let i = 0;
    while i < count {
      let x = Cast<Float>(i % columns) * (tile + gap);
      let y = Cast<Float>(i / columns) * (tile + gap);
      this.BuildTile(grid, this.m_apps[i], x, y, tile);
      i += 1;
    }
    this.RefreshBadges();
    let p = SamuraiOSStyle.Pixel();
    SamuraiOSLog.Info("home grid: " + ToString(columns) + " column(s) x " + ToString(rows) + " row(s), in screen pixels: tile "
      + ToString(tile / p) + ", gap " + ToString(gap / p) + ", corner " + ToString(gx / p) + ", " + ToString((this.TopInset() + gy) / p));
  }

  // An app's icon (app.SetIcon) in `parent`, in the accent colour, its visual centre at (cx, cy):
  // `weight` the square root of its visible area, at most maxW wide and maxH tall (the home
  // tiles, BuildTile; the notification shade's rows, Shade.reds). Not measured: a `fallback`
  // square there. Null when the app has no icon (the caller draws its letter).
  public static func AppIcon(parent: ref<inkCompoundWidget>, app: ref<SamuraiOSApp>, weight: Float, maxW: Float,
    maxH: Float, cx: Float, cy: Float, fallback: Float) -> ref<inkImage> {
    let icon = new inkImage();
    icon.SetAnchor(inkEAnchor.TopLeft);
    icon.SetAnchorPoint(0.0, 0.0);
    icon.SetSize(fallback, fallback);
    icon.SetMargin(inkMargin(cx - fallback / 2.0, cy - fallback / 2.0, 0.0, 0.0));
    icon.SetFitToContent(false);
    icon.SetTintColor(SamuraiOSStyle.Accent());
    icon.SetInteractive(false);
    icon.Reparent(parent);
    if !app.SetIcon(icon) {
      parent.RemoveChild(icon);
      return null;
    }
    let cell = app.IconCell();
    let box = app.IconBox();
    let bw = box.Z - box.X;
    let bh = box.W - box.Y;
    if cell.X > 0.0 && cell.Y > 0.0 && bw > 0.0 && bh > 0.0 {
      let s = MinF(weight / SqrtF(bw * bh), MinF(maxW / bw, maxH / bh));
      let w = cell.X * s;
      let h = cell.Y * s;
      let centre = app.IconCentre();
      let mx = centre.X > 0.0 ? centre.X : (box.X + box.Z) / 2.0;
      let my = centre.Y > 0.0 ? centre.Y : (box.Y + box.W) / 2.0;
      let ox = (mx - cell.X / 2.0) * s;
      let oy = (my - cell.Y / 2.0) * s;
      icon.SetSize(w, h);
      icon.SetMargin(inkMargin(cx - w / 2.0 - ox, cy - h / 2.0 - oy, 0.0, 0.0));
    }
    return icon;
  }

  // An app by its id (the notification shade's rows draw its icon).
  public final func AppFor(id: String) -> ref<SamuraiOSApp> { return this.FindApp(id); }

  // Everything inside a tile is proportional to the tile's size.
  private final func BuildTile(grid: ref<inkCanvas>, app: ref<SamuraiOSApp>, x: Float, y: Float, size: Float) -> Void {
    let tile = SamuraiOSUi.Tile(this, grid, "samuraios/home/open/" + app.Id(), size, size);
    tile.SetAnchor(inkEAnchor.TopLeft);
    tile.SetMargin(inkMargin(x, y, 0.0, 0.0));

    // Size by what is drawn, not by the atlas cell (the VR port menu's glyph()), so any icon
    // shape is handled the same way:
    //   * one visual WEIGHT: the visible box gets the same area for every icon (its square
    //     root 0.35 of the tile);
    //   * kept inside a BOX, not under one cap on the longest side: up to 0.70 of the tile
    //     wide and 0.50 tall. A flat icon grows sideways into the room a tile has (2026-12-16:
    //     with one 0.51 cap on both sides, the car, three times wider than tall, came out a
    //     thin strip), and a tall one is still kept from towering;
    //   * CENTRED on one point above the name (0.40 of the tile down), by its visual centre
    //     (app.IconCentre: where its ink is, so a thin part such as an antenna or a speech
    //     bubble's tail doesn't pull it off), or its box's centre if not measured. Bottoms on one line
    //     (tried the same day) made the gap to the name even but left flat icons low with an
    //     empty tile above them.
    let icon = SamuraiOSShell.AppIcon(tile, app, size * 0.83 * 0.42, size * 0.70, size * 0.50, size / 2.0, size * 0.40, size * 0.55);
    if !IsDefined(icon) {
      let letter = SamuraiOSStyle.Text(tile, app.Letter(), Max(RoundF(size * 0.45), 8), SamuraiOSStyle.Accent());
      SamuraiOSStyle.TopCentre(letter, size * 0.09);
    }

    // The name grows with the text size, but never wider than the tile (about 0.52 of the
    // font per capital, Rajdhani; 88% of the tile across).
    let chars = Cast<Float>(Max(StrLen(app.Title()), 1));
    let nameFont = Min(this.m_metrics.FontOf(size * 0.158), Max(FloorF(size * 0.88 / (chars * 0.52)), 8));
    let label = SamuraiOSStyle.Text(tile, app.Title(), nameFont, SamuraiOSStyle.Accent());
    label.SetAnchor(inkEAnchor.BottomCenter);
    label.SetAnchorPoint(0.5, 1.0);
    label.SetMargin(inkMargin(0.0, 0.0, 0.0, size * 0.09));

    // The badge: a red count in the tile's top-right corner (app.TileBadge), kept current
    // by RefreshBadges.
    let badge = SamuraiOSStyle.Text(tile, "", this.m_metrics.FontOf(size * 0.16), SamuraiOSStyle.Label());
    badge.SetAnchor(inkEAnchor.TopRight);
    badge.SetAnchorPoint(1.0, 0.0);
    badge.SetMargin(inkMargin(0.0, size * 0.06, size * 0.09, 0.0));
    ArrayPush(this.m_badgeApps, app);
    ArrayPush(this.m_badgeTexts, badge);
    ArrayPush(this.m_badgeLive, SamuraiOSUi.TileLive(tile, "LIVE", size, size, this.m_metrics.FontOf(size * 0.08)));
  }

  private final func RefreshBadges() -> Void {
    let i = 0;
    while i < ArraySize(this.m_badgeTexts) {
      let text = this.m_badgeApps[i].TileBadge();
      this.m_badgeTexts[i].SetText(text);
      this.m_badgeTexts[i].SetVisible(StrLen(text) > 0);
      let live = this.m_badgeLive[i];
      live.SetVisible(this.m_badgeApps[i].TileIsLive());
      let strip = live.GetWidget(n"strip");   // blinks once a second, as on RADIO's own tiles
      if IsDefined(strip) { strip.SetOpacity(this.m_liveTicks % 4 < 2 ? 1.0 : 0.2); }
      i += 1;
    }
  }

  // A clickable area named for the router. Its fill ("bg", which lights up on hover) and its
  // outline are put on by SamuraiOSUi.Dress; the components in Ui.reds do both.
  public final func Button(parent: ref<inkCompoundWidget>, name: String, width: Float, height: Float) -> ref<inkCanvas> {
    let button = new inkCanvas();
    button.SetName(StringToName(name));
    button.SetSize(width, height);
    button.SetInteractive(true);
    button.Reparent(parent);
    let receiver = this.m_receiver;
    if IsDefined(receiver) {
      button.RegisterToCallback(n"OnRelease", receiver, n"SamuraiOSOnRelease");
      button.RegisterToCallback(n"OnHoverOver", receiver, n"SamuraiOSOnHoverOver");
      button.RegisterToCallback(n"OnHoverOut", receiver, n"SamuraiOSOnHoverOut");
    }
    return button;
  }

  // ---- navigation

  public final func ShowHome() -> Void {
    this.CloseShade();
    if IsDefined(this.m_current) {
      SamuraiOSLog.Info("close app " + this.m_current.Id());
      this.m_current.OnClose();
      this.m_current = null;
    }
    this.EnsureLayout();
    this.m_appScreen.RemoveAllChildren();
    this.m_appScreen.SetVisible(false);
    this.UpdateStrip(false);
    this.m_home.SetVisible(true);
    this.m_homeButton.SetVisible(false);
    this.m_barTitle.SetText("SAMURAI-OS");
    this.FitBarTitle();
    this.RefreshTime();
    this.StartWatching();
  }

  // Opens an app at something in particular (e.g. Phone opens Messages at a contact).
  public final func OpenAppAt(id: String, target: String) -> Void {
    let app = this.FindApp(id);
    if IsDefined(app) { app.Target(target); }
    this.OpenApp(id);
  }

  public final func OpenApp(id: String) -> Void {
    let app = this.FindApp(id);
    if !IsDefined(app) {
      SamuraiOSLog.Warn("no app with id '" + id + "'");
      return;
    }
    this.CloseShade();
    this.EnsureLayout();
    if IsDefined(this.m_current) { this.m_current.OnClose(); }
    this.m_current = app;
    this.m_home.SetVisible(false);
    this.m_appScreen.RemoveAllChildren();
    this.m_appScreen.SetVisible(true);
    this.m_homeButton.SetVisible(app.ShowBack());
    this.SetBackLabel(app.BackLabel());
    this.m_barTitle.SetText("SAMURAI-OS // " + app.Title());
    this.FitBarTitle();
    this.UpdateStrip(false);   // before Build: the app lays out in the area left
    app.Build(this.m_appScreen, this);
    app.OnOpen(this);
    this.RefreshTime();
    SamuraiOSLog.Info("open app " + id);
  }

  // The open app's id, or "" on the home screen.
  public final func CurrentId() -> String {
    if IsDefined(this.m_current) { return this.m_current.Id(); }
    return "";
  }

  // The app to open next time the tablet comes out (SamuraiOSShellRegistry.ScreenNow).
  public final func KeptId() -> String {
    return IsDefined(this.m_current) ? this.m_current.KeptId() : "";
  }

  // A call going on as the tablet comes out takes the screen at once (Install.reds), over the app it
  // opened on: the call then ends back on that app.
  public final func WatchCall() -> Void {
    for app in this.m_hidden { app.Watch(this); }
  }

  // Re-reads the open app's back button (label, shown or not) after it changed.
  public final func RefreshBack() -> Void {
    if !IsDefined(this.m_current) { return; }
    this.m_homeButton.SetVisible(this.m_current.ShowBack());
    this.SetBackLabel(this.m_current.BackLabel());
  }

  // The back button's text, with the button widened to fit it ("< HOME" keeps the
  // original width; its frame pieces are resized with it).
  private final func SetBackLabel(text: String) -> Void {
    let m = this.m_metrics;
    this.m_homeLabel.SetText(text);
    let perChar = Cast<Float>(m.BarText()) * 0.62;
    let width = MaxF(m.U(560.0), Cast<Float>(StrLen(text)) * perChar + m.U(160.0));
    SamuraiOSUi.Resize(this.m_homeButton, width, m.BarHeight() - m.U(50.0));
    this.FitBarTitle();
  }

  // The bar's centred title keeps clear of the back button and the clock: at the larger text
  // sizes a long title ("SAMURAI-OS // MESSAGES" beside "< CONTACTS") gets a smaller font
  // instead of running into them (widths estimated, about 0.55 of the font per capital).
  private final func FitBarTitle() -> Void {
    let m = this.m_metrics;
    if !IsDefined(m) || !IsDefined(this.m_barTitle) { return; }
    let font = m.BarText();
    let half = m.width / 2.0;
    let left = m.U(40.0);
    if this.m_homeButton.IsVisible() { left += this.m_homeButton.GetWidth(); }
    let clockChars = SamuraiOSPrefs.Clock12() ? 8.0 : 5.0;   // "12:00 PM" / "00:00"
    let right = m.U(60.0) + clockChars * Cast<Float>(font) * 0.55;
    let free = 2.0 * MinF(half - left, half - right) - 2.0 * m.U(40.0);
    let need = Cast<Float>(StrLen(this.m_barTitle.GetText())) * Cast<Float>(font) * 0.55;
    if need > free && need > 0.0 { font = Max(FloorF(Cast<Float>(font) * MaxF(free, 0.0) / need), 8); }
    this.m_barTitle.SetFontSize(font);
  }

  // The open app rebuilds its own screen (e.g. after its layout changed).
  public final func RebuildCurrent() -> Void {
    if !IsDefined(this.m_current) { return; }
    this.m_appScreen.RemoveAllChildren();
    this.m_current.Build(this.m_appScreen, this);
  }

  private final func FindApp(id: String) -> ref<SamuraiOSApp> {
    for app in this.m_apps {
      if Equals(app.Id(), id) { return app; }
    }
    for app in this.m_hidden {
      if Equals(app.Id(), id) { return app; }
    }
    return null;
  }

  // ---- the watch: twice a second, every app's Watch(), and the clock

  private final func StartWatching() -> Void {
    if this.m_watching { return; }
    this.m_watching = true;
    this.ScheduleWatch();
  }

  private final func ScheduleWatch() -> Void {
    let callback = new SamuraiOSShellWatch();
    callback.shell = this;
    GameInstance.GetDelaySystem(GetGameInstance()).DelayCallback(callback, 0.5, false);
  }

  // False once a newer SamuraiOS screen exists (this one then retires).
  public final func IsCurrentScreen() -> Bool {
    if this.m_retired { return false; }
    let registry = SamuraiOSShellRegistry.Get();
    return !IsDefined(registry) || registry.Latest() == this.m_generation;
  }

  private final func Retire() -> Void {
    this.m_retired = true;
    this.m_watching = false;
    if IsDefined(this.m_current) {
      this.m_current.OnClose();   // stops the app's own timers
      this.m_current = null;
    }
    SamuraiOSLog.Info("an older SamuraiOS screen retired (#" + ToString(this.m_generation) + ")");
  }

  public final func FrameTick() -> Void {
    if !this.IsCurrentScreen() || !IsDefined(this.m_current) { return; }
    this.m_current.FrameTick(this);
  }

  public final func WatchTick() -> Void {
    if !this.IsCurrentScreen() {
      if !this.m_retired { this.Retire(); }
      return;
    }
    let registry = SamuraiOSShellRegistry.Get();
    if IsDefined(registry) { registry.ApplyGoTo(this); }   // a grip chord's HOME / MAP
    // With the tablet put away the apps are not watched (2026-12-04; their scans ran on
    // regardless), except once right after it goes away: that tick lets the apps hand back
    // what they borrowed from the HUD (the MAP its minimap) and stop (TV). Notices and
    // badges catch up at the first tick with it out again.
    let player = GetPlayer(GetGameInstance());
    let held = IsDefined(player) && player.samuraiTabletHeld;
    if held || this.m_watchedHeld {
      this.ApplyPrefs();
      for app in this.m_apps { app.Watch(this); }
      for app in this.m_hidden { app.Watch(this); }
      this.UpdateStrip(true);
      this.m_liveTicks += 1;
      this.RefreshBadges();
      this.RefreshTime();
      this.RefreshShade();   // the shade and the bar's count follow the notices
    }
    this.m_watchedHeld = held;
    this.ScheduleWatch();
  }

  // ---- the router

  // EVERY press, in every app: the button flashes first, and its action runs a moment
  // later (0.12 s), so the press is always seen landing - whether the action then changes
  // the screen (back, the home tiles, the status strip), redraws it (Messages, a list
  // opened) or neither. Presses during that moment are ignored (no double actions).
  // Each accepted press also clicks: the game's own menu click (ui_menu_onpress), so a
  // touch is heard landing even where the controllers do not vibrate (2026-12-01).
  // A KEYBOARD'S KEY (Keyboard.reds) goes at once, even during another press, and is never logged.
  public final func Press(name: String) -> Void {
    if StrContains(name, "/key/") {
      if SamuraiOSPrefs.TapSound() { GameInstance.GetAudioSystem(GetGameInstance()).Play(n"ui_menu_onpress"); }
      this.Flash(name);
      this.Route(name);
      return;
    }
    SamuraiOSLog.Info("press " + name);
    if this.m_navPending { return; }
    if SamuraiOSPrefs.TapSound() { GameInstance.GetAudioSystem(GetGameInstance()).Play(n"ui_menu_onpress"); }
    this.Flash(name);
    this.m_navPending = true;
    let later = new SamuraiOSNavLater();
    later.shell = this;
    later.name = name;
    GameInstance.GetDelaySystem(GetGameInstance()).DelayCallback(later, 0.12, false);
  }

  public final func NavLater(name: String) -> Void {
    this.m_navPending = false;
    this.Route(name);
  }

  private final func Route(name: String) -> Void {
    // The notification shade (Shade.reds): its button, then its own rows and CLEAR ALL.
    if Equals(name, "samuraios/shade") { this.ToggleShade(); return; }
    if StrBeginsWith(name, "samuraios/shade/") && IsDefined(this.m_shade) {
      this.m_shade.OnPress(StrAfterFirst(name, "samuraios/shade/"), this);
      return;
    }
    if Equals(name, "samuraios/home") {
      if IsDefined(this.m_current) && this.m_current.OnBack(this) { return; }
      this.ShowHome();
      return;
    }
    if Equals(name, "samuraios/strip") {
      if StrLen(this.m_stripTarget) > 0 { this.OpenStatus(this.m_stripTarget, this.m_stripItem); }
      return;
    }
    let open = "samuraios/home/open/";
    if StrBeginsWith(name, open) { this.OpenApp(StrAfterFirst(name, open)); return; }
    if IsDefined(this.m_current) {
      let prefix = "samuraios/" + this.m_current.Id() + "/";
      if StrBeginsWith(name, prefix) {
        this.m_current.OnPress(StrAfterFirst(name, prefix), this);
        return;
      }
    }
    // (Never a key of the on-screen keyboard: what is typed stays out of the log.)
    if !StrContains(name, "/key/") { SamuraiOSLog.Warn("nobody handles '" + name + "'"); }
  }

  // Press feedback: the pressed button's background flashes bright for a moment.
  // Works for finger and cursor alike (the router only knows the button's name).
  public final func Flash(name: String) -> Void {
    let button = SamuraiOSShell.FindByName(this.m_layer, StringToName(name), 0) as inkCompoundWidget;
    if !IsDefined(button) { return; }
    let bg = button.GetWidget(n"bg");
    if !IsDefined(bg) { return; }
    bg.SetTintColor(SamuraiOSStyle.Pressed());
    let restore = new SamuraiOSFlashEnd();
    restore.bg = bg;
    restore.rest = SamuraiOSUi.RestFill(button);
    GameInstance.GetDelaySystem(GetGameInstance()).DelayCallback(restore, 0.15, false);
  }

  private static func FindByName(widget: ref<inkWidget>, name: CName, depth: Int32) -> ref<inkWidget> {
    if !IsDefined(widget) || depth > 40 { return null; }
    if Equals(widget.GetName(), name) { return widget; }
    let parent = widget as inkCompoundWidget;
    if !IsDefined(parent) { return null; }
    let i = 0;
    while i < parent.GetNumChildren() {
      let found = SamuraiOSShell.FindByName(parent.GetWidgetByIndex(i), name, depth + 1);
      if IsDefined(found) { return found; }
      i += 1;
    }
    return null;
  }

  public final func Hover(widget: ref<inkWidget>, over: Bool) -> Void {
    let button = widget as inkCompoundWidget;
    if !IsDefined(button) { return; }
    let bg = button.GetWidget(n"bg");
    if !IsDefined(bg) { return; }
    // Each component's own resting fill (Tile unless set, e.g. a primary button's dark shade).
    if over { bg.SetTintColor(SamuraiOSUi.HoverFill(button)); } else { bg.SetTintColor(SamuraiOSUi.RestFill(button)); }
  }

  // ---- touch scrolling (2026-12-16; Scroll.reds)

  // The zone of the scroller under the ink point (x, y), or "". Walks every widget's name, so
  // it is asked only when a finger first touches the glass, not every frame.
  public final func ScrollAt(x: Float, y: Float) -> String {
    this.m_touchedAt = new Vector2(x, y);
    if this.m_retired || this.m_shadeMoving || !IsDefined(this.m_layer) { return ""; }
    let found = SamuraiOSShell.ScrollName(this.m_layer, x, y, 0, "");
    if StrLen(found) == 0 { return ""; }
    return StrAfterFirst(found, SamuraiOSScroller.Prefix());
  }

  // Where the last touch began, for a press that needs its place (NET's web page: one big button).
  public final func TouchedAt() -> Vector2 { return this.m_touchedAt; }

  private static func ScrollName(widget: ref<inkWidget>, x: Float, y: Float, depth: Int32, best: String) -> String {
    if !IsDefined(widget) || depth > 40 || !widget.IsVisible() || widget.GetOpacity() <= 0.01 { return best; }
    let name = NameToString(widget.GetName());
    if StrBeginsWith(name, SamuraiOSScroller.Prefix()) && SamuraiOSShell.Inside(widget, x, y, 0.0) { best = name; }
    let parent = widget as inkCompoundWidget;
    if IsDefined(parent) {
      let i = 0;
      while i < parent.GetNumChildren() {
        best = SamuraiOSShell.ScrollName(parent.GetWidgetByIndex(i), x, y, depth + 1, best);
        i += 1;
      }
    }
    return best;
  }

  // The finger dragged scroller `zone` by `dy` screen ink units: turned into the scroller's own
  // units (the scales above it, as Inside measures) and handed to the app on screen.
  public final func TouchScroll(zone: String, dy: Float) -> Bool {
    if this.m_retired || !IsDefined(this.m_layer) { return false; }
    // The notification shade's list is the shell's own (Shade.reds); the rest are the app's.
    let shadeList = Equals(zone, "shade") && this.ShadeOpen();
    if !shadeList && !IsDefined(this.m_current) { return false; }
    if !Equals(zone, this.m_scrollZone) || this.m_scrollScale <= 0.0001 {
      let frame = SamuraiOSShell.FindByName(this.m_layer, StringToName(SamuraiOSScroller.Prefix() + zone), 0);
      let s = SamuraiOSUi.ScaleOf(frame);
      this.m_scrollZone = zone;
      this.m_scrollScale = s.Y > 0.0001 ? s.Y : 1.0;
    }
    if shadeList { return this.m_shade.Drag(dy / this.m_scrollScale); }
    return this.m_current.OnTouchScroll(zone, dy / this.m_scrollScale);
  }

  // The screen's width in screen ink units (the layer's width times the scales above it).
  public final func ScreenWidth() -> Float {
    if !IsDefined(this.m_layer) { return 0.0; }
    // The layer fills the screen by its anchors, so its own size reads 0 (first test,
    // 2026-12-16): the canvas width the layout uses (SamuraiOSMetrics), when known.
    let size = this.m_layer.GetSize();
    if size.X <= 0.0 && IsDefined(this.m_metrics) { size.X = this.m_metrics.width; }
    let s = SamuraiOSUi.ScaleOf(this.m_layer);
    return size.X * s.X;
  }

  // The topmost visible, interactive SamuraiOS button under the ink point (x, y), or "".
  // Hidden branches are skipped whole, so a hidden live button (e.g. a greyed CALL) is
  // never hit, the same rule as cursor clicks.
  public final func ButtonAt(x: Float, y: Float) -> String {
    if this.m_retired || this.m_shadeMoving || !IsDefined(this.m_layer) { return ""; }
    let hit = SamuraiOSShell.HitName(this.m_layer, x, y, 0, "", false);
    // Nothing there: HOME's strip below it (HitName) gets a second look (2026-12-15).
    if StrLen(hit) == 0 { hit = SamuraiOSShell.HitName(this.m_layer, x, y, 0, "", true); }
    // Still nothing: the nearest button within Reach() (2026-12-22).
    if StrLen(hit) == 0 { hit = this.NearestButton(x, y); }
    return hit;
  }

  // A NEAR MISS (2026-12-22: people found the screen a little tricky to tap). The button nearest
  // the finger, within Reach() of it, or "". Two rules keep it from pressing what wasn't meant:
  //   * inside a clipping frame (a list, a long text, NET's web page), only the buttons in that
  //     frame count, so a tap on a web link can't press the button bar above it;
  //   * on a greyed-out button (SamuraiOSUi.SetEnabled) nothing is pressed, its neighbours included.
  public static func Reach() -> Float { return 0.008 / 0.3252; }   // 8 mm of the glass's width (glass.lua)
  private final func NearestButton(x: Float, y: Float) -> String {
    let near = new SamuraiOSNearButton();
    near.reach = this.ScreenWidth() * SamuraiOSShell.Reach();
    near.dist = near.reach;
    SamuraiOSShell.FindNear(this.m_layer, x, y, 0, near, false);
    return near.blocked ? "" : near.name;
  }
  private static func FindNear(widget: ref<inkWidget>, x: Float, y: Float, depth: Int32, near: ref<SamuraiOSNearButton>, framed: Bool) -> Void {
    if !IsDefined(widget) || depth > 40 || !widget.IsVisible() || widget.GetOpacity() <= 0.01 { return; }
    let inFrame = framed;
    if IsDefined(widget as inkScrollArea) {
      if !SamuraiOSShell.Inside(widget, x, y, 0.0) { return; }
      inFrame = true;
      near.framed = true;   // what was found outside it doesn't count, nor what comes after
      near.name = "";
      near.dist = near.reach;
    }
    let live = widget.IsInteractive();
    // (Names are read, a string each, only where they can matter.)
    if live && (inFrame || !near.framed) {
      let d = SamuraiOSShell.OffBy(widget, x, y);
      if d >= 0.0 && d < near.dist {
        let name = NameToString(widget.GetName());
        if StrBeginsWith(name, "samuraios/") { near.dist = d; near.name = name; }
      }
    }
    if !live && widget.GetOpacity() < 0.4 && SamuraiOSShell.Inside(widget, x, y, 0.0)
      && StrBeginsWith(NameToString(widget.GetName()), "samuraios/") {
      near.blocked = true;
      return;
    }
    let parent = widget as inkCompoundWidget;
    if IsDefined(parent) {
      let i = 0;
      while i < parent.GetNumChildren() {
        SamuraiOSShell.FindNear(parent.GetWidgetByIndex(i), x, y, depth + 1, near, inFrame);
        i += 1;
      }
    }
  }
  // How far (ink units) the point is from the widget's box: 0 inside it, -1 when it has no size.
  private static func OffBy(widget: ref<inkWidget>, x: Float, y: Float) -> Float {
    let size = widget.GetSize();
    let scale = SamuraiOSUi.ScaleOf(widget);
    let w = size.X * scale.X;
    let h = size.Y * scale.Y;
    if w <= 0.0 || h <= 0.0 { return -1.0; }
    let at = WidgetUtils.LocalToGlobal(widget);
    let dx = MaxF(MaxF(at.X - x, x - (at.X + w)), 0.0);
    let dy = MaxF(MaxF(at.Y - y, y - (at.Y + h)), 0.0);
    return SqrtF(dx * dx + dy * dy);
  }

  // Walks the tree in drawing order, so a later (drawn on top) match wins.
  private static func HitName(widget: ref<inkWidget>, x: Float, y: Float, depth: Int32, best: String, homeStrip: Bool) -> String {
    if !IsDefined(widget) || depth > 40 || !widget.IsVisible() || widget.GetOpacity() <= 0.01 { return best; }
    // A clipping frame (a scroller's, Scroll.reds, or NET's): what it holds is hit only inside
    // the frame (2026-12-16). A list's rows scrolled out of view still have their places, and
    // without this a tap on a button above or below the list could land on a hidden row.
    let clip = widget as inkScrollArea;
    if IsDefined(clip) && !SamuraiOSShell.Inside(widget, x, y, 0.0) { return best; }
    // Only interactive widgets can be buttons: their names are read (a string made) only then.
    if widget.IsInteractive() {
      let name = NameToString(widget.GetName());
      // homeStrip (the second look, when no button is under the finger): HOME (top left) also
      // takes a press up to 3/4 of its height below it (2026-12-15: hard to hit with a fingertip);
      // the notification shade's button (top right, the clock) too, 2026-12-18.
      // The shade's button reaches further still (the user, 2026-12-18: widen it): to the
      // screen's top and right edges (a touch is only reported on the screen, so not past
      // them), 0.6 of its height to the left and 1.25 below (2026-12-19, from 0.25 and 0.75:
      // still missed).
      let barButton = Equals(name, "samuraios/home") || Equals(name, "samuraios/shade");
      let below = (homeStrip && barButton) ? 0.75 : 0.0;
      if homeStrip && Equals(name, "samuraios/shade") {
        if SamuraiOSShell.InsideReach(widget, x, y, 0.6, 0.5, 0.5, 1.25) { best = name; }
      } else if StrBeginsWith(name, "samuraios/") && SamuraiOSShell.Inside(widget, x, y, below) {
        best = name;
      }
    }
    let parent = widget as inkCompoundWidget;
    if IsDefined(parent) {
      let i = 0;
      while i < parent.GetNumChildren() {
        best = SamuraiOSShell.HitName(parent.GetWidgetByIndex(i), x, y, depth + 1, best, homeStrip);
        i += 1;
      }
    }
    return best;
  }

  // The widget's screen rectangle, worked out as the VR port's own touch code does
  // (world_touch.rs, rect): its top left from WidgetUtils.LocalToGlobal, its size times
  // every ancestor's scale. SamuraiOS buttons always have an explicit size.
  // below: extra height under the widget that still counts, as a share of its height.
  private static func Inside(widget: ref<inkWidget>, x: Float, y: Float, below: Float) -> Bool {
    return SamuraiOSShell.InsideReach(widget, x, y, 0.0, 0.0, 0.0, below);
  }

  // Inside, with the box grown on each side by a share of the widget's HEIGHT (left, top,
  // right, below): a small button's reach (the shade's, HitName's second look).
  private static func InsideReach(widget: ref<inkWidget>, x: Float, y: Float, left: Float, top: Float, right: Float,
    below: Float) -> Bool {
    let size = widget.GetSize();
    let scale = SamuraiOSUi.ScaleOf(widget);
    let w = size.X * scale.X;
    let h = size.Y * scale.Y;
    if w <= 0.0 || h <= 0.0 { return false; }
    let at = WidgetUtils.LocalToGlobal(widget);
    return x >= at.X - left * h && x < at.X + w + right * h && y >= at.Y - top * h && y < at.Y + h * (1.0 + below);
  }

  // A finger's hover highlight: unlights the previous button, lights the named one.
  public final func TouchHover(name: String) -> Void {
    let old = this.m_touchHover;
    if IsDefined(old) { this.Hover(old, false); }
    this.m_touchHover = null;
    if StrLen(name) == 0 || this.m_retired { return; }
    let button = SamuraiOSShell.FindByName(this.m_layer, StringToName(name), 0);
    if IsDefined(button) {
      this.Hover(button, true);
      this.m_touchHover = button;
    }
  }

  // ---- status bar

  public final func RefreshTime() -> Void {
    let time = GameInstance.GetTimeSystem(GetGameInstance()).GetGameTime();
    this.m_barTime.SetText(SamuraiOSShell.ClockText(time));
  }

  // "21:05", or "9:05 PM" with the 12-hour clock (Settings): every time of day the tablet shows.
  public static func ClockText(time: GameTime) -> String {
    let hours = GameTime.Hours(time) % 24;
    let minutes = GameTime.Minutes(time) % 60;
    if !SamuraiOSPrefs.Clock12() { return SamuraiOSStyle.TwoDigits(hours) + ":" + SamuraiOSStyle.TwoDigits(minutes); }
    let h = hours % 12;
    if h == 0 { h = 12; }
    return ToString(h) + ":" + SamuraiOSStyle.TwoDigits(minutes) + (hours < 12 ? " AM" : " PM");
  }

}
