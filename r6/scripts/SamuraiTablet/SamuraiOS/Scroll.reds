// SamuraiOS TOUCH SCROLLING (2026-12-16): a list or a text that the finger drags.
//
// WHY. The game's own scrolling lists (inkScrollController) take the mouse wheel or the right
// stick, and only while their screen has the game's input focus: on a world device that is the
// game's device zoom, which takes the controls away (the tablet's cursor mode, removed on
// 2026-12-04, used it). The VR port's own touch drags and glides the game's computer screens
// (world_touch.rs) but knows nothing of SamuraiOS. So SamuraiOS scrolls its own lists, by the
// port's rules (the finger part is in the CET mod, modules\os\touch.lua).
//
// HOW. A scroller is a frame that clips (an inkScrollArea used only for its mask, as NET's
// browser frame: Net.reds) holding a canvas exactly its size, and in that the content, laid
// out in full. Scrolling moves the content up and down inside the frame; nothing is redrawn.
// A thin bar on the right edge shows where the view is, when there is more than it shows.
//
// The frame is named "samuraios-scroll/<zone>": the touch code finds it under the finger with
// SamuraiOSShell.ScrollAt (the "-scroll" keeps it out of the button walk, which takes only
// "samuraios/..." names), and the drag reaches the app as OnTouchScroll(zone, dy).
//
// THE STACK (2026-12-17), for long text: a scroller can lay out its content itself as blocks
// one under another (Add, AddText). A text block is wrapped by the game's own text widget, so
// its lines break exactly where the game breaks them: our own line breaking (TextWidth.reds)
// measures letters exactly but adds them up only to about 1% (the game snaps letters to its
// pixels), and a line it thought would fit came out wider and was cut with "(...)" (the user,
// the Journal's Phantom Liberty text). The cost: a wrapped text's height is only known once
// the game has laid it out. A block starts at an estimate (our own line count), the scroller
// reads the real heights a moment later (Measure), places the blocks again, and tells the app
// (SamuraiOSApp.OnScrollerChanged), so its arrows and kept position follow. Where it should
// open (KeepAtBlock, KeepAtEnd) is kept through that until the content is scrolled.
// Short text whose line count decides a row's height (titles, two-line rows) still breaks its
// lines itself: there a cut loses at most the end of a name, and the layout needs the count.

module SamuraiOS.Core
import SamuraiOS.Log.*
import SamuraiOS.TextWidth.*   // the estimate of a wrapped text's lines (THE STACK)

// Reads a scroller's wrapped texts again a moment later (the game lays them out after this
// frame). A timed delay, not DelayCallbackNextFrame: one queued from a callback never runs
// (knowledge\game-data.md).
public class SamuraiOSScrollMeasure extends DelayCallback {
  public let scroller: wref<SamuraiOSScroller>;
  public func Call() -> Void {
    let s = this.scroller;
    if IsDefined(s) { s.Measure(); }
  }
}

public class SamuraiOSScroller extends IScriptable {
  public let content: wref<inkCanvas>;   // draw the list in here, from y = 0 down
  private let m_bar: wref<inkRectangle>;
  private let m_viewW: Float;
  private let m_viewH: Float;
  private let m_contentH: Float;
  private let m_offset: Float;
  private let m_zone: String;
  private let m_listener: wref<SamuraiOSApp>;
  // The stack (parallel arrays, top to bottom): each block, its left edge, height and the gap
  // after it; for a text block the game-wrapped text whose height it takes (null for others),
  // whether that is measured, and the height last read (two equal reads in a row count).
  private let m_blocks: array<wref<inkWidget>>;
  private let m_blockX: array<Float>;
  private let m_blockH: array<Float>;
  private let m_blockGap: array<Float>;
  private let m_blockW: array<Float>;
  private let m_texts: array<wref<inkText>>;
  private let m_measured: array<Bool>;
  private let m_lastRead: array<Float>;
  private let m_stackH: Float;
  private let m_anchor: Int32;      // where to keep it while blocks settle: -1 none, -2 the end, k the top of block k
  private let m_reads: Int32;
  private let m_measuring: Bool;
  private let m_wanted: Float;      // the offset last asked for (SetOffset) while measuring, -1 = none: kept
                                    // through the settling, not the one clamped to the estimate
  private let m_estimateH: Float;   // the stack's height by our own count, for the log
  private let m_biggest: Float;     // the largest change a measured text made, for the log

