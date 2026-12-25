// SamuraiOS NOTIFICATION SHADE (2026-12-18): the notifications (Notices.reds), newest first,
// pulled down over whatever is on the screen by a tap on the top bar's right end (the clock and
// the count beside it: SamuraiOSShell.BuildBar), put back by another tap there. A tap on a row
// opens what it is about (Messages at the conversation, Email at the mail, Phone at the caller for a missed
// call, the MAP for a crime) and takes it off the shade; CLEAR ALL takes them all off. The list scrolls by touch.
//
// It is the top bar pulled down: the bar's colour, the bar's red line at its foot, the whole
// screen tall. While it is down the screen under it is hidden (SamuraiOSShell.ToggleShade), so a touch can't
// reach a button of the app behind it; HOME, an app opened, or the tablet put away put it back up.
// The design was the user's: a phone's shade, tapped open from the clock.
//
// THE SWIPE (2026-12-23): a finger that goes down from the bar pulls it down, one that goes up from
// its bottom edge pushes it up, and it follows the finger (the touch half: modules\os\touch.lua; the
// shell's: SamuraiOSShell.ShadeStart). While it moves, the screen under it shows below it.

module SamuraiOS.Core
import SamuraiOS.Log.*

public class SamuraiOSShade extends IScriptable {
  private let m_root: wref<inkCanvas>;
  private let m_scroller: ref<SamuraiOSScroller>;
  private let m_shown: array<ref<SamuraiOSNotice>>;   // the rows, in their order
  private let m_version: Int32;                        // the notices' version it was drawn from
  private let m_offset: Float;                         // how far the list is scrolled, kept on a redraw
  private let m_part: Float;                           // how far down it is, 0 to 1
  private let m_top: Float;                            // its place all the way down, and its height
  private let m_height: Float;

  public final func IsOpen() -> Bool { return IsDefined(this.m_root); }

  // Drawn afresh at the top of the list (opening it), `part` of the way down.
  public final func Open(shell: ref<SamuraiOSShell>, frame: ref<inkCanvas>, m: ref<SamuraiOSMetrics>, part: Float) -> Void {
    this.m_offset = 0.0;
    this.m_part = part;
    this.Draw(shell, frame, m);
  }

  public final func Rows() -> Int32 { return ArraySize(this.m_shown); }

  // Moved to `part` of the way down: 0 hidden behind the bar, 1 all the way.
  public final func SetPart(part: Float) -> Void {
    this.m_part = ClampF(part, 0.0, 1.0);
    let root = this.m_root;
    if IsDefined(root) { SamuraiOSUi.Place(root, 0.0, this.m_top - (1.0 - this.m_part) * this.m_height); }
  }

  public final func Close() -> Void {
    this.Wipe();
    this.m_scroller = null;
  }

  // What is drawn goes, and its rows.
  private final func Wipe() -> Void {
    let root = this.m_root;
    if IsDefined(root) {
      let parent = root.GetParentWidget() as inkCompoundWidget;
      if IsDefined(parent) { parent.RemoveChild(root); }
    }
    this.m_root = null;
    ArrayClear(this.m_shown);
  }

  // Drawn again if the notices changed (the shell's watch tick), where it was scrolled to.
  public final func Refresh(shell: ref<SamuraiOSShell>, frame: ref<inkCanvas>, m: ref<SamuraiOSMetrics>) -> Void {
    if !this.IsOpen() { return; }
    let notices = SamuraiOSNotices.Get();
    if !IsDefined(notices) || notices.Version() == this.m_version { return; }
    let s = this.m_scroller;
    if IsDefined(s) { this.m_offset = s.Offset(); }
    this.Draw(shell, frame, m);
  }

  // A finger drags the list (SamuraiOSShell.TouchScroll, zone "shade").
  public final func Drag(dy: Float) -> Bool {
    let s = this.m_scroller;
    if !IsDefined(s) { return false; }
    let moved = s.Drag(dy);
    this.m_offset = s.Offset();
    return moved;
  }

