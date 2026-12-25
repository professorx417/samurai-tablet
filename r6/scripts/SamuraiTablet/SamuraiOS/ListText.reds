// The text of a list's row: a name broken into lines by words, and one line or more of smaller text
// under it. The Journal's jobs, the threads of Messages and the inbox of Email are laid out with
// these, so the three lists look alike (2026-12-23).
//
// THE SPACING goes by the ink, not the font's line boxes, so more rows fit: in the raj font (its
// line box is 1.3 x the size) capitals reach from about 0.28 to 0.93 of the size, tails to 1.1
// (held against a headset capture, 2026-12-23: right within a pixel of it, 5 units).

module SamuraiOS.TextWidth

public abstract class SamuraiOSListText extends IScriptable {
  public static func InkTop() -> Float { return 0.28; }
  public static func LinePitch() -> Float { return 1.12; }   // a line to the next
  public static func InkMiddle() -> Float { return 0.62; }   // the middle of a line's capitals

  // A name on at most two lines, broken by words; a longer one's rest is on the second line, for
  // OneLine to cut with "(...)".
  public static func TwoLines(text: String, font: Int32, w: Float) -> array<String> {
    let lines = SamuraiOSTextWidth.Lines(text, font, w);
    let out: array<String>;
    let i = 0;
    while i < ArraySize(lines) {
      if i < 2 { ArrayPush(out, lines[i]); } else { out[1] = out[1] + " " + lines[i]; }
      i += 1;
    }
    if ArraySize(out) == 0 { ArrayPush(out, ""); }   // always a first line
    return out;
  }

  // The height of a row's ink, from the name's capitals to the last line's foot.
  public static func InkH(lines: Int32, font: Int32, under: Int32, underFont: Int32) -> Float {
    let name = Cast<Float>(font);
    let above = Cast<Float>(lines) * SamuraiOSListText.LinePitch() * name - SamuraiOSListText.InkTop() * name;
    if under > 0 {
      return above + (1.05 + Cast<Float>(under - 1) * SamuraiOSListText.LinePitch()) * Cast<Float>(underFont);
    }
    return above - 0.12 * name;
  }

  // Where the first line's box starts, from the row's top, with that ink centred in the row.
  public static func Top(h: Float, inkH: Float, font: Int32) -> Float {
    return (h - inkH) / 2.0 - SamuraiOSListText.InkTop() * Cast<Float>(font);
  }
}