  // The prefix of every scroller's frame name.
  public static func Prefix() -> String { return "samuraios-scroll/"; }

  // A scroller at (x, y) in `parent`, w x h, for content `contentH` tall.
  public static func Make(parent: ref<inkCompoundWidget>, zone: String, x: Float, y: Float, w: Float, h: Float,
    contentH: Float) -> ref<SamuraiOSScroller> {
    let s = new SamuraiOSScroller();
    s.m_zone = zone;
    s.m_anchor = -1;
    s.m_wanted = -1.0;
    s.m_viewW = w;
    s.m_viewH = h;
    s.m_contentH = MaxF(contentH, h);
    let frame = new inkScrollArea();
    let box = new inkCanvas();
    let content = new inkCanvas();
    box.SetSize(w, h);
    content.SetSize(w, s.m_contentH);
    if IsDefined(frame) {
      frame.SetName(StringToName(SamuraiOSScroller.Prefix() + zone));
      frame.SetSize(w, h);
      frame.SetUseInternalMask(true);
      frame.Reparent(parent);
      SamuraiOSUi.Place(frame, x, y);
      box.Reparent(frame);   // exactly the frame's size: the frame's own scrolling stays still
      SamuraiOSUi.Place(box, 0.0, 0.0);
    } else {
      // No clipping frame: the list still draws, it just isn't cut at the edges.
      SamuraiOSLog.Warn("scroll: could not make the clipping frame for " + zone);
      box.SetName(StringToName(SamuraiOSScroller.Prefix() + zone));
      box.Reparent(parent);
      SamuraiOSUi.Place(box, x, y);
    }
    content.Reparent(box);
    SamuraiOSUi.Place(content, 0.0, 0.0);
    // The bar: a thin line on the right edge, as long as the share of the list in view.
    let bar = new inkRectangle();
    bar.SetTintColor(SamuraiOSStyle.Accent());
    bar.SetOpacity(0.45);
    bar.SetInteractive(false);
    bar.Reparent(box);
    s.content = content;
    s.m_bar = bar;
    s.Show(0.0);
    return s;
  }

  public final func Offset() -> Float { return this.m_offset; }
  public final func MaxOffset() -> Float { return MaxF(0.0, this.m_contentH - this.m_viewH); }
  public final func AtTop() -> Bool { return this.m_offset <= 0.5; }
  public final func AtBottom() -> Bool { return this.m_offset >= this.MaxOffset() - 0.5; }
  // An arrow's move (2026-12-18, the user: the arrows jump to the top or the bottom, the finger
  // does the scrolling): further than any list is long; SetOffset stops it at the end.
  public static func All() -> Float { return 10000000.0; }

  // The app told when the stack settles (its arrows and kept position follow: OnScrollerChanged).
  public final func Listen(app: ref<SamuraiOSApp>) -> Void { this.m_listener = app; }

  // Scrolled `offset` units down the content (clamped to what there is). Scrolling by hand (the
  // app's arrows, a finger) ends any KeepAt.
  public final func SetOffset(offset: Float) -> Void {
    this.m_anchor = -1;
    this.m_wanted = this.m_measuring ? offset : -1.0;
    this.Show(offset);
  }

  // ---- the stack (see THE STACK above)

  // A block under the last one: `block` (made in `content` by the caller, its left edge `x`),
  // `h` tall, then `gap`.
  public final func Add(block: ref<inkWidget>, x: Float, h: Float, gap: Float) -> Void {
    this.Push(block, x, h, gap, 0.0, null);
  }

  // A text block under the last one, wrapped by the game at `w`: a canvas `w` wide at `x`,
  // holding the text (left-aligned, or right-aligned with `right`). Returned so the caller can
  // put more in it, such as an edge beside the text (it takes the text's height).
  public final func AddText(text: String, font: Int32, colour: HDRColor, x: Float, w: Float, gap: Float,
    right: Bool) -> ref<inkCanvas> {
    let box = new inkCanvas();
    box.SetAnchor(inkEAnchor.TopLeft);
    box.SetInteractive(false);
    box.Reparent(this.content);
    let t = SamuraiOSStyle.Text(box, text, font, colour);
    t.SetWrapping(true, w);
    t.SetFitToContent(true);
    if right {
      t.SetAnchor(inkEAnchor.TopRight);
      t.SetAnchorPoint(1.0, 0.0);
      t.SetHorizontalAlignment(textHorizontalAlignment.Right);
      t.SetJustificationType(textJustificationType.Right);
    } else {
      t.SetAnchor(inkEAnchor.TopLeft);
    }
    // Until the game has laid it out: our own line count (TextWidth.reds), usually right.
    let guessed = SamuraiOSTextWidth.Lines(text, font, w);
    let estimate = Cast<Float>(Max(ArraySize(guessed), 1)) * SamuraiOSMetrics.LineH(font);
    this.Push(box, x, estimate, gap, w, t);
    return box;
  }

