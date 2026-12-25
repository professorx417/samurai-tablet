// SamuraiOS Radio app: controls V's pocket radio.
//
// LAYOUT (responsive). A wide app area puts the station grid on the left two
// thirds and the "now playing" panel on the right third; a square or tall one
// puts the panel on top and the grid below. The grid scrolls by touch (2026-12-16;
// before, it showed one page at a time): as many tiles across as fit while each
// stays at least MinTile big, slim up/down arrows beside it, and it opens with
// the playing station in view (Scroll.reds, SamuraiOSScrollGrid).
//
//   [stations: logo + name per tile]  [^] | logo, station, track (2 lines)
//   playing station: the live look (LIVE chip + lit strip) | [<<] [power] [>>]
//   (scrolls by touch)                [v] | [-]   volume   [+]
//
// FAVOURITES (2026-12-24): the heart beside the panel's logo marks the playing station. They
// have a heart on their tile and come first the next time RADIO opens (never while it is open:
// no tile moves under the finger), and << / >> follow the order on screen. A station keeps its
// channel number wherever it stands.
//
// GAME FUNCTIONS (all from the game's own scripts):
//   stations   the RadioStation.* records the game's radio popup lists; a record's
//              Index() is the number QuickSlotsManager.SendRadioEvent takes
//   state      PlayerPuppet.GetPocketRadio(): IsActive, GetStation, IsRestricted,
//              GetStationName, GetTrackName
//   volume     the setting /audio/volume RadioportVolume
//   refresh    a DelaySystem callback once a second while the app is open
//
// The tablet closes in vehicles, so this is the pocket radio only.

module SamuraiOS.Radio
import SamuraiOS.Core.*
import SamuraiOS.Log.*

// ---------------------------------------------------------------- radio data
public class SamuraiOSRadioStation extends IScriptable {
  public let index: Int32;     // the radio list number (what SendRadioEvent takes)
  public let channel: Int32;   // CH 05: its place in the game's list, whatever the order here
  public let name: String;
  public let atlas: ResRef;
  public let part: CName;
  public let hasIcon: Bool;
}

public class SamuraiOSRadioState extends IScriptable {
  public let on: Bool;
  public let restricted: Bool;
  public let index: Int32;     // list number of the playing station, -1 if none
  public let internal: Int32;  // the pocket radio's own station number
  public let station: String;
  public let track: String;
}

// The only place that talks to the game's radio.
public abstract class SamuraiOSRadio extends IScriptable {
  public static func Stations() -> array<ref<SamuraiOSRadioStation>> {
    let keys: array<TweakDBID>;
    ArrayPush(keys, t"RadioStation.Downtempo");
    ArrayPush(keys, t"RadioStation.AggroIndie");
    ArrayPush(keys, t"RadioStation.GrowlFM");
    ArrayPush(keys, t"RadioStation.Jazz");
    ArrayPush(keys, t"RadioStation.ElectroIndie");
    ArrayPush(keys, t"RadioStation.MinimTech");
    ArrayPush(keys, t"RadioStation.Metal");
    ArrayPush(keys, t"RadioStation.Pop");
    ArrayPush(keys, t"RadioStation.Impulse");
    ArrayPush(keys, t"RadioStation.HipHop");
    ArrayPush(keys, t"RadioStation.HKGN");
    ArrayPush(keys, t"RadioStation.AggroTechno");
    ArrayPush(keys, t"RadioStation.Latino");
    ArrayPush(keys, t"RadioStation.AttRock");
    ArrayPush(keys, t"RadioStation.DarkStar");
    let out: array<ref<SamuraiOSRadioStation>>;
    for key in keys {
      let record = TweakDBInterface.GetRadioStationRecord(key);
      if IsDefined(record) && record.Index() >= 0 {
        let s = new SamuraiOSRadioStation();
        s.index = record.Index();
        s.channel = ArraySize(out) + 1;
        s.name = GetLocalizedText(record.DisplayName());
        let icon = record.Icon();
        if IsDefined(icon) {
          s.atlas = icon.AtlasResourcePath();
          s.part = icon.AtlasPartName();
          s.hasIcon = true;
        }
        ArrayPush(out, s);
      }
    }
    return out;
  }

