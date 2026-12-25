// SamuraiOS KEYBOARD (2026-12-22): keys on the glass, four rows, ten keys wide (about 3 cm each).
//
// The app makes one (Make), hands it its "key/..." presses (Press) and gets back what to do: a letter
// or a few to type, or one of the named actions below. SHIFT (for one letter) and the two pages of
// signs are the keyboard's own business.
//
// A key's button is named "<prefix>key/<which>". SamuraiOSShell.Press sends such a press on at once
// (every other button waits 0.12 s and ignores presses meanwhile: fast typing would lose letters), and
// NO KEY IS EVER LOGGED, there or in touch.lua: a log would hold what was typed.

module SamuraiOS.Keyboard
import SamuraiOS.Core.*

public class SamuraiOSKeyboard extends IScriptable {
  private let m_root: wref<inkCanvas>;
  private let m_keys: array<wref<inkText>>;   // the 26 changing keys' labels, row by row
  private let m_layerLabel: wref<inkText>;
  private let m_shiftLabel: wref<inkText>;
  private let m_goLabel: wref<inkText>;
  private let m_page: Int32;                  // 0 letters, 1 and 2 signs
  private let m_shift: Bool;

  // What Press returns besides letters.
  public static func Backspace() -> String { return "<backspace>"; }
  public static func Go() -> String { return "<go>"; }
  public static func Hide() -> String { return "<hide>"; }

  private static func Gap() -> Float { return 3.0 * SamuraiOSStyle.Pixel(); }
  private static func KeyHeight() -> Float { return 26.0 * SamuraiOSStyle.Pixel(); }
  public static func Height() -> Float {
    return 4.0 * SamuraiOSKeyboard.KeyHeight() + 5.0 * SamuraiOSKeyboard.Gap();
  }

  // The 26 changing keys: 10, 9 and 7 a row.
  private static func Signs(page: Int32) -> String {
    if page == 1 { return "1234567890@#$&*()'\"-+=:,!?"; }
    if page == 2 { return "1234567890_~%^|<>{}[]\\`;,."; }
    return "qwertyuiopasdfghjklzxcvbnm";
  }

  // `prefix`: the app's button prefix, e.g. "samuraios/net/". Hidden until Show.
  public static func Make(shell: ref<SamuraiOSShell>, parent: ref<inkCompoundWidget>, prefix: String,
    x: Float, y: Float, w: Float) -> ref<SamuraiOSKeyboard> {
    let k = new SamuraiOSKeyboard();
    let root = new inkCanvas();
    root.SetSize(w, SamuraiOSKeyboard.Height());
    root.SetInteractive(false);
    root.Reparent(parent);
    SamuraiOSUi.Place(root, x, y);
    let back = new inkRectangle();
    back.SetSize(w, SamuraiOSKeyboard.Height());
    back.SetTintColor(SamuraiOSStyle.Bar());
    back.SetInteractive(false);
    back.Reparent(root);
    k.m_root = root;

    let gap = SamuraiOSKeyboard.Gap();
    let step = SamuraiOSKeyboard.KeyHeight() + gap;
    let unit = (w - gap) / 10.0;   // a key and its gap
    let i = 0;
    while i < 26 {
      let row = i < 10 ? 0 : (i < 19 ? 1 : 2);
      let col = Cast<Float>(i < 10 ? i : (i < 19 ? i - 10 : i - 19));
      let start = row == 0 ? 0.0 : (row == 1 ? 0.5 : 1.5);
      let key = k.Key(shell, prefix, ToString(i), "", start + col, 1.0, unit, gap + Cast<Float>(row) * step);
      ArrayPush(k.m_keys, key.GetWidget(n"label") as inkText);
      i += 1;
    }
    let y2 = gap + 2.0 * step;
    let y3 = gap + 3.0 * step;
    let shift = k.Key(shell, prefix, "shift", "SHIFT", 0.0, 1.5, unit, y2);
    k.m_shiftLabel = shift.GetWidget(n"label") as inkText;
    k.Key(shell, prefix, "backspace", "DEL", 8.5, 1.5, unit, y2);
    let layer = k.Key(shell, prefix, "layer", "?123", 0.0, 1.5, unit, y3);
    k.m_layerLabel = layer.GetWidget(n"label") as inkText;
    k.Key(shell, prefix, "slash", "/", 1.5, 1.0, unit, y3);
    k.Key(shell, prefix, "space", "SPACE", 2.5, 3.0, unit, y3);
    k.Key(shell, prefix, "dot", ".", 5.5, 1.0, unit, y3);
    k.Key(shell, prefix, "com", ".com", 6.5, 1.0, unit, y3);
    let go = k.Key(shell, prefix, "go", "GO", 7.5, 1.5, unit, y3);
    k.m_goLabel = go.GetWidget(n"label") as inkText;
    k.Key(shell, prefix, "hide", "HIDE", 9.0, 1.0, unit, y3);
    k.Label();
    root.SetVisible(false);
    return k;
  }