  // Opens at block k's top (as far as the content goes), or at the end, and stays there while the
  // blocks settle, until it is scrolled.
  public final func KeepAtBlock(k: Int32) -> Void { this.m_anchor = k; this.ShowAnchor(); }
  public final func KeepAtEnd() -> Void { this.m_anchor = -2; this.ShowAnchor(); }
  public final func BlockCount() -> Int32 { return ArraySize(this.m_blocks); }

  private final func Push(block: ref<inkWidget>, x: Float, h: Float, gap: Float, w: Float, text: ref<inkText>) -> Void {
    block.SetAnchor(inkEAnchor.TopLeft);
    block.SetMargin(inkMargin(x, this.m_stackH, 0.0, 0.0));
    if IsDefined(text) { block.SetSize(w, h); }
    ArrayPush(this.m_blocks, block);
    ArrayPush(this.m_blockX, x);
    ArrayPush(this.m_blockH, h);
    ArrayPush(this.m_blockGap, gap);
    ArrayPush(this.m_blockW, w);
    ArrayPush(this.m_texts, text);
    ArrayPush(this.m_measured, !IsDefined(text));
    ArrayPush(this.m_lastRead, -1.0);
    this.m_stackH += h + gap;
    this.Resize(this.m_stackH);
    if IsDefined(text) && !this.m_measuring {
      this.m_measuring = true;
      this.m_reads = 0;
      this.ScheduleMeasure();
    }
  }

  private final func ScheduleMeasure() -> Void {
    let callback = new SamuraiOSScrollMeasure();
    callback.scroller = this;
    GameInstance.GetDelaySystem(GetGameInstance()).DelayCallback(callback, 0.03, false);
  }

  // The wrapped texts' real heights (their desired size once laid out): a height counts when two
  // reads in a row agree (the first frame can still report the old box). Places the blocks again
  // if any changed; tries for about a second, then keeps the estimates (and says so).
  public final func Measure() -> Void {
    this.m_reads += 1;
    if this.m_reads == 1 { this.m_estimateH = this.m_stackH; this.m_biggest = 0.0; }
    let changed = false;
    let waiting = 0;
    let i = 0;
    while i < ArraySize(this.m_blocks) {
      if !this.m_measured[i] {
        let t = this.m_texts[i];
        if !IsDefined(t) {
          this.m_measured[i] = true;
        } else {
          let d = t.GetDesiredSize();
          if d.Y >= 1.0 && AbsF(d.Y - this.m_lastRead[i]) < 0.5 {
            this.m_measured[i] = true;
            let change = AbsF(d.Y - this.m_blockH[i]);
            if change > this.m_biggest { this.m_biggest = change; }
            if change >= 0.5 { this.m_blockH[i] = d.Y; changed = true; }
          } else {
            this.m_lastRead[i] = d.Y;
            waiting += 1;
          }
        }
      }
      i += 1;
    }
    if changed { this.Restack(); }
    if waiting > 0 && this.m_reads < 30 { this.ScheduleMeasure(); return; }
    this.m_measuring = false;
    this.m_wanted = -1.0;
    if waiting > 0 {
      SamuraiOSLog.Warn("scroll: " + this.m_zone + ": " + ToString(waiting) + " text(s) never reported a height; their estimates stay");
    }
    // One line per settling: how far our own count was off (it also shows whether the game's
    // line spacing is LineH, 1.3 x the font, as the estimate takes it).
    SamuraiOSLog.Info("scroll: " + this.m_zone + ": texts measured in " + ToString(this.m_reads) + " read(s): "
      + FloatToStringPrec(this.m_estimateH, 0) + " tall by our count, " + FloatToStringPrec(this.m_stackH, 0)
      + " by the game's (one text changed by up to " + FloatToStringPrec(this.m_biggest, 0) + ")");
  }