  // samuraios/shade/<action>: "clear", or "open/<the notice's key>" (not the row's number: a press
  // runs a moment after the tap, and a new notice may have moved the rows by then).
  public final func OnPress(action: String, shell: ref<SamuraiOSShell>) -> Void {
    let notices = SamuraiOSNotices.Get();
    if !IsDefined(notices) { return; }
    if Equals(action, "clear") {
      notices.ClearAll();
      shell.RefreshShade();
      return;
    }
    let open = "open/";
    if StrBeginsWith(action, open) {
      let key = StrAfterFirst(action, open);
      let n: ref<SamuraiOSNotice>;
      for each in notices.Newest() { if Equals(each.key, key) { n = each; } }
      if !IsDefined(n) { return; }
      SamuraiOSLog.Info("shade: open " + n.kind + " from '" + n.title + "' (" + n.app + (StrLen(n.target) > 0 ? " at " + n.target : "") + ")"
        + (n.texts > 1 ? ", " + ToString(n.texts) + " texts" : ""));
      notices.DoneRow(n);
      shell.CloseShade();
      if StrLen(n.target) > 0 { shell.OpenAppAt(n.app, n.target); } else { shell.OpenApp(n.app); }
    }
  }

  // A row's small red line: when it came, and what the icon alone doesn't say.
  private static func When(n: ref<SamuraiOSNotice>, today: Int32) -> String {
    let when = n.Time();
    let ago = today - n.day;
    if ago == 1 { when += ", YESTERDAY"; }
    if ago > 1 { when += ", " + ToString(ago) + " DAYS AGO"; }
    // The phone's icon alone doesn't say the call was missed.
    if Equals(n.kind, "call") { when = "MISSED // " + when; }
    // Nor does the MAP's who is asking.
    if Equals(n.kind, "crime") { when = "NCPD // " + when; }
    // Several texts from one conversation are one row, its newest (Notices.reds).
    if n.texts > 1 { when = ToString(n.texts) + " NEW // " + when; }
    return when;
  }

  // The app's icon in a filled square, `size` wide, `inner` from the row's corner; no outline (the
  // user's pick, 2026-12-18: the row has one).
  private static func IconBlock(row: ref<inkCanvas>, app: ref<SamuraiOSApp>, inner: Float, size: Float) -> Void {
    let block = new inkCanvas();
    block.SetAnchor(inkEAnchor.TopLeft);
    block.SetSize(SamuraiOSStyle.Snap(size), SamuraiOSStyle.Snap(size));
    block.SetInteractive(false);
    block.Reparent(row);
    let fill = new inkRectangle();
    SamuraiOSStyle.Fill(fill);
    fill.SetTintColor(SamuraiOSStyle.Background());
    fill.SetInteractive(false);
    fill.Reparent(block);
    SamuraiOSUi.Place(block, inner, inner);
    if !IsDefined(app) { return; }
    let k = block.GetWidth();
    let image = SamuraiOSShell.AppIcon(block, app, k * 0.45, k * 0.70, k * 0.60, k / 2.0, k / 2.0, k * 0.55);
    if IsDefined(image) { return; }
    let letter = SamuraiOSStyle.Text(block, app.Letter(), Max(RoundF(k * 0.45), 8), SamuraiOSStyle.Accent());
    letter.SetAnchor(inkEAnchor.Centered);
    letter.SetAnchorPoint(0.5, 0.5);
  }

