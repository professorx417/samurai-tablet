// SamuraiOS Settings app: the player's own SamuraiOS settings (kept by Prefs.reds and the CET
// companion's modules\os\settings.lua, the same in every save).
//
//   TEXT SIZE         small / normal / large / extra large: every text on the tablet
//   SELECTION COLOUR  the line of a selected tile or row (yellow by default)
//   CLOCK             24-hour / 12-hour, for every time shown
//   NOW PLAYING BAR   the playing station under the bar (2026-12-24); off gives the apps that room
//   TAP SOUND         the click on every press
//   VIBRATION         the left hand's buzz for calls and texts
//   A/V SYNC          ON DEMAND (TV): the show voices early or late, in tenths of a second
//   RESET             all of them back to the defaults
//
// Every change applies at once: the whole screen is drawn again with it (the shell's
// ApplyPrefs), this app included, so the new text size can be judged right here.
//
// LAYOUT. One row per setting: its name (and a short line under it) on the left, its choices
// as buttons on the right; the current choice has the selected outline. Rows are sized for
// their text (SamuraiOSMetrics.T), so at the larger sizes fewer rows fit and the list pages
// (arrows at the bottom right).

module SamuraiOS.Settings
import SamuraiOS.Core.*
import SamuraiOS.Log.*

public class SamuraiOSSettingsApp extends SamuraiOSApp {
  private let m_page: Int32;
  private let m_pages: Int32;

  public func Id() -> String { return "settings"; }
  public func Title() -> String { return "SETTINGS"; }
  public func Letter() -> String { return "S"; }
  public func SetIcon(image: ref<inkImage>) -> Bool {
    // The game's cog (map-pin icons; the VR port's menu uses it for its settings).
    image.SetAtlasResource(r"base\\gameplay\\gui\\common\\icons\\mappin_icons.inkatlas");
    image.SetTexturePart(n"cog");
    return true;
  }
  // Measured off the texture by the VR port's menu (its GLYPH table: cog).
  public func IconCell() -> Vector2 { return new Vector2(64.0, 64.0); }
  public func IconBox() -> Vector4 { return new Vector4(21.0, 18.0, 42.0, 39.0); }
  public func IconCentre() -> Vector2 { return new Vector2(31.5, 28.4); }   // its ink's centre (2026-12-16)

  // ---- the rows

  public static func RowCount() -> Int32 { return 7; }

  private final func RowName(row: Int32) -> String {
    switch row {
      case 0: return "TEXT SIZE";
      case 1: return "SELECTION COLOUR";
      case 2: return "CLOCK";
      case 3: return "NOW PLAYING BAR";
      case 4: return "TAP SOUND";
      case 5: return "VIBRATION";
      default: return "A/V SYNC";
    }
  }

  private final func RowHint(row: Int32, prefs: ref<SamuraiOSPrefs>) -> String {
    switch row {
      case 0: return "All text on the tablet";
      case 1: return "Tiles and rows: " + SamuraiOSPrefs.ColourName(IsDefined(prefs) ? prefs.SelectColourIndex() : 0);
      case 2: return "Every time the tablet shows";
      case 3: return "The radio station, under the bar";
      case 4: return "A click on every press";
      case 5: return "Left hand, for calls and texts";
      default: return "TV shows: voices early (+) or late (-), seconds";
    }
  }