  // Every block placed again from the top, the content sized to them, the anchor kept, the app told.
  private final func Restack() -> Void {
    let y = 0.0;
    let i = 0;
    while i < ArraySize(this.m_blocks) {
      let b = this.m_blocks[i];
      if IsDefined(b) {
        b.SetMargin(inkMargin(this.m_blockX[i], y, 0.0, 0.0));
        if IsDefined(this.m_texts[i]) { b.SetSize(this.m_blockW[i], this.m_blockH[i]); }
      }
      y += this.m_blockH[i] + this.m_blockGap[i];
      i += 1;
    }
    this.m_stackH = y;
    this.Resize(y);
    let app = this.m_listener;
    if IsDefined(app) { app.OnScrollerChanged(this.m_zone); }
  }

  // The content `h` tall (at least the view); the view kept where it was, or at the anchor.
  private final func Resize(h: Float) -> Void {
    this.m_contentH = MaxF(h, this.m_viewH);
    let content = this.content;
    if IsDefined(content) { content.SetSize(this.m_viewW, this.m_contentH); }
    if this.m_anchor != -1 { this.ShowAnchor(); }
    else if this.m_measuring && this.m_wanted >= 0.0 { this.Show(this.m_wanted); }
    else { this.Show(this.m_offset); }
  }

  private final func ShowAnchor() -> Void {
    if this.m_anchor == -2 { this.Show(this.MaxOffset()); return; }
    if this.m_anchor < 0 || this.m_anchor >= ArraySize(this.m_blocks) { return; }
    let top = 0.0;
    let i = 0;
    while i < this.m_anchor { top += this.m_blockH[i] + this.m_blockGap[i]; i += 1; }
    this.Show(top);
  }

  // Moves the content to `offset` (clamped), and the bar with it.
  private final func Show(offset: Float) -> Void {
    this.m_offset = ClampF(offset, 0.0, this.MaxOffset());
    let content = this.content;
    if IsDefined(content) { SamuraiOSUi.Place(content, 0.0, -this.m_offset); }
    let bar = this.m_bar;
    if !IsDefined(bar) { return; }
    let max = this.MaxOffset();
    bar.SetVisible(max > 0.5);
    if max <= 0.5 { return; }
    let barW = MaxF(3.0 * SamuraiOSStyle.Pixel(), 2.0);
    let barH = MaxF(this.m_viewH * this.m_viewH / this.m_contentH, this.m_viewH * 0.08);
    bar.SetSize(barW, barH);
    SamuraiOSUi.Place(bar, this.m_viewW - barW, (this.m_viewH - barH) * this.m_offset / max);
  }

  // The finger moved `dy` units down (the content follows it): true if it moved at all, so a
  // glide stops at either end.
  public final func Drag(dy: Float) -> Bool {
    let before = this.m_offset;
    this.SetOffset(this.m_offset - dy);
    return AbsF(this.m_offset - before) > 0.01;
  }
}

// ---------------------------------------------------------------- a scroller's place and arrows
// What an app keeps about one of its scrollers (one class since 2026-12-24; the grid below,
// Messages, Email and the Journal each had it written out): how far down it is, so a redraw
// leaves it there, and its up / down arrows, greyed at the ends.
public class SamuraiOSScrollPane extends IScriptable {
  private let m_zone: String;
  private let m_scroller: ref<SamuraiOSScroller>;
  private let m_offset: Float;   // screen units down; an app may keep a "where it opens" of its own in it (-1)
  private let m_up: wref<inkWidget>;
  private let m_down: wref<inkWidget>;

  // The screen was wiped: its scroller and arrows went with it. The place is kept.
  public final func Clear() -> Void {
    this.m_scroller = null;
    this.m_up = null;
    this.m_down = null;
  }
  public final func Hold(zone: String, scroller: ref<SamuraiOSScroller>) -> Void {
    this.m_zone = zone;
    this.m_scroller = scroller;
  }

  public final func Offset() -> Float { return this.m_offset; }
  // Where the next Apply puts it.
  public final func SetStart(offset: Float) -> Void { this.m_offset = offset; }
  // That place moved just as far as it takes to show a row, in a view `viewH` tall.
  public final func Reveal(top: Float, height: Float, viewH: Float) -> Void {
    if top < this.m_offset { this.m_offset = top; }
    if top + height > this.m_offset + viewH { this.m_offset = top + height - viewH; }
  }
  // The scroller put at the kept place (then clamped to what the list is now).
  public final func Apply() -> Void {
    let s = this.m_scroller;
    if !IsDefined(s) { return; }
    s.SetOffset(this.m_offset);
    this.m_offset = s.Offset();
  }