  public static func State() -> ref<SamuraiOSRadioState> {
    let st = new SamuraiOSRadioState();
    st.index = -1;
    st.internal = -1;
    let player = GetPlayer(GetGameInstance());
    if !IsDefined(player) { return st; }
    let radio = player.GetPocketRadio();
    if !IsDefined(radio) { return st; }
    st.restricted = radio.IsRestricted();
    st.on = radio.IsActive();
    if st.on {
      st.internal = radio.GetStation();
      if st.internal >= 0 { st.index = RadioStationDataProvider.GetRadioStationUIIndex(st.internal); }
      st.station = GetLocalizedTextByKey(radio.GetStationName());
      st.track = GetLocalizedTextByKey(radio.GetTrackName());
    }
    return st;
  }

  public static func Tune(index: Int32) -> Void {
    let player = GetPlayer(GetGameInstance());
    if IsDefined(player) { player.GetQuickSlotsManager().SendRadioEvent(true, true, index); }
  }

  public static func Off() -> Void {
    let player = GetPlayer(GetGameInstance());
    if IsDefined(player) { player.GetQuickSlotsManager().SendRadioEvent(false, false, -1); }
  }

  private static func VolumeVar() -> ref<ConfigVarInt> {
    return GameInstance.GetSettingsSystem(GetGameInstance()).GetVar(n"/audio/volume", n"RadioportVolume") as ConfigVarInt;
  }

  // -1 when the setting is not available.
  public static func Volume() -> Int32 {
    let v = SamuraiOSRadio.VolumeVar();
    if IsDefined(v) { return v.GetValue(); }
    return -1;
  }

  public static func ChangeVolume(delta: Int32) -> Int32 {
    let v = SamuraiOSRadio.VolumeVar();
    if !IsDefined(v) { return -1; }
    let value = Min(Max(v.GetValue() + delta, v.GetMinValue()), v.GetMaxValue());
    v.SetValue(value);
    return value;
  }

  // Each station logo's own proportions (width, height), so logos are fitted into
  // their box without stretching. Numbers from the VR port's menu (MIT licensed,
  // CyberpunkVRPort_Menu\modules\menu.lua), measured on radiostations_icons.inkatlas.
  public static func LogoSize(part: CName) -> Vector2 {
    if Equals(part, n"30_principales") { return new Vector2(292.0, 260.0); }
    if Equals(part, n"body_heat") { return new Vector2(352.0, 192.0); }
    if Equals(part, n"dark_star") { return new Vector2(350.0, 153.0); }
    if Equals(part, n"growl_fm") { return new Vector2(244.0, 323.0); }
    if Equals(part, n"impulse_999") { return new Vector2(343.0, 308.0); }
    if Equals(part, n"morro_rock") { return new Vector2(400.0, 192.0); }
    if Equals(part, n"night_fm") { return new Vector2(344.0, 146.0); }
    if Equals(part, n"no_station") { return new Vector2(230.0, 214.0); }
    if Equals(part, n"pacific_dreams") { return new Vector2(267.0, 253.0); }
    if Equals(part, n"radio_pebkac") { return new Vector2(355.0, 211.0); }
    if Equals(part, n"radio_samizdat") { return new Vector2(239.0, 292.0); }
    if Equals(part, n"ritual") { return new Vector2(344.0, 328.0); }
    if Equals(part, n"royal_blue") { return new Vector2(362.0, 199.0); }
    if Equals(part, n"the_dirge") { return new Vector2(335.0, 178.0); }
    if Equals(part, n"vexElsTrom") { return new Vector2(382.0, 129.0); }
    return new Vector2(300.0, 180.0);
  }

  // Show a station's logo in image, as large as fits boxW x boxH without stretching.
  public static func ShowLogo(image: ref<inkImage>, station: ref<SamuraiOSRadioStation>, boxW: Float, boxH: Float) -> Void {
    if !IsDefined(station) || !station.hasIcon {
      image.SetVisible(false);
      return;
    }
    let size = SamuraiOSRadio.LogoSize(station.part);
    let scale = MinF(boxW / size.X, boxH / size.Y);
    image.SetAtlasResource(station.atlas);
    image.SetTexturePart(station.part);
    image.SetSize(size.X * scale, size.Y * scale);
    image.SetVisible(true);
  }
}