  // The choices of a row of buttons (the colour row draws swatches instead): their labels,
  // their actions, and which one is current.
  private final func Choices(row: Int32, prefs: ref<SamuraiOSPrefs>, out labels: array<String>, out actions: array<String>) -> Int32 {
    let current = 0;
    switch row {
      case 0:
        let i = 0;
        for step in SamuraiOSPrefs.TextSteps() {
          ArrayPush(labels, SamuraiOSPrefs.TextStepName(step));
          ArrayPush(actions, "text/" + ToString(step));
          if IsDefined(prefs) && prefs.TextStep() == step { current = i; }
          i += 1;
        }
        break;
      case 2:
        ArrayPush(labels, "24-HOUR"); ArrayPush(actions, "clock/24");
        ArrayPush(labels, "12-HOUR"); ArrayPush(actions, "clock/12");
        current = IsDefined(prefs) && prefs.IsClock12() ? 1 : 0;
        break;
      case 3:
        ArrayPush(labels, "ON"); ArrayPush(actions, "radio/on");
        ArrayPush(labels, "OFF"); ArrayPush(actions, "radio/off");
        current = SamuraiOSPrefs.RadioBar() ? 0 : 1;
        break;
      case 4:
        ArrayPush(labels, "ON"); ArrayPush(actions, "tap/on");
        ArrayPush(labels, "OFF"); ArrayPush(actions, "tap/off");
        current = IsDefined(prefs) && prefs.IsQuietTaps() ? 1 : 0;
        break;
      case 5:
        ArrayPush(labels, "ON"); ArrayPush(actions, "buzz/on");
        ArrayPush(labels, "OFF"); ArrayPush(actions, "buzz/off");
        current = IsDefined(prefs) && prefs.IsNoBuzz() ? 1 : 0;
        break;
      default:
        let k = 0;
        for tenths in SamuraiOSPrefs.AvSyncSteps() {
          ArrayPush(labels, SamuraiOSPrefs.AvSyncName(tenths));
          ArrayPush(actions, "sync/" + ToString(tenths));
          if SamuraiOSPrefs.AvSync() == tenths { current = k; }
          k += 1;
        }
        break;
    }
    return current;
  }

  // ---- building

  public func Build(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>) -> Void {
    let m = shell.Metrics();
    let area = shell.AppArea();
    let prefs = SamuraiOSPrefs.Get();
    let pad = m.U(60.0);
    let panel = SamuraiOSUi.Panel(screen, area.X - 2.0 * pad, area.Y - 2.0 * pad, SamuraiOSStyle.Label());
    SamuraiOSUi.Place(panel, pad, pad);
    let pw = panel.GetWidth();
    let ph = panel.GetHeight();
    let inner = m.U(50.0);

    let headFont = m.Font(70.0);
    let head = SamuraiOSStyle.Text(panel, "SAMURAI-OS SETTINGS // CHANGES APPLY AT ONCE", headFont, SamuraiOSStyle.Label());
    SamuraiOSUi.Place(head, inner, inner);

    // Sizes from the text: a row holds a name line and a hint line on the left, and buttons
    // as tall as the row on the right.
    let font = m.Font(85.0);
    let hintFont = m.Font(62.0);
    let rowH = SamuraiOSStyle.Snap(MaxF(m.T(210.0), SamuraiOSMetrics.LineH(font) + SamuraiOSMetrics.LineH(hintFont) + m.U(30.0)));
    let gap = SamuraiOSStyle.Snap(m.U(22.5));
    let listTop = SamuraiOSStyle.Snap(inner + SamuraiOSMetrics.LineH(headFont) + m.U(40.0));
    let footH = SamuraiOSStyle.Snap(SamuraiOSMetrics.LineH(font) + m.U(60.0));
    let footY = SamuraiOSStyle.Snap(ph - inner - footH);
    let fit = Max(FloorF((footY - m.U(30.0) - listTop + gap) / (rowH + gap)), 1);
    let count = SamuraiOSSettingsApp.RowCount();
    this.m_pages = (count + fit - 1) / fit;
    this.m_page = Clamp(this.m_page, 0, this.m_pages - 1);

    let w = pw - 2.0 * inner;
    let y = listTop;
    let row = this.m_page * fit;
    while row < count && row < (this.m_page + 1) * fit {
      this.Row(panel, shell, prefs, row, inner, y, w, rowH, font, hintFont);
      y += rowH + gap;
      row += 1;
    }

    // Footer: RESET on the left; the page arrows and "n / N" on the right when it pages.
    let resetW = SamuraiOSStyle.Snap(MaxF(m.U(900.0), SamuraiOSSettingsApp.TextWidth("RESET TO DEFAULTS", font) + m.U(120.0)));
    this.TextButton(panel, shell, "samuraios/settings/reset", "RESET TO DEFAULTS", inner, footY, resetW, footH, font, false);
    if this.m_pages > 1 {
      let arrowW = SamuraiOSStyle.Snap(m.U(220.0));
      let right = pw - inner;
      let next = this.ArrowButton(panel, shell, "samuraios/settings/page_next", true, right - arrowW, footY, arrowW, footH);
      SamuraiOSUi.SetEnabled(next, this.m_page < this.m_pages - 1);
      let label = SamuraiOSStyle.Text(panel, "PAGE " + ToString(this.m_page + 1) + " / " + ToString(this.m_pages), font, SamuraiOSStyle.Label());
      label.SetAnchor(inkEAnchor.TopLeft);
      label.SetAnchorPoint(1.0, 0.5);
      label.SetMargin(inkMargin(right - arrowW - m.U(50.0), footY + footH / 2.0, 0.0, 0.0));
      let labelW = SamuraiOSSettingsApp.TextWidth("PAGE 0 / 0", font);
      let prev = this.ArrowButton(panel, shell, "samuraios/settings/page_prev", false,
        right - arrowW - m.U(100.0) - labelW - arrowW, footY, arrowW, footH);
      SamuraiOSUi.SetEnabled(prev, this.m_page > 0);
    }
  }