  // Its arrows; both grey when there is nothing to scroll.
  public final func Arrows(up: ref<inkWidget>, down: ref<inkWidget>) -> Void {
    this.m_up = up;
    this.m_down = down;
    if IsDefined(this.m_scroller) { this.Changed(); return; }
    SamuraiOSUi.SetEnabled(up, false);
    SamuraiOSUi.SetEnabled(down, false);
  }

  // An arrow: up (-1) to the top, down (1) to the bottom (2026-12-18; until then a view, or a few
  // lines, at a time); nothing is redrawn.
  public final func Jump(direction: Int32) -> Void {
    let s = this.m_scroller;
    if !IsDefined(s) { return; }
    s.SetOffset(s.Offset() + Cast<Float>(direction) * SamuraiOSScroller.All());
    this.Changed();
  }

  // A finger drag on `zone` (SamuraiOSApp.OnTouchScroll): true if this is its scroller and it
  // moved, so a glide stops at either end.
  public final func Drag(zone: String, dy: Float) -> Bool {
    let s = this.m_scroller;
    if !IsDefined(s) || !Equals(zone, this.m_zone) { return false; }
    let moved = s.Drag(dy);
    if moved { this.Changed(); }
    return moved;
  }

  // It moved, or its length changed (OnScrollerChanged): the place and the arrows follow.
  public final func Changed() -> Void {
    let s = this.m_scroller;
    if !IsDefined(s) { return; }
    this.m_offset = s.Offset();
    SamuraiOSUi.SetEnabled(this.m_up, !s.AtTop());
    SamuraiOSUi.SetEnabled(this.m_down, !s.AtBottom());
  }
}

// ---------------------------------------------------------------- an app that is a list and a text
// MESSAGES, EMAIL and the JOURNAL: a list on the left, what is open in it on the right, both
// scrolling (one base since 2026-12-24). The list's arrows are the presses page_prev and
// page_next, the text's scroll_up and scroll_down.
public abstract class SamuraiOSSplitApp extends SamuraiOSApp {
  protected let m_shell: wref<SamuraiOSShell>;   // set in Build
  private let m_listPane: ref<SamuraiOSScrollPane>;
  private let m_textPane: ref<SamuraiOSScrollPane>;

  protected final func ListPane() -> ref<SamuraiOSScrollPane> {
    if !IsDefined(this.m_listPane) { this.m_listPane = new SamuraiOSScrollPane(); }
    return this.m_listPane;
  }
  protected final func TextPane() -> ref<SamuraiOSScrollPane> {
    if !IsDefined(this.m_textPane) { this.m_textPane = new SamuraiOSScrollPane(); }
    return this.m_textPane;
  }

  // Draws the app's screen again.
  protected final func Rebuild() -> Void {
    let shell = this.m_shell;
    if IsDefined(shell) { shell.RebuildCurrent(); }
  }

  // A small button; not live = disabled (35%, not pressable).
  protected final func SmallButton(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, name: String, label: String,
    x: Float, y: Float, w: Float, h: Float, live: Bool) -> ref<inkWidget> {
    let b = SamuraiOSUi.SmallButton(shell, screen, name, label, shell.Metrics().Font(70.0), x, y, w, h);
    SamuraiOSUi.SetEnabled(b, live);
    return b;
  }

  // The list's arrows at the two ends of its footer; the list's panel is at x, `w` wide, with `inner` padding.
  public static func ListArrowW(m: ref<SamuraiOSMetrics>) -> Float { return m.U(140.0); }
  protected final func ListArrows(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, x: Float, w: Float, inner: Float,
    footY: Float, h: Float) -> Void {
    let arrowW = SamuraiOSSplitApp.ListArrowW(shell.Metrics());
    let prefix = "samuraios/" + this.Id() + "/";
    this.ListPane().Arrows(
      this.SmallButton(screen, shell, prefix + "page_prev", "@up", x + inner, footY, arrowW, h, true),
      this.SmallButton(screen, shell, prefix + "page_next", "@down", x + w - inner - arrowW, footY, arrowW, h, true));
  }