// ---------------------------------------------------------------- the app
public class SamuraiOSRadioApp extends SamuraiOSGridApp {
  private let m_stations: array<ref<SamuraiOSRadioStation>>;
  private let m_ordered: Bool;                     // m_stations has this opening's order (favourites first)
  private let m_tileHearts: array<ref<inkImage>>;  // the favourite's heart of each station tile
  private let m_heartButton: ref<inkCanvas>;       // the playing station's; null = no room for it
  private let m_onAir: array<ref<inkCanvas>>;      // LIVE overlay of each station tile
  private let m_onAirIndex: array<Int32>;          // ... and that tile's station list number
  private let m_liveDots: array<ref<inkWidget>>;   // ... and its blinking lit strip
  private let m_blink: Bool;                       // toggled once a second
  private let m_powerIcon: ref<inkCanvas>;
  private let m_channelText: ref<inkText>;         // "CH 05" in the panel's top-right
  private let m_logo: ref<inkImage>;
  private let m_logoW: Float;
  private let m_logoH: Float;
  private let m_stationText: ref<inkText>;
  private let m_trackText: ref<inkText>;
  private let m_volumeText: ref<inkText>;
  private let m_needsOn: array<ref<inkWidget>>;    // dimmed while the radio is off

  private let m_loggedIndex: Int32;

  public func Id() -> String { return "radio"; }
  public func Title() -> String { return "RADIO"; }
  public func Letter() -> String { return "R"; }
  public func SetIcon(image: ref<inkImage>) -> Bool {
    // The radio icon from the game's phone UI (the VR port's menu uses the same one).
    image.SetAtlasResource(r"base\\gameplay\\gui\\widgets\\phone\\new_phone_assets.inkatlas");
    image.SetTexturePart(n"radio_icon");
    return true;
  }
  // Measured off the texture (alpha > 40), as the VR port's menu measured it.
  public func IconCell() -> Vector2 { return new Vector2(57.0, 51.0); }
  public func IconBox() -> Vector4 { return new Vector4(1.0, 0.0, 57.0, 51.0); }
  public func IconCentre() -> Vector2 { return new Vector2(29.8, 30.9); }   // its ink's centre (2026-12-16)

  // ---- building

  public func Build(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>) -> Void {
    if !this.m_ordered { this.OrderStations(); }
    ArrayClear(this.m_tileHearts);
    ArrayClear(this.m_onAir);
    ArrayClear(this.m_onAirIndex);
    ArrayClear(this.m_liveDots);
    ArrayClear(this.m_needsOn);
    this.m_loggedIndex = -2;

    let grid: Vector4;
    let panel: Vector4;
    this.Places(shell, grid, panel);
    this.BuildGrid(screen, shell, grid);
    this.BuildPanel(screen, shell, panel.X, panel.Y, panel.Z, panel.W);
    this.Refresh();
  }

  // The favourites first, each part in the game's order.
  private final func OrderStations() -> Void {
    let favourites = SamuraiOSPrefs.Favourites("radio");
    let rest: array<ref<SamuraiOSRadioStation>>;
    ArrayClear(this.m_stations);
    for s in SamuraiOSRadio.Stations() {
      if ArrayContains(favourites, ToString(s.index)) { ArrayPush(this.m_stations, s); } else { ArrayPush(rest, s); }
    }
    let first = ArraySize(this.m_stations);
    for s in rest { ArrayPush(this.m_stations, s); }
    this.m_ordered = true;
    SamuraiOSLog.Info("radio: " + ToString(ArraySize(this.m_stations)) + " stations, " + ToString(first) + " favourite(s) first");
  }

  // The smallest a station tile may get (design size): the grid fits as many tiles
  // across as stay at least this big.
  private static func MinTile() -> Float { return 540.0; }
  // The largest text size the tiles' names follow (SamuraiOSPrefs: LARGE is 1.15).
  private static func TileTextMax() -> Float { return 1.15; }

  // The stations: the shared scrolling grid (Scroll.reds) does the fitting and the scrolling
  // (2026-12-16; before, one page of them at a time); the three Grid* hooks below draw each tile.
  private final func BuildGrid(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, at: Vector4) -> Void {
    // Open with the playing station in view.
    let st = SamuraiOSRadio.State();
    let focus = -1;
    if st.on { focus = this.StationPosition(st.index); }
    this.BuildTiles(screen, shell, "radio", at, 1.0, SamuraiOSRadioApp.MinTile(), focus);
  }

  public func GridCount() -> Int32 { return ArraySize(this.m_stations); }

  public func GridTileName(index: Int32) -> String {
    return "samuraios/radio/tune/" + ToString(this.m_stations[index].index);
  }