  // About how wide a line of capitals is at this font (Rajdhani: about 0.55 of the font size
  // per capital, a little over its measured average so an estimate is never short).
  public static func TextWidth(text: String, font: Int32) -> Float {
    return Cast<Float>(StrLen(text)) * Cast<Float>(font) * 0.55;
  }

  private final func Row(panel: ref<inkCanvas>, shell: ref<SamuraiOSShell>, prefs: ref<SamuraiOSPrefs>, row: Int32,
    x: Float, y: Float, w: Float, h: Float, font: Int32, hintFont: Int32) -> Void {
    let m = shell.Metrics();
    // Left: the name and its hint, as one block centred in the row's height.
    let nameW = SamuraiOSSettingsApp.TextWidth("SELECTION COLOUR", font) + m.U(60.0);
    let labelW = SamuraiOSStyle.Snap(MinF(MaxF(w * 0.32, nameW), w * 0.45));
    let blockH = SamuraiOSMetrics.LineH(font) + SamuraiOSMetrics.LineH(hintFont);
    let top = y + (h - blockH) / 2.0;
    let name = SamuraiOSStyle.OneLine(panel, this.RowName(row), font, SamuraiOSStyle.Accent(), labelW - m.U(30.0));
    name.SetAnchor(inkEAnchor.TopLeft);
    name.SetMargin(inkMargin(x, top, 0.0, 0.0));
    let hint = SamuraiOSStyle.OneLine(panel, this.RowHint(row, prefs), hintFont, SamuraiOSStyle.Dim(), labelW - m.U(30.0));
    hint.SetAnchor(inkEAnchor.TopLeft);
    hint.SetMargin(inkMargin(x, top + SamuraiOSMetrics.LineH(font), 0.0, 0.0));

    let optX = x + labelW;
    let optW = w - labelW;
    let gap = SamuraiOSStyle.Snap(m.U(40.0));
    if row == 1 {
      this.Swatches(panel, shell, prefs, optX, y, optW, h, gap);
      return;
    }
    let labels: array<String>;
    let actions: array<String>;
    let current = this.Choices(row, prefs, labels, actions);
    let n = ArraySize(labels);
    let bw = SamuraiOSStyle.SnapDown(MinF((optW - Cast<Float>(n - 1) * gap) / Cast<Float>(n), m.T(640.0)));
    let i = 0;
    while i < n {
      this.TextButton(panel, shell, "samuraios/settings/" + actions[i], labels[i], optX + Cast<Float>(i) * (bw + gap), y, bw, h,
        font, i == current);
      i += 1;
    }
  }