  // The text's arrows, one above the other at x: the first's top at `top`, the second's at `lower`.
  protected final func TextArrows(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, x: Float, top: Float, lower: Float,
    w: Float, h: Float) -> Void {
    let prefix = "samuraios/" + this.Id() + "/";
    this.TextPane().Arrows(
      this.SmallButton(screen, shell, prefix + "scroll_up", "@up", x, top, w, h, true),
      this.SmallButton(screen, shell, prefix + "scroll_down", "@down", x, lower, w, h, true));
  }

  // True if `action` was one of the four arrows.
  protected final func ScrollPress(action: String) -> Bool {
    if Equals(action, "page_prev") { this.ListPane().Jump(-1); return true; }
    if Equals(action, "page_next") { this.ListPane().Jump(1); return true; }
    if Equals(action, "scroll_up") { this.TextPane().Jump(-1); return true; }
    if Equals(action, "scroll_down") { this.TextPane().Jump(1); return true; }
    return false;
  }

  public func OnTouchScroll(zone: String, dy: Float) -> Bool {
    return this.ListPane().Drag(zone, dy) || this.TextPane().Drag(zone, dy);
  }
}

// ---------------------------------------------------------------- scrolling grid
// An app's items as framed tiles in a scroller (2026-12-16): Phone's contacts, Vehicles and
// Radio's stations. It replaced the paged grid (one page of tiles with "< PAGE n/N >" under
// it), and the two copies of its fitting that Phone and Vehicles had when they first scrolled.
// The app draws each tile through the SamuraiOSApp grid hooks (GridCount, GridTileName,
// GridBuildTile), as it did for the paged grid.
//
// FITTING. If every item fits in the area with each tile at least minWidth (design size) wide,
// they all show, centred, and nothing scrolls: in as many columns as keep the tiles within 15%
// of the biggest that would fit, so the grid fills the width (a page did much the same).
// If not, the list takes the area's whole height and scrolls: across, as many columns as
// keep each tile at least minWidth wide; down, as many rows as the height holds, the last one
// cut by the frame (that cut is what says there is more below). Tiles keep their shape
// (aspect = width / height) and whole screen pixels.
//
// ARROWS. Only when it scrolls, in a slim column on the area's right, up at the top and down at
// the bottom: the finger does most of the scrolling, so they keep little room (2026-12-16, after
// the first test: on Phone and Vehicles the arrows' row under the grid took room the tiles
// wanted). They are named samuraios/<appId>/page_prev and .../page_next and jump to the top or
// the bottom (until 2026-12-18 they moved the whole rows in view): the app's OnPress calls
// Arrow(-1) or Arrow(1).
public class SamuraiOSScrollGrid extends IScriptable {
  private let m_pane: ref<SamuraiOSScrollPane>;
  private let m_placed: Bool;     // false until the opening position is picked

  // The next Build() picks the opening position again (call when the app closes).
  public final func Reset() -> Void {
    this.m_placed = false;
    if IsDefined(this.m_pane) { this.m_pane.Clear(); }
  }