  public func GridBuildTile(tile: ref<inkCanvas>, index: Int32, width: Float, height: Float, shell: ref<SamuraiOSShell>) -> Void {
    let station = this.m_stations[index];
    let size = width;   // station tiles are square

    // The top row: the favourite's heart (left), LIVE (centre), the channel code (right, a red
    // "tech" label). All text on the tile follows Settings up to LARGE only (TileTextMax): at
    // X-LARGE two lines no longer held names like "95.2 Samizdat Radio" ("95.2 / Samizdo...",
    // 2026-12-05), and LIVE would run into the code.
    let m = shell.Metrics();
    let nameScale = MinF(m.textScale, SamuraiOSRadioApp.TileTextMax());
    let code = SamuraiOSStyle.Text(tile, "CH " + SamuraiOSStyle.TwoDigits(station.channel), Max(RoundF(size * 0.10 * nameScale), 8), SamuraiOSStyle.Label());
    code.SetAnchor(inkEAnchor.TopRight);
    code.SetAnchorPoint(1.0, 0.0);
    code.SetMargin(inkMargin(0.0, size * 0.035, size * 0.06, 0.0));
    ArrayPush(this.m_tileHearts, SamuraiOSUi.TileHeart(tile, size, size));

    let logo = new inkImage();
    SamuraiOSStyle.TopCentre(logo, size * 0.13);
    logo.SetFitToContent(false);
    logo.SetInteractive(false);
    logo.Reparent(tile);
    // The logo gives up some height to bigger name text (Settings), so a two-line name never reaches it.
    SamuraiOSRadio.ShowLogo(logo, station, size * 0.84, size * (0.50 - 0.25 * (nameScale - 1.0)));

    // Station name: up to two lines, "..." if longer still.
    SamuraiOSUi.TileName(tile, station.name, Max(RoundF(size * 0.115 * nameScale), 8), SamuraiOSStyle.Accent(), size);

    // LIVE: the design system's live state (a yellow LIVE chip and a lit bottom strip,
    // which blinks), shown only on the playing station.
    let onAir = SamuraiOSUi.TileLive(tile, "LIVE", size, size, Max(RoundF(size * 0.07 * nameScale), 8), true);
    ArrayPush(this.m_onAir, onAir);
    ArrayPush(this.m_onAirIndex, station.index);
    ArrayPush(this.m_liveDots, onAir.GetWidget(n"strip"));
  }