  // The colour row: one square swatch per colour; the current one outlined in itself.
  private final func Swatches(panel: ref<inkCanvas>, shell: ref<SamuraiOSShell>, prefs: ref<SamuraiOSPrefs>,
    x: Float, y: Float, w: Float, h: Float, gap: Float) -> Void {
    let n = SamuraiOSPrefs.ColourCount();
    let size = SamuraiOSStyle.SnapDown(MinF(h, (w - Cast<Float>(n - 1) * gap) / Cast<Float>(n)));
    let top = y + (h - size) / 2.0;
    let current = IsDefined(prefs) ? prefs.SelectColourIndex() : 0;
    let i = 0;
    while i < n {
      let b = SamuraiOSUi.Button(shell, panel, "samuraios/settings/colour/" + ToString(i), size, size);
      SamuraiOSUi.Place(b, x + Cast<Float>(i) * (size + gap), top);
      let swatch = new inkRectangle();
      swatch.SetAnchor(inkEAnchor.Centered);
      swatch.SetAnchorPoint(0.5, 0.5);
      swatch.SetSize(SamuraiOSStyle.Snap(size * 0.56), SamuraiOSStyle.Snap(size * 0.56));
      swatch.SetTintColor(SamuraiOSPrefs.Colour(i));
      swatch.SetInteractive(false);
      swatch.Reparent(b);
      if i == current { SamuraiOSUi.RowSelected(b, size, size); }
      i += 1;
    }
  }

  // A button with a centred text label; `current` gives it the selected outline. The label
  // shrinks only if it would not fit the button at this font.
  private final func TextButton(parent: ref<inkCanvas>, shell: ref<SamuraiOSShell>, name: String, label: String,
    x: Float, y: Float, w: Float, h: Float, font: Int32, current: Bool) -> ref<inkCanvas> {
    let m = shell.Metrics();
    let b = SamuraiOSUi.Button(shell, parent, name, w, h);
    SamuraiOSUi.Place(b, x, y);
    if current { SamuraiOSUi.RowSelected(b, w, h); }
    let room = w - m.U(50.0);
    let size = font;
    let need = SamuraiOSSettingsApp.TextWidth(label, font);
    if need > room && need > 0.0 { size = Max(FloorF(Cast<Float>(font) * room / need), 8); }
    let t = SamuraiOSStyle.Text(b, label, size, current ? SamuraiOSStyle.Selected() : SamuraiOSStyle.Accent());
    SamuraiOSStyle.Centre(t);
    return b;
  }

  private final func ArrowButton(parent: ref<inkCanvas>, shell: ref<SamuraiOSShell>, name: String, pointsRight: Bool,
    x: Float, y: Float, w: Float, h: Float) -> ref<inkCanvas> {
    return SamuraiOSUi.ArrowButton(shell, parent, name, pointsRight ? "right" : "left", x, y, w, h);
  }

  // ---- presses

  public func OnPress(action: String, shell: ref<SamuraiOSShell>) -> Void {
    if Equals(action, "page_prev") { this.m_page = Max(this.m_page - 1, 0); shell.RebuildCurrent(); return; }
    if Equals(action, "page_next") { this.m_page = Min(this.m_page + 1, this.m_pages - 1); shell.RebuildCurrent(); return; }
    let prefs = SamuraiOSPrefs.Get();
    if !IsDefined(prefs) { SamuraiOSLog.Warn("settings: the settings system is missing"); return; }
    if StrBeginsWith(action, "text/") { prefs.SetTextStep(StringToInt(StrAfterFirst(action, "text/"))); }
    else if StrBeginsWith(action, "colour/") { prefs.SetSelectColour(StringToInt(StrAfterFirst(action, "colour/"))); }
    else if Equals(action, "clock/24") { prefs.SetClock12(false); }
    else if Equals(action, "clock/12") { prefs.SetClock12(true); }
    else if Equals(action, "radio/on") { prefs.SetNoRadioBar(false); }
    else if Equals(action, "radio/off") { prefs.SetNoRadioBar(true); }
    else if Equals(action, "tap/on") { prefs.SetQuietTaps(false); }
    else if Equals(action, "tap/off") { prefs.SetQuietTaps(true); }
    else if Equals(action, "buzz/on") { prefs.SetNoBuzz(false); }
    else if Equals(action, "buzz/off") { prefs.SetNoBuzz(true); }
    else if StrBeginsWith(action, "sync/") { prefs.SetAvSync(StringToInt(StrAfterFirst(action, "sync/"))); }
    else if Equals(action, "reset") { prefs.Reset(); }
    else { return; }
    // Drawn again at once with the new settings (this app reopens on the same page).
    shell.ApplyPrefs();
  }
}
