// Text widths of SamuraiOS's font (2026-12-16), so lines are broken where the game's engine
// breaks them instead of at a guessed average. GENERATED from tools\font\raj-medium-widths.json
// (Rajdhani Medium, raj-medium.fnt, read from its own TrueType advance widths; no kerning in
// that font, so a line is as wide as the sum of its characters). Widths are shares of the font
// size, so one table serves every size. Characters not listed count as 0.53 (the capitals'
// average); a game language that swaps the font (Russian, Asian) is not covered.
//
// To regenerate: read the JSON's "widths" (keys = characters) and rewrite this file's two
// tables; the ASCII one is indexed by the character's place in Ascii().

module SamuraiOS.TextWidth

public abstract class SamuraiOSTextWidth extends IScriptable {
  // Printable ASCII, 32 (space) to 126 (~), in order.
  public static func Ascii() -> String { return " !\"#$%&'()*+,-./0123456789:;<=>?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\]^_`abcdefghijklmnopqrstuvwxyz{|}~"; }

  // The width of one ASCII character, by its place in Ascii().
  public static func AsciiWidth(i: Int32) -> Float {
    switch i {
      case 0: return 0.254;
      case 1: return 0.237;
      case 2: return 0.337;
      case 3: return 0.675;
      case 4: return 0.511;
      case 5: return 0.724;
      case 6: return 0.603;
      case 7: return 0.186;
      case 8: return 0.290;
      case 9: return 0.290;
      case 10: return 0.404;
      case 11: return 0.535;
      case 12: return 0.194;
      case 13: return 0.312;
      case 14: return 0.194;
      case 15: return 0.400;
      case 16: return 0.520;
      case 17: return 0.322;
      case 18: return 0.482;
      case 19: return 0.500;
      case 20: return 0.526;
      case 21: return 0.489;
      case 22: return 0.505;
      case 23: return 0.395;
      case 24: return 0.526;
      case 25: return 0.505;
      case 26: return 0.194;
      case 27: return 0.194;
      case 28: return 0.528;
      case 29: return 0.542;
      case 30: return 0.542;
      case 31: return 0.471;
      case 32: return 0.751;
      case 33: return 0.540;
      case 34: return 0.549;
      case 35: return 0.541;
      case 36: return 0.556;
      case 37: return 0.480;
      case 38: return 0.457;
      case 39: return 0.541;
      case 40: return 0.572;
      case 41: return 0.241;
      case 42: return 0.505;
      case 43: return 0.538;
      case 44: return 0.451;
      case 45: return 0.705;
      case 46: return 0.581;
      case 47: return 0.553;
      case 48: return 0.526;
      case 49: return 0.560;
      case 50: return 0.537;
      case 51: return 0.555;
      case 52: return 0.427;
      case 53: return 0.554;
      case 54: return 0.506;
      case 55: return 0.797;
      case 56: return 0.514;
      case 57: return 0.500;
      case 58: return 0.493;
      case 59: return 0.297;
      case 60: return 0.400;
      case 61: return 0.297;
      case 62: return 0.479;
      case 63: return 0.372;
      case 64: return 0.277;
      case 65: return 0.507;
      case 66: return 0.510;
      case 67: return 0.399;
      case 68: return 0.510;
      case 69: return 0.492;
      case 70: return 0.318;
      case 71: return 0.510;
      case 72: return 0.512;
      case 73: return 0.221;
      case 74: return 0.221;
      case 75: return 0.443;
      case 76: return 0.221;
      case 77: return 0.777;
      case 78: return 0.512;
      case 79: return 0.500;
      case 80: return 0.510;
      case 81: return 0.507;
      case 82: return 0.323;
      case 83: return 0.433;
      case 84: return 0.349;
      case 85: return 0.512;
      case 86: return 0.431;
      case 87: return 0.686;
      case 88: return 0.427;
      case 89: return 0.463;
      case 90: return 0.418;
      case 91: return 0.303;
      case 92: return 0.214;
      case 93: return 0.303;
      case 94: return 0.535;
    }
    return 0.53;
  }