  private final func Draw(shell: ref<SamuraiOSShell>, frame: ref<inkCanvas>, m: ref<SamuraiOSMetrics>) -> Void {
    this.Wipe();
    let notices = SamuraiOSNotices.Get();
    if IsDefined(notices) {
      this.m_shown = notices.Rows();
      this.m_version = notices.Version();
    }
    let top = m.BarHeight();
    let w = m.width;
    let h = m.height - top;
    let root = new inkCanvas();
    root.SetName(n"samuraios_shade");
    root.SetSize(w, h);
    root.SetInteractive(true);
    root.Reparent(frame);
    this.m_root = root;
    this.m_top = top;
    this.m_height = h;
    this.SetPart(this.m_part);
    // The bar pulled down (the user's note, 2026-12-18): the bar's colour, and the bar's thin red
    // line at its foot (the bar's own is hidden meanwhile: SamuraiOSShell.ToggleShade).
    let bg = new inkRectangle();
    SamuraiOSStyle.Fill(bg);
    bg.SetTintColor(SamuraiOSStyle.Bar());
    bg.SetInteractive(true);
    bg.Reparent(root);
    // A little above the bottom edge, as the bar's line (1 screen pixel, 0.6 opacity): at the edge
    // itself it never showed (anchored to the bottom; placed 1 px, then 2 px opaque, up from it,
    // 2026-12-18/19), though a ruler's mark there did; not worked out why. Raised at the user's
    // suggestion.
    let foot = new inkRectangle();
    foot.SetAnchor(inkEAnchor.TopLeft);
    foot.SetSize(w, SamuraiOSStyle.Pixel());
    foot.SetTintColor(SamuraiOSStyle.BarLine());
    foot.SetInteractive(false);
    foot.Reparent(root);
    SamuraiOSUi.Place(foot, 0.0, h - m.U(40.0));

    // The head: NOTIFICATIONS // n on the left, CLEAR ALL on the right.
    let pad = m.U(80.0);
    let headFont = m.Font(100.0);
    let headH = SamuraiOSMetrics.LineH(headFont) + m.U(40.0);
    let count = ArraySize(this.m_shown);
    let head = SamuraiOSStyle.Text(root, count > 0 ? "NOTIFICATIONS // " + ToString(count) : "NOTIFICATIONS", headFont, SamuraiOSStyle.Label());
    SamuraiOSUi.Place(head, pad, pad + m.U(20.0));
    let clearW = m.U(640.0);
    let clear = SamuraiOSUi.SmallButton(shell, root, "samuraios/shade/clear", "CLEAR ALL", m.Font(90.0), w - pad - clearW, pad, clearW, headH);
    SamuraiOSUi.SetEnabled(clear, count > 0);

    let listTop = pad + headH + m.U(40.0);
    let listW = w - 2.0 * pad;
    let listH = h - listTop - pad;
    if count == 0 {
      // Nothing left: a quiet word, as a phone says it (the user's note, 2026-12-18), in the
      // middle of the space the list would have.
      let none = SamuraiOSStyle.Text(root, "All done, V!", m.Font(85.0), new HDRColor(0.85, 0.95, 0.96, 0.75));
      none.SetAnchor(inkEAnchor.TopCenter);
      none.SetAnchorPoint(0.5, 0.5);
      none.SetHorizontalAlignment(textHorizontalAlignment.Center);
      none.SetMargin(inkMargin(0.0, listTop + listH / 2.0, 0.0, 0.0));
      this.m_scroller = null;
      return;
    }
    let scroller = SamuraiOSScroller.Make(root, "shade", pad, listTop, listW, listH, 0.0);
    this.m_scroller = scroller;
    let into = scroller.content;
    if !IsDefined(into) { return; }
    // A row: the app's icon in a block on the left (the user's note, 2026-12-18: it says what
    // kind); beside it when (small, red), who (cyan; a missed call yellow), the text (one line,
    // cut to fit).
    let timeFont = m.Font(70.0);
    let titleFont = m.Font(100.0);
    let previewFont = m.Font(90.0);
    let inner = m.U(40.0);
    let rowW = listW - m.U(30.0);   // room for the scroller's bar on the right
    let rowH = SamuraiOSMetrics.LineH(timeFont) + SamuraiOSMetrics.LineH(titleFont) + SamuraiOSMetrics.LineH(previewFont) + 2.0 * inner;
    let block = rowH - 2.0 * inner;
    let textX = inner + block + inner;
    let textW = rowW - textX - inner;
    // An earlier day says so (texts unread since then come back after a load, with their times).
    let today = GameTime.Days(SamuraiOSNotice.Now());
    let i = 0;
    while i < count {
      let n = this.m_shown[i];
      let row = SamuraiOSUi.Button(shell, into, "samuraios/shade/open/" + n.key, rowW, rowH);
      SamuraiOSShade.IconBlock(row, shell.AppFor(n.app), inner, block);
      let timeText = SamuraiOSStyle.Text(row, SamuraiOSShade.When(n, today), timeFont, SamuraiOSStyle.Label());
      SamuraiOSUi.Place(timeText, textX, inner);
      let title = SamuraiOSStyle.OneLine(row, n.title, titleFont, Equals(n.kind, "call") ? SamuraiOSStyle.Highlight() : SamuraiOSStyle.Accent(), textW);
      title.SetAnchor(inkEAnchor.TopLeft);
      title.SetMargin(inkMargin(textX, inner + SamuraiOSMetrics.LineH(timeFont), 0.0, 0.0));
      if StrLen(n.preview) > 0 {
        let preview = SamuraiOSStyle.OneLine(row, StrReplaceAll(n.preview, "\n", " "), previewFont, SamuraiOSStyle.Body(), textW);
        preview.SetAnchor(inkEAnchor.TopLeft);
        preview.SetMargin(inkMargin(textX, inner + SamuraiOSMetrics.LineH(timeFont) + SamuraiOSMetrics.LineH(titleFont), 0.0, 0.0));
      }
      scroller.Add(row, 0.0, rowH, m.U(30.0));
      i += 1;
    }
    scroller.SetOffset(this.m_offset);
  }
}
