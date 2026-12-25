using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;

// A shape in screen pixels: a rectangle with optional 45-degree corner cuts (notches),
// a left-side indent and a right-side jog. D() is the step distance to the outside:
// below 0 outside, 0..t-1 the outline, t and up the fill.
public class PxShape {
  public int X, Y, W, H, TL, TR, BR, BL, IndL, IndA, IndB, JogR, JogA, JogB;
  public PxShape(int x, int y, int w, int h) { X = x; Y = y; W = w; H = h; }
  static int Dep(int depth, int a, int b, int j) {
    int o = Math.Max(0, Math.Max(a - j, j - b));
    return Math.Max(0, depth - o);
  }
  public int D(int i, int j) {
    int d = Math.Min(Math.Min(i, j), Math.Min(W - 1 - i, H - 1 - j));
    if (BR > 0) d = Math.Min(d, (W - 1 - i) + (H - 1 - j) - BR);
    if (TR > 0) d = Math.Min(d, (W - 1 - i) + j - TR);
    if (BL > 0) d = Math.Min(d, i + (H - 1 - j) - BL);
    if (TL > 0) d = Math.Min(d, i + j - TL);
    if (IndL > 0) d = Math.Min(d, i - Dep(IndL, IndA, IndB, j));
    if (JogR > 0) d = Math.Min(d, (W - 1 - i) - Dep(JogR, JogA, JogB, j));
    return d;
  }
}

public class PxCanvas {
  public Bitmap B; public int W, H; public Color Bg;
  public List<object[]> Labels = new List<object[]>();
  public static string Family = "Bahnschrift SemiCondensed";

  public PxCanvas(int w, int h, Color bg) {
    W = w; H = h; Bg = bg;
    B = new Bitmap(w, h, PixelFormat.Format32bppArgb);
    using (Graphics g = Graphics.FromImage(B)) g.Clear(bg);
  }
  public void Set(int x, int y, Color c) { if (x >= 0 && y >= 0 && x < W && y < H) B.SetPixel(x, y, c); }
  public void Rect(int x, int y, int w, int h, Color c) {
    for (int j = 0; j < h; j++) for (int i = 0; i < w; i++) Set(x + i, y + j, c);
  }
  public void Shape(PxShape s, int t, Color line, Color fill) {
    for (int j = 0; j < s.H; j++) for (int i = 0; i < s.W; i++) {
      int d = s.D(i, j);
      if (d < 0) continue;
      if (d < t) Set(s.X + i, s.Y + j, line);
      else if (fill.A > 0) Set(s.X + i, s.Y + j, fill);
    }
  }
  // A sheet piece: white, shaped by alpha (the game tints it). outline = only the line
  // (0 <= D < t); otherwise the whole inside (D >= 0), the fill that goes under the line.
  public void Mask(PxShape s, int t, bool outline) {
    Color white = Color.FromArgb(255, 255, 255, 255);
    for (int j = 0; j < s.H; j++) for (int i = 0; i < s.W; i++) {
      int d = s.D(i, j);
      if (d < 0) continue;
      if (!outline || d < t) Set(s.X + i, s.Y + j, white);
    }
  }