  // One character (a one-character string): its width as a share of the font size.
  public static func Char(ch: String) -> Float {
    let i = StrFindFirst(SamuraiOSTextWidth.Ascii(), ch);
    if i >= 0 && StrLen(ch) == 1 { return SamuraiOSTextWidth.AsciiWidth(i); }
    if Equals(ch, "’") { return 0.181; }
    if Equals(ch, "‘") { return 0.181; }
    if Equals(ch, "“") { return 0.334; }
    if Equals(ch, "”") { return 0.334; }
    if Equals(ch, "–") { return 0.405; }
    if Equals(ch, "—") { return 0.565; }
    if Equals(ch, "…") { return 0.596; }
    if Equals(ch, "€") { return 0.530; }
    if Equals(ch, "¥") { return 0.512; }
    if Equals(ch, " ") { return 0.254; }
    if Equals(ch, "•") { return 0.279; }
    if Equals(ch, "é") { return 0.492; }
    if Equals(ch, "è") { return 0.492; }
    if Equals(ch, "à") { return 0.507; }
    if Equals(ch, "á") { return 0.507; }
    if Equals(ch, "ó") { return 0.500; }
    if Equals(ch, "ö") { return 0.500; }
    if Equals(ch, "ü") { return 0.512; }
    if Equals(ch, "ä") { return 0.507; }
    if Equals(ch, "ñ") { return 0.512; }
    if Equals(ch, "ç") { return 0.399; }
    if Equals(ch, "í") { return 0.220; }
    if Equals(ch, "É") { return 0.480; }
    return 0.53;
  }

  // The character starting at byte `k` of `text`: one byte for ASCII, else the whole UTF-8
  // sequence. The game's string functions count BYTES (font probe, 2026-12-16: StrLen of
  // e-acute + right quote is 5, UnicodeLength 2, StrMid(s, 0, 1) one byte), so an accented letter
  // or a curly quote is 2 or 3 pieces to StrMid. The sequence grows while it stays one character
  // to UnicodeLength (the bytes that continue a character don't start a new one).
  public static func CharAt(text: String, k: Int32) -> String {
    let one = StrMid(text, k, 1);
    if StrFindFirst(SamuraiOSTextWidth.Ascii(), one) >= 0 { return one; }
    let n = StrLen(text);
    let len = 1;
    while len < 4 && k + len < n && UnicodeLength(StrMid(text, k, len + 1)) == 1 { len += 1; }
    return StrMid(text, k, len);
  }

  // Its width on the screen at font size `font`: each character's advance times the size, rounded
  // to whole units. The font probe (2026-12-16, size 90) matched the game's drawn widths to about
  // 1%: 40 x "i" drew 800 (0.221 x 90 = 19.9 each, 20 here), 40 x "W" drew 2840 (71.7 each, but
  // 71 drawn, 72 here), mixed sentences within a unit. So the game snaps each letter to whole
  // units by a rule not known (19.9 up, 71.7 down: probably the font's hinting); plain rounding
  // is close, and errs wide on wide letters, the safe side.
  public static func Width(text: String, font: Int32) -> Float {
    let size = Cast<Float>(font);
    let total = 0;
    let n = StrLen(text);
    let k = 0;
    while k < n {
      let ch = SamuraiOSTextWidth.CharAt(text, k);
      total += RoundF(SamuraiOSTextWidth.Char(ch) * size);
      k += Max(StrLen(ch), 1);
    }
    return Cast<Float>(total);
  }

  // `text` broken into lines no wider than `w` at font size `font`, at spaces, keeping its own
  // line breaks (a word wider than a whole line gets a line of its own; the text widget cuts it
  // with "(...)"). This replaces the old guess of 0.45 x the font size per character
  // (a count of characters per line), which broke lines up to 15% early: the line
  // breaks now land where the game's own wrapping puts them, give or take the margin.
  // THE MARGIN: 3% (2026-12-17; it was 1%). The letters' widths are exact, but the game snaps
  // them to its pixels as it draws, by a rule not pinned down (19.9 drew as 20, 71.7 as 71), so a
  // line can draw wider than measured: one did by more than 1% and was cut with "(...)" (the
  // Journal's Phantom Liberty text). Long text is now wrapped by the game itself (Scroll.reds
  // THE STACK); this is for short text whose line count decides a layout (titles, two-line
  // rows), and for the estimate of a long text's height before the game reports it.
  public static func Lines(text: String, font: Int32, w: Float) -> array<String> {
    let lines: array<String>;
    let room = w * 0.97;
    let space = SamuraiOSTextWidth.Width(" ", font);
    for para in StrSplit(StrReplaceAll(text, "\r", ""), "\n") {
      let line = "";
      let lineW = 0.0;
      for word in StrSplit(para, " ") {
        if StrLen(word) > 0 {
          let wordW = SamuraiOSTextWidth.Width(word, font);
          if StrLen(line) == 0 {
            line = word;
            lineW = wordW;
          } else {
            if lineW + space + wordW <= room {
              line = line + " " + word;
              lineW += space + wordW;
            } else {
              ArrayPush(lines, line);
              line = word;
              lineW = wordW;
            }
          }
        }
      }
      ArrayPush(lines, line);   // an empty paragraph keeps its empty line
    }
    // Trailing empty lines dropped, one line always kept.
    while ArraySize(lines) > 1 && StrLen(lines[ArraySize(lines) - 1]) == 0 { ArrayPop(lines); }
    return lines;
  }
}