  // focus: an item to open with in view (the first time), or -1.
  public final func Build(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, app: ref<SamuraiOSApp>, zone: String,
    x: Float, y: Float, w: Float, h: Float, aspect: Float, minWidth: Float, focus: Int32) -> Void {
    if !IsDefined(this.m_pane) { this.m_pane = new SamuraiOSScrollPane(); }
    let pane = this.m_pane;
    pane.Clear();
    let count = app.GridCount();
    if count == 0 { return; }
    let m = shell.Metrics();
    let gapRatio = 0.08;
    let minW = m.U(minWidth);

    // Everything in view: first the biggest tiles that let every row fit; then the most columns
    // whose tiles are no more than 15% smaller than those. Filling the width matters more than
    // a little tile size (2026-12-16, first test: 6 wide vehicle tiles came out 2 across and 3
    // down, the biggest by about 9%, with empty bands beside them; 3 across and 2 down, as the
    // paged grid had them, looks right). A few contacts stay a big 2 x 2: 4 across would be a
    // third smaller.
    let columns = 0;
    let biggest = 0.0;
    let c = 1;
    while c <= count {
      let fitW = SamuraiOSScrollGrid.FitWidth(c, count, w, h, aspect, gapRatio);
      if fitW >= minW && fitW > biggest { biggest = fitW; }
      c += 1;
    }
    let bestW = 0.0;
    c = 1;
    while c <= count {
      let fitW = SamuraiOSScrollGrid.FitWidth(c, count, w, h, aspect, gapRatio);
      if biggest > 0.0 && fitW >= minW && fitW >= biggest * 0.85 { bestW = fitW; columns = c; }
      c += 1;
    }
    let scrolls = columns == 0;
    let arrowW = m.U(180.0);
    let arrowH = MinF(m.U(360.0), h * 0.3);
    let listW = w;
    if scrolls {
      // More than fits: as many columns as keep the tiles at least minW wide, beside the arrows.
      listW = w - arrowW - m.U(40.0);
      columns = 1;
      c = 2;
      while c <= count {
        if listW / (Cast<Float>(c) + Cast<Float>(c - 1) * gapRatio) >= minW { columns = c; }
        c += 1;
      }
      // At least one whole row in view.
      bestW = MinF(listW / (Cast<Float>(columns) + Cast<Float>(columns - 1) * gapRatio), aspect * h);
    }
    let tileW = SamuraiOSStyle.SnapDown(bestW);
    let tileH = SamuraiOSStyle.SnapDown(bestW / aspect);
    let gapX = MaxF(SamuraiOSStyle.Snap(tileW * gapRatio), SamuraiOSStyle.Pixel());
    let gapY = MaxF(SamuraiOSStyle.Snap(tileH * gapRatio), SamuraiOSStyle.Pixel());
    let allRows = (count + columns - 1) / columns;
    let gridW = Cast<Float>(columns) * tileW + Cast<Float>(columns - 1) * gapX;
    let contentH = Cast<Float>(allRows) * tileH + Cast<Float>(allRows - 1) * gapY;
    let viewH = contentH;
    let viewY = SamuraiOSStyle.Snap(y + (h - contentH) / 2.0);
    if scrolls { viewH = h; viewY = y; }
    let viewX = SamuraiOSStyle.Snap(x + (listW - gridW) / 2.0);
    // Half a gap wider on the right, so the scroller's bar runs beside the last column instead
    // of over its outline.
    let scroller = SamuraiOSScroller.Make(screen, zone, viewX, viewY, gridW + gapX / 2.0, viewH, contentH);
    pane.Hold(zone, scroller);
    let into = scroller.content;
    if !IsDefined(into) { return; }

    let i = 0;
    while i < count {
      let tile = SamuraiOSUi.Tile(shell, into, app.GridTileName(i), tileW, tileH);
      tile.SetAnchor(inkEAnchor.TopLeft);
      tile.SetMargin(inkMargin(Cast<Float>(i % columns) * (tileW + gapX), Cast<Float>(i / columns) * (tileH + gapY), 0.0, 0.0));
      app.GridBuildTile(tile, i, tileW, tileH, shell);
      i += 1;
    }

    // Where it opens: at the top, or with the focus item's row at the top of the view. After
    // that, wherever it was scrolled to.
    if !this.m_placed {
      this.m_placed = true;
      pane.SetStart(focus >= 0 && focus < count ? Cast<Float>(focus / columns) * (tileH + gapY) : 0.0);
    }
    pane.Apply();

    if scrolls {
      let arrowX = x + w - arrowW;
      pane.Arrows(
        SamuraiOSUi.ArrowButton(shell, screen, "samuraios/" + app.Id() + "/page_prev", "up", arrowX, y, arrowW, arrowH),
        SamuraiOSUi.ArrowButton(shell, screen, "samuraios/" + app.Id() + "/page_next", "down", arrowX, y + h - arrowH, arrowW, arrowH));
    }
  }

  // The tile width when `count` tiles sit in `columns` columns and every row fits in w x h.
  private static func FitWidth(columns: Int32, count: Int32, w: Float, h: Float, aspect: Float, gapRatio: Float) -> Float {
    let rows = (count + columns - 1) / columns;
    return MinF(w / (Cast<Float>(columns) + Cast<Float>(columns - 1) * gapRatio),
      aspect * h / (Cast<Float>(rows) + Cast<Float>(rows - 1) * gapRatio));
  }