  // The game's equipped_accent: stripes parallel to the cut, inside the cut-off corner.
  public void CornerStripes(PxShape s, Color c) {
    for (int j = 0; j < s.H; j++) for (int i = 0; i < s.W; i++) {
      int k = (s.W - 1 - i) + (s.H - 1 - j);
      if (k <= s.BR - 4 && k % 3 == 0) Set(s.X + i, s.Y + j, c);
    }
  }
  public void Fade(int x, int y, int w, int h, double a) {
    for (int j = 0; j < h; j++) for (int i = 0; i < w; i++) {
      int px = x + i, py = y + j;
      if (px < 0 || py < 0 || px >= W || py >= H) continue;
      Color p = B.GetPixel(px, py);
      B.SetPixel(px, py, Color.FromArgb(255,
        (int)(Bg.R + (p.R - Bg.R) * a), (int)(Bg.G + (p.G - Bg.G) * a), (int)(Bg.B + (p.B - Bg.B) * a)));
    }
  }
  public void Text(string s, float x, float y, float w, float h, float size, Color c, int align, bool bold) {
    using (Graphics g = Graphics.FromImage(B)) {
      g.TextRenderingHint = TextRenderingHint.AntiAlias;
      FontFamily fam;
      try { fam = new FontFamily(Family); } catch { fam = new FontFamily("Bahnschrift"); }
      using (Font f = new Font(fam, size, bold ? FontStyle.Bold : FontStyle.Regular, GraphicsUnit.Pixel))
      using (SolidBrush br = new SolidBrush(c))
      using (StringFormat sf = new StringFormat()) {
        sf.Alignment = align == 0 ? StringAlignment.Near : (align == 1 ? StringAlignment.Center : StringAlignment.Far);
        sf.LineAlignment = StringAlignment.Center;
        sf.FormatFlags = StringFormatFlags.NoWrap;
        g.DrawString(s, f, br, new RectangleF(x, y, w, h), sf);
      }
    }
  }
  public void Label(int x, int y, string s) { Labels.Add(new object[] { x, y, s }); }

  // ---- today, simulated: a vector shape in layout units (3840 x 2160) with a line t units
  // thick, kept the way the tablet keeps it: one sample at each pixel's centre (7.5k + 3.75).
  public void SimShape(double x, double y, double w, double h, double n, double t, Color line, Color fill) {
    int x0 = (int)Math.Floor(x / 7.5), x1 = (int)Math.Ceiling((x + w) / 7.5);
    int y0 = (int)Math.Floor(y / 7.5), y1 = (int)Math.Ceiling((y + h) / 7.5);
    for (int py = y0; py <= y1; py++) for (int px = x0; px <= x1; px++) {
      double lx = px * 7.5 + 3.75 - x, ly = py * 7.5 + 3.75 - y;
      double d = Math.Min(Math.Min(lx, ly), Math.Min(w - lx, h - ly));
      if (n > 0) d = Math.Min(d, ((w - lx) + (h - ly) - n) / Math.Sqrt(2.0));
      if (d < 0) continue;
      if (d < t) Set(px, py, line); else if (fill.A > 0) Set(px, py, fill);
    }
  }

  public Bitmap Scaled(int k, int header, string title, Color labelColor) {
    Bitmap o = new Bitmap(W * k, H * k + header, PixelFormat.Format32bppArgb);
    using (Graphics g = Graphics.FromImage(o)) {
      g.Clear(Color.FromArgb(255, 18, 20, 24));
      g.InterpolationMode = InterpolationMode.NearestNeighbor;
      g.PixelOffsetMode = PixelOffsetMode.Half;
      g.DrawImage(B, new Rectangle(0, header, W * k, H * k), new Rectangle(0, 0, W, H), GraphicsUnit.Pixel);
      g.TextRenderingHint = TextRenderingHint.AntiAlias;
      using (Font f = new Font("Consolas", 15, FontStyle.Regular, GraphicsUnit.Pixel))
      using (Font ft = new Font("Consolas", 20, FontStyle.Bold, GraphicsUnit.Pixel))
      using (SolidBrush br = new SolidBrush(labelColor))
      using (SolidBrush white = new SolidBrush(Color.FromArgb(255, 235, 235, 235))) {
        if (title != null) g.DrawString(title, ft, white, 8, 8);
        foreach (object[] l in Labels) g.DrawString((string)l[2], f, br, (int)l[0] * k, (int)l[1] * k + header);
      }
    }
    return o;
  }

  public static Bitmap Stack(Bitmap[] parts) {
    int w = 0, h = 0;
    foreach (Bitmap p in parts) { w = Math.Max(w, p.Width); h += p.Height; }
    Bitmap o = new Bitmap(w, h, PixelFormat.Format32bppArgb);
    using (Graphics g = Graphics.FromImage(o)) {
      g.Clear(Color.FromArgb(255, 18, 20, 24));
      int y = 0;
      foreach (Bitmap p in parts) { g.DrawImageUnscaled(p, 0, y); y += p.Height; }
    }
    return o;
  }
}