  private final func BuildPanel(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, x: Float, y: Float, w: Float, h: Float) -> Void {
    let m = shell.Metrics();
    // Not pressable itself: the design system's panel, in the label red.
    let panel = SamuraiOSUi.Panel(screen, w, h, SamuraiOSStyle.Label());
    SamuraiOSUi.Place(panel, x, y);

    // LAYOUT, from the text sizes (so nothing overlaps at any text size): the header at the
    // top, the volume row and the [<<] [power] [>>] row at the bottom, and between them the
    // logo (whatever room is left) over the station (two lines, 2026-12-05: one line ran
    // past the panel's sides at the larger text sizes) and the track (two lines). Both keep
    // room for two lines always, so nothing moves from one station to the next.
    let headFont = m.Font(70.0);
    let stationFont = m.Font(120.0);
    let trackFont = m.Font(85.0);
    let vgap = m.U(35.0);
    let headY = m.U(40.0);
    let vh = SamuraiOSStyle.Snap(MaxF(h * 0.12, SamuraiOSMetrics.LineH(m.Font(110.0)) + m.U(30.0)));
    let bh = SamuraiOSStyle.Snap(h * 0.14);
    let row2 = h - m.U(70.0) - vh;
    let row1 = row2 - vgap - bh;
    let trackY = row1 - vgap - 2.0 * SamuraiOSMetrics.LineH(trackFont);
    let stationY = trackY - 2.0 * SamuraiOSMetrics.LineH(stationFont);
    let logoTop = headY + SamuraiOSMetrics.LineH(m.Font(105.0)) + vgap;

    // Top-left, mirroring the channel number top-right (2026-12-05: centred, it ran into the
    // channel number at the larger text sizes, "NOW PLAYINGCH 02").
    let header = SamuraiOSStyle.Text(panel, "NOW PLAYING", headFont, SamuraiOSStyle.Label());
    header.SetAnchor(inkEAnchor.TopLeft);
    header.SetAnchorPoint(0.0, 0.0);
    header.SetMargin(inkMargin(w * 0.05, headY, 0.0, 0.0));

    // The playing station's channel number, top-right, larger than the tiles' codes.
    this.m_channelText = SamuraiOSStyle.Text(panel, "", m.Font(105.0), SamuraiOSStyle.Label());
    this.m_channelText.SetAnchor(inkEAnchor.TopRight);
    this.m_channelText.SetAnchorPoint(1.0, 0.0);
    this.m_channelText.SetMargin(inkMargin(0.0, headY, w * 0.05, 0.0));

    // Logo: up to its old size, in the room left above the station and beside the heart.
    let logoRoom = stationY - vgap - logoTop;
    this.m_heartButton = SamuraiOSUi.HeartButton(shell, panel, "samuraios/radio/favourite", w, SamuraiOSUi.HeartY(m),
      stationY - vgap - SamuraiOSUi.HeartY(m));
    this.m_logoW = MinF(w * 0.70, SamuraiOSUi.HeartPictureW(w));
    this.m_logoH = MaxF(MinF(h * 0.22, logoRoom), 0.0);
    this.m_logo = new inkImage();
    SamuraiOSStyle.TopCentre(this.m_logo, logoTop + (stationY - vgap - logoTop - this.m_logoH) / 2.0);
    this.m_logo.SetFitToContent(false);
    this.m_logo.SetInteractive(false);
    this.m_logo.Reparent(panel);

    // Station: wraps between words to the panel's width, two lines at most, then "...";
    // a one-line name sits in the middle of its two lines.
    this.m_stationText = SamuraiOSStyle.WrappedText(panel, "", stationFont, SamuraiOSStyle.Accent(), w * 0.90, 2);
    this.m_stationText.SetVerticalAlignment(textVerticalAlignment.Center);
    SamuraiOSStyle.TopCentre(this.m_stationText, stationY);
    // Track: wraps to the panel's width, two lines at most, then "...".
    this.m_trackText = SamuraiOSStyle.WrappedText(panel, "", trackFont, SamuraiOSStyle.Dim(), w * 0.90, 2);
    SamuraiOSStyle.TopCentre(this.m_trackText, trackY);

    // [<<] [power] [>>]
    let gap = w * 0.04;
    let bw = (w - 4.0 * gap) / 3.0;
    let stroke = 2.0 * SamuraiOSStyle.Pixel();
    let prev = this.PanelButton(panel, shell, "samuraios/radio/prev", "", gap, row1, bw, bh);
    SamuraiOSStyle.Chevron(prev, bh * 0.62, stroke, SamuraiOSStyle.Accent(), false, true);
    let power = this.PanelButton(panel, shell, "samuraios/radio/power", "", gap * 2.0 + bw, row1, bw, bh);
    this.m_powerIcon = SamuraiOSStyle.PowerIcon(power, bh * 0.70, stroke, SamuraiOSStyle.Accent());
    let next = this.PanelButton(panel, shell, "samuraios/radio/next", "", gap * 3.0 + bw * 2.0, row1, bw, bh);
    SamuraiOSStyle.Chevron(next, bh * 0.62, stroke, SamuraiOSStyle.Accent(), true, true);
    ArrayPush(this.m_needsOn, prev);
    ArrayPush(this.m_needsOn, next);

    // [-] volume [+]
    let vw = w * 0.26;
    let down = this.PanelButton(panel, shell, "samuraios/radio/vol_down", "-", gap, row2, vw, vh);
    let up = this.PanelButton(panel, shell, "samuraios/radio/vol_up", "+", w - gap - vw, row2, vw, vh);
    let volFont = m.Font(110.0);
    this.m_volumeText = this.CenteredText(panel, "", volFont, SamuraiOSStyle.Accent(), row2 + (vh - SamuraiOSMetrics.LineH(volFont)) / 2.0);
    ArrayPush(this.m_needsOn, down);
    ArrayPush(this.m_needsOn, up);
    ArrayPush(this.m_needsOn, this.m_volumeText);
  }

  private final func PanelButton(panel: ref<inkCanvas>, shell: ref<SamuraiOSShell>, name: String, text: String,
    x: Float, y: Float, w: Float, h: Float) -> ref<inkCanvas> {
    return SamuraiOSUi.LabelButton(shell, panel, name, text, shell.Metrics().Font(110.0), x, y, w, h);
  }