  // Returns the button, not its label: a function that returns a weak reference (GetWidget's) as a strong
  // one CRASHES the game when a caller ignores the result (2026-12-22, the DEL key).
  private final func Key(shell: ref<SamuraiOSShell>, prefix: String, which: String, label: String,
    at: Float, wide: Float, unit: Float, y: Float) -> ref<inkCanvas> {
    let gap = SamuraiOSKeyboard.Gap();
    let left = SamuraiOSStyle.Snap(gap + at * unit);
    let right = SamuraiOSStyle.Snap(gap + (at + wide) * unit) - gap;
    let single = StrLen(label) <= 1;
    return SamuraiOSUi.LabelButton(shell, this.m_root, prefix + "key/" + which, label,
      shell.Metrics().Font(single ? 120.0 : 80.0), left, y, right - left, SamuraiOSKeyboard.KeyHeight());
  }

  private final func Label() -> Void {
    let signs = SamuraiOSKeyboard.Signs(this.m_page);
    let i = 0;
    while i < ArraySize(this.m_keys) {
      let t = this.m_keys[i];
      if IsDefined(t) { t.SetText(this.Sign(signs, i)); }
      i += 1;
    }
    let layer = this.m_layerLabel;
    if IsDefined(layer) { layer.SetText(this.m_page == 0 ? "?123" : "ABC"); }
    let shift = this.m_shiftLabel;
    if IsDefined(shift) {
      shift.SetText(this.m_page == 0 ? "SHIFT" : (this.m_page == 1 ? "MORE" : "?123"));
      shift.SetTintColor(this.m_page == 0 && this.m_shift ? SamuraiOSStyle.Highlight() : SamuraiOSStyle.Accent());
    }
  }
  private final func Sign(signs: String, i: Int32) -> String {
    let s = StrMid(signs, i, 1);
    return this.m_page == 0 && this.m_shift ? StrUpper(s) : s;
  }

  // `go`: the GO key's word.
  public final func Show(go: String) -> Void {
    this.m_page = 0;
    this.m_shift = false;
    this.Label();
    let word = this.m_goLabel;
    if IsDefined(word) { word.SetText(go); }
    let root = this.m_root;
    if IsDefined(root) { root.SetVisible(true); }
  }
  public final func Close() -> Void {
    let root = this.m_root;
    if IsDefined(root) { root.SetVisible(false); }
  }

  // The key `which` was pressed (its name after "key/"): what to type, a named action, or "".
  public final func Press(which: String) -> String {
    if Equals(which, "shift") {
      if this.m_page == 0 { this.m_shift = !this.m_shift; } else { this.m_page = 3 - this.m_page; }
      this.Label();
      return "";
    }
    if Equals(which, "layer") {
      this.m_page = this.m_page == 0 ? 1 : 0;
      this.m_shift = false;
      this.Label();
      return "";
    }
    if Equals(which, "backspace") { return SamuraiOSKeyboard.Backspace(); }
    if Equals(which, "go") { return SamuraiOSKeyboard.Go(); }
    if Equals(which, "hide") { return SamuraiOSKeyboard.Hide(); }
    if Equals(which, "space") { return " "; }
    if Equals(which, "slash") { return "/"; }
    if Equals(which, "dot") { return "."; }
    if Equals(which, "com") { return ".com"; }
    let i = StringToInt(which, -1);
    if i < 0 || i > 25 { return ""; }
    let typed = this.Sign(SamuraiOSKeyboard.Signs(this.m_page), i);
    if this.m_shift { this.m_shift = false; this.Label(); }
    return typed;
  }
}