  // An arrow (-1 up, 1 down), and a finger drag on the zone `zone`: true if it moved.
  public final func Arrow(direction: Int32) -> Void {
    if IsDefined(this.m_pane) { this.m_pane.Jump(direction); }
  }
  public final func Drag(zone: String, dy: Float) -> Bool {
    return IsDefined(this.m_pane) && this.m_pane.Drag(zone, dy);
  }
}

// ---------------------------------------------------------------- an app that is a grid and a panel
// PHONE, RADIO and VEHICLES (one base since 2026-12-24; each had its own copy): tiles on the left
// two thirds (the grid above), a panel about the chosen one on the right, and a Refresh() once a
// second while the app is open. The app gives the tiles (GridCount and the rest) and the panel.

public class SamuraiOSGridTick extends DelayCallback {
  public let app: wref<SamuraiOSGridApp>;

  public func Call() -> Void {
    let app = this.app;
    if IsDefined(app) { app.Tick(); }
  }
}

public abstract class SamuraiOSGridApp extends SamuraiOSApp {
  protected let m_grid: ref<SamuraiOSScrollGrid>;
  private let m_open: Bool;
  private let m_timer: DelayID;
  private let m_timerSet: Bool;

  // Shows what is so now, on the tiles and in the panel already there; no redraw.
  public func Refresh() -> Void {}
  // Each second while open, just before that second's Refresh.
  public func EverySecond() -> Void {}

  public final func Tick() -> Void {
    this.m_timerSet = false;
    if !this.m_open { return; }
    this.EverySecond();
    this.Refresh();
    this.Schedule();
  }

  private final func Schedule() -> Void {
    let callback = new SamuraiOSGridTick();
    callback.app = this;
    this.m_timer = GameInstance.GetDelaySystem(GetGameInstance()).DelayCallback(callback, 1.0, false);
    this.m_timerSet = true;
  }

  // An app with more to do on opening or closing does it and calls super's.
  public func OnOpen(shell: ref<SamuraiOSShell>) -> Void {
    this.m_open = true;
    if !this.m_timerSet { this.Schedule(); }
  }

  public func OnClose() -> Void {
    this.m_open = false;
    if IsDefined(this.m_grid) { this.m_grid.Reset(); }   // next time, the opening position is picked again
    if this.m_timerSet {
      GameInstance.GetDelaySystem(GetGameInstance()).CancelCallback(this.m_timer);
      this.m_timerSet = false;
    }
  }

  // Where the tiles and the panel go (x, y, width, height): side by side on a wide screen, the
  // panel on top on a tall one.
  protected final func Places(shell: ref<SamuraiOSShell>, out grid: Vector4, out panel: Vector4) -> Void {
    let m = shell.Metrics();
    let area = shell.AppArea();
    let pad = m.U(80.0);
    if area.X > area.Y * 1.2 {
      let panelW = area.X / 3.0 - pad;
      let h = area.Y - 2.0 * pad;
      let gridW = area.X - panelW - 3.0 * pad;
      grid = new Vector4(pad, pad, gridW, h);
      panel = new Vector4(pad + gridW + pad, pad, panelW, h);
    } else {
      let w = area.X - 2.0 * pad;
      let panelH = MinF(area.Y * 0.42, m.U(1000.0));
      let gridY = pad + panelH + pad;
      grid = new Vector4(pad, gridY, w, area.Y - gridY - pad);
      panel = new Vector4(pad, pad, w, panelH);
    }
  }

  // The tiles, in the place `at`; the rest as SamuraiOSScrollGrid.Build.
  protected final func BuildTiles(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, zone: String, at: Vector4,
    aspect: Float, minWidth: Float, focus: Int32) -> Void {
    if !IsDefined(this.m_grid) { this.m_grid = new SamuraiOSScrollGrid(); }
    this.m_grid.Build(screen, shell, this, zone, at.X, at.Y, at.Z, at.W, aspect, minWidth, focus);
  }

  // The grid's arrows (page_prev, page_next): true if `action` was one of them.
  protected final func GridArrow(action: String) -> Bool {
    let up = Equals(action, "page_prev");
    if !up && !Equals(action, "page_next") { return false; }
    if IsDefined(this.m_grid) { this.m_grid.Arrow(up ? -1 : 1); }
    return true;
  }

  // A finger drag (2026-12-16): the grid takes the drags on its zone.
  public func OnTouchScroll(zone: String, dy: Float) -> Bool {
    return IsDefined(this.m_grid) && this.m_grid.Drag(zone, dy);
  }
}