  private final func CenteredText(parent: ref<inkCanvas>, text: String, size: Int32, color: HDRColor, y: Float) -> ref<inkText> {
    let t = SamuraiOSStyle.Text(parent, text, size, color);
    SamuraiOSStyle.TopCentre(t, y);
    t.SetHorizontalAlignment(textHorizontalAlignment.Center);
    return t;
  }

  // ---- keeping it current

  public func Refresh() -> Void {
    if !IsDefined(this.m_stationText) { return; }
    let st = SamuraiOSRadio.State();

    let i = 0;
    while i < ArraySize(this.m_onAir) {
      this.m_onAir[i].SetVisible(st.on && this.m_onAirIndex[i] == st.index);
      i += 1;
    }

    let playing = this.FindStation(st.index);
    let known = st.on && !st.restricted && IsDefined(playing);
    this.m_channelText.SetText(known ? "CH " + SamuraiOSStyle.TwoDigits(playing.channel) : "");

    // The hearts: on the favourites' tiles, and the button for the playing station.
    let favourites = SamuraiOSPrefs.Favourites("radio");
    let f = 0;
    while f < ArraySize(this.m_tileHearts) {
      this.m_tileHearts[f].SetVisible(ArrayContains(favourites, ToString(this.m_onAirIndex[f])));
      f += 1;
    }
    if IsDefined(this.m_heartButton) {
      this.m_heartButton.SetVisible(known);
      SamuraiOSUi.SetHeart(this.m_heartButton, known && ArrayContains(favourites, ToString(st.index)));
    }
    if st.restricted {
      this.m_stationText.SetText("Radio unavailable here");
      this.m_trackText.SetText("");
      this.m_logo.SetVisible(false);
    } else if st.on {
      let name = st.station;
      if IsDefined(playing) && StrLen(name) == 0 { name = playing.name; }
      this.m_stationText.SetText(name);
      // Wrapping and "..." are handled by the text itself; this cap only guards
      // against an absurdly long name.
      this.m_trackText.SetText(SamuraiOSRadioApp.Shorten(st.track, 160));
      SamuraiOSRadio.ShowLogo(this.m_logo, playing, this.m_logoW, this.m_logoH);
      SamuraiOSRadioApp.Remember(st);
    } else {
      this.m_stationText.SetText("RADIO OFF");
      this.m_trackText.SetText("");
      this.m_logo.SetVisible(false);
    }

    // Power symbol: bright while on, faded while off.
    if st.on { this.m_powerIcon.SetOpacity(1.0); } else { this.m_powerIcon.SetOpacity(0.35); }

    // The live strip blinks with the once-a-second refresh.
    for dot in this.m_liveDots {
      if IsDefined(dot) { if this.m_blink { dot.SetOpacity(1.0); } else { dot.SetOpacity(0.2); } }
    }
    // Controls that need the radio on: disabled (35%, not pressable) while off.
    for w in this.m_needsOn {
      SamuraiOSUi.SetEnabled(w, st.on && !st.restricted);
    }

    let volume = SamuraiOSRadio.Volume();
    if volume >= 0 { this.m_volumeText.SetText(ToString(volume)); } else { this.m_volumeText.SetText("--"); }

    // Log each change of what is playing (also checks the station-number conversion).
    let now = -1;
    if st.on { now = st.index; }
    if now != this.m_loggedIndex {
      this.m_loggedIndex = now;
      if st.on {
        SamuraiOSLog.Info("radio playing: '" + st.station + "' (list number " + ToString(st.index)
          + ", radio station " + ToString(st.internal) + "), track '" + st.track + "'");
      } else {
        SamuraiOSLog.Info("radio off" + (st.restricted ? " (restricted here)" : ""));
      }
    }
  }

  private static func Shorten(text: String, limit: Int32) -> String {
    if StrLen(text) <= limit { return text; }
    return StrLeft(text, limit - 3) + "...";
  }

  private final func FindStation(index: Int32) -> ref<SamuraiOSRadioStation> {
    for s in this.m_stations {
      if s.index == index { return s; }
    }
    return null;
  }

  private final func StationPosition(index: Int32) -> Int32 {
    let i = 0;
    while i < ArraySize(this.m_stations) {
      if this.m_stations[i].index == index { return i; }
      i += 1;
    }
    return -1;
  }

  public func EverySecond() -> Void { this.m_blink = !this.m_blink; }   // the live strip

  // ---- the status strip (2026-12-05, asked for by the user): while the radio plays and no
  // other notice waits (a call, a text and a mail all rank higher), the strip shows the
  // station; tapping it opens RADIO. Not on RADIO itself (the shell shows no
  // notice on the screen it leads to). The station is read once a second.
  private let m_statusTicks: Int32;
  private let m_statusName: String;   // the playing station ("" = off or unavailable)

  public func Watch(shell: ref<SamuraiOSShell>) -> Void {
    this.m_statusTicks += 1;
    if this.m_statusTicks % 2 != 1 { return; }
    let st = SamuraiOSRadio.State();
    let name = "";
    if st.on && !st.restricted {
      name = st.station;
      if StrLen(name) == 0 { name = "RADIO"; }
      SamuraiOSRadioApp.Remember(st);
    }
    this.m_statusName = name;
  }

  // The home tile's live look: whenever it plays, whatever the setting below says.
  public func TileIsLive() -> Bool { return StrLen(this.m_statusName) > 0; }

  public func StatusText() -> String {
    if StrLen(this.m_statusName) == 0 || !SamuraiOSPrefs.RadioBar() { return ""; }   // NOW PLAYING BAR (Settings)
    return "NOW PLAYING // " + StrUpper(this.m_statusName);
  }
  public func StatusPriority() -> Int32 { return 10; }   // under a call (100), a text (50), a mail (40)

  public func OnClose() -> Void {
    this.m_ordered = false;   // next time, with the favourites of then first
    super.OnClose();   // next time, open with the playing station in view again
  }

  // The last station that played while the tablet was out, for the power button (the game's radio forgets it
  // when it goes off). Kept in the registry: it outlasts putting the tablet away, until the next load.
  private static func Remember(st: ref<SamuraiOSRadioState>) -> Void {
    let registry = SamuraiOSShellRegistry.Get();
    if IsDefined(registry) && st.index >= 0 { registry.Keep("radio.last", ToString(st.index)); }
  }
  private static func Last() -> Int32 {
    let registry = SamuraiOSShellRegistry.Get();
    return IsDefined(registry) ? StringToInt(registry.Kept("radio.last"), -1) : -1;
  }

  // ---- presses

  public func OnPress(action: String, shell: ref<SamuraiOSShell>) -> Void {
    // The arrows scroll the stations, whatever the radio is doing; nothing is redrawn (2026-12-16).
    if this.GridArrow(action) { return; }
    let st = SamuraiOSRadio.State();
    if st.restricted {
      SamuraiOSLog.Info("radio: '" + action + "' ignored, radio unavailable here");
      return;
    }
    if StrBeginsWith(action, "tune/") {
      let index = StringToInt(StrAfterFirst(action, "tune/"), -1);
      if index < 0 { return; }
      if st.on && st.index == index { return; }   // already playing: do nothing
      SamuraiOSLog.Info("radio: tune " + ToString(index));
      SamuraiOSRadio.Tune(index);
    } else if Equals(action, "power") {
      if st.on {
        SamuraiOSLog.Info("radio: power off");
        SamuraiOSRadio.Off();
      } else {
        let index = SamuraiOSRadioApp.Last();
        if index < 0 { index = this.m_stations[0].index; }
        SamuraiOSLog.Info("radio: power on, station " + ToString(index));
        SamuraiOSRadio.Tune(index);
      }
    } else if Equals(action, "prev") || Equals(action, "next") {
      if !st.on { return; }
      let count = ArraySize(this.m_stations);
      let position = Max(this.StationPosition(st.index), 0);
      let step = 1;
      if Equals(action, "prev") { step = -1; }
      let target = this.m_stations[(position + step + count) % count].index;
      SamuraiOSLog.Info("radio: " + action + " -> station " + ToString(target));
      SamuraiOSRadio.Tune(target);
    } else if Equals(action, "favourite") {
      if !st.on || !IsDefined(this.FindStation(st.index)) { return; }
      SamuraiOSPrefs.ToggleFavourite("radio", ToString(st.index));
    } else if Equals(action, "vol_down") || Equals(action, "vol_up") {
      if !st.on { return; }
      let delta = 10;
      if Equals(action, "vol_down") { delta = -10; }
      SamuraiOSLog.Info("radio: volume " + ToString(SamuraiOSRadio.ChangeVolume(delta)));
    }
    this.Refresh();
  }
}
