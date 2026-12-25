// SamuraiOS TV: the game's TV channels on the tablet, with the tablet's own TV sound.
//
//   left   the picture, 16:9 (FULL SCREEN fills the screen with it)
//   right  NOW SHOWING: the channel's name, CH n / 7, channel < >, volume - +, FULL SCREEN
//
// WHAT IT USES (read 2026-12-01; notes in memory, tv-app-research):
//   channels  the game's own, the ones every TV in Night City shows:
//             TweakDBInterface.GetTVBaseRecord(t"Devices.TV").Channels (7)
//   picture   the game's TV system draws a tuned channel's live picture into that
//             channel's atlas; registering this screen's controller tunes it
//             (GlobalTvSystem.RegisterTVChannelOnController), and an inkImage shows the
//             atlas (part "whole"), as Samurai's tablet TV did (ChannelAtlas below is his)
//   sound     positional at the tablet, through the audio plugin (TVSound.reds:
//             Computer.SamuraiTVPlayAudio / SamuraiTVStopAudio); volume 0-300%
//             (SamuraiTVAudioSetVolume), kept with the settings (settings.json)
// This is the tablet's only TV: Samurai's TV screen in the browser was removed (2026-12-03).
// The channel stops when TV closes, when the tablet is put away, or when the screen goes.
// ON DEMAND (2026-12-05): LIVE / ON DEMAND tabs at the top of the panel. ON DEMAND lists the
// series of Samurai's Shows catalogue (ShowCatalogue.reds), then a series' clips, and plays them
// in the picture (OnDemand.reds plays; this app shows).

module SamuraiOS.TV
import SamuraiOS.Core.*
import SamuraiOS.Log.*
import SamuraiOS.HudHide.*
import SamuraiOS.OnDemand.*
import SamuraiOS.Shows.*

public class SamuraiOSTVApp extends SamuraiOSApp {
  private let m_shell: wref<SamuraiOSShell>;
  private let m_channels: array<wref<ChannelData_Record>>;
  private let m_index: Int32;          // the channel shown (into m_channels)
  private let m_tuned: Int32;          // the channel's OrderID registered with the TV system; -1 = none
  private let m_audio: CName;          // the sound playing; n"" = none
  private let m_open: Bool;
  private let m_fullscreen: Bool;
  private let m_paused: Bool;          // stopped because the tablet was put away
  private let m_ready: Bool;
  // ON DEMAND (OnDemand.reds plays; this app shows): the mode, the series being browsed and the
  // player. The volume text is updated in place, so a volume press does not rebuild the screen.
  private let m_demand: Bool;           // the ON DEMAND tab (false: LIVE)
  private let m_series: Int32;          // the series listed; -1 = the series list
  private let m_player: ref<SamuraiOSShowPlayer>;
  private let m_volumeText: wref<inkText>;
  private let m_volumeShort: Bool;   // the volume on one row, "VOL n%" (Controls)
  private let m_startStep: Int32;       // a clip start in progress: 1 start the player, 2 draw; 0 none
  private let m_startClips: array<Int32>;
  private let m_startPos: Int32;

  public func Id() -> String { return "tv"; }
  public func Title() -> String { return "TV"; }
  public func Letter() -> String { return "T"; }
  public func SetIcon(image: ref<inkImage>) -> Bool {
    // The game's own cinema map pin, a screen with a play sign (mappin_icons, part "movie"), from
    // the same sheet as Messages' bubble and the Journal's list (2026-12-16). Until then the tablet
    // mod's own TV icon (samurai\tablet\tv_icon.inkatlas, part "tv", still in the archive): its
    // texture was opaque, a dark square behind the glyph, unlike the other tiles.
    image.SetAtlasResource(r"base\\gameplay\\gui\\common\\icons\\mappin_icons.inkatlas");
    image.SetTexturePart(n"movie");
    return true;
  }
  // Measured off the texture (alpha > 40), as Messages' (the same measure gives its 5, 7, 59, 58).
  public func IconCell() -> Vector2 { return new Vector2(64.0, 64.0); }
  public func IconBox() -> Vector4 { return new Vector4(7.0, 15.0, 56.0, 49.0); }
  public func IconCentre() -> Vector2 { return new Vector2(31.1, 31.7); }   // its ink's centre (2026-12-16)

  // ---- the screen's controller and the tablet

  private final func Controller() -> ref<ComputerInkGameController> {
    let shell = this.m_shell;
    if !IsDefined(shell) { return null; }
    return shell.Receiver() as ComputerInkGameController;
  }

  private final func Tablet() -> ref<Computer> {
    let c = this.Controller();
    if !IsDefined(c) { return null; }
    return c.GetOwner() as Computer;
  }

  private final func LoadChannels() -> Void {
    if !this.m_ready { this.m_ready = true; this.m_tuned = -1; this.m_series = -1; }   // (fields start at 0)
    if ArraySize(this.m_channels) > 0 { return; }
    let record = TweakDBInterface.GetTVBaseRecord(t"Devices.TV");
    if IsDefined(record) { record.Channels(this.m_channels); }
    SamuraiOSLog.Info("tv: " + ToString(ArraySize(this.m_channels)) + " channel(s)");
  }

  // ---- playing

  private final func Play() -> Void {
    this.Stop();
    let controller = this.Controller();
    let tablet = this.Tablet();
    if !IsDefined(controller) || ArraySize(this.m_channels) == 0 { return; }
    // The saved volume, set on the plugin before anything plays (it starts at 100%).
    SamuraiTVAudioSetVolume(this.Volume());
    let channel = this.m_channels[this.m_index];
    if !IsDefined(channel) { return; }
    this.m_tuned = channel.OrderID();
    GameInstance.GetGlobalTVSystem(GetGameInstance()).RegisterTVChannelOnController(controller, -1, this.m_tuned);
    this.m_audio = channel.AudioEvent();
    if IsDefined(tablet) && IsNameValid(this.m_audio) { tablet.SamuraiTVPlayAudio(this.m_audio); }
    SamuraiOSLog.Info("tv: playing '" + GetLocalizedText(channel.LocalizedName()) + "' (channel "
      + ToString(this.m_index + 1) + ", order " + ToString(this.m_tuned) + ", sound " + NameToString(this.m_audio) + ")");
  }

  private final func Stop() -> Void {
    let controller = this.Controller();
    if this.m_tuned >= 0 && IsDefined(controller) {
      GameInstance.GetGlobalTVSystem(GetGameInstance()).RegisterTVChannelOnController(controller, this.m_tuned, -1);
    }
    let tablet = this.Tablet();
    if IsNameValid(this.m_audio) && IsDefined(tablet) { tablet.SamuraiTVStopAudio(this.m_audio); }
    if this.m_tuned >= 0 { SamuraiOSLog.Info("tv: stopped"); }
    this.m_tuned = -1;
    this.m_audio = n"";
  }

  // The volume (0-300%), kept with the player's settings (SamuraiOSPrefs, settings.json) since
  // 2026-12-04. Before that Samurai's TV kept it in each save as the quest fact
  // samurai_tablet_tv_volume (volume + 1): a save that has it hands it over once.
  private final func Volume() -> Int32 {
    let kept = SamuraiOSPrefs.TvVolume();
    if kept >= 0 { return kept; }
    let old = GameInstance.GetQuestsSystem(GetGameInstance()).GetFact(n"samurai_tablet_tv_volume");
    let volume = (old >= 1 && old <= 301) ? old - 1 : 100;
    let prefs = SamuraiOSPrefs.Get();
    if IsDefined(prefs) && SamuraiOSPrefs.Ready() {
      prefs.SetTvVolume(volume);
      SamuraiOSLog.Info("tv: volume " + ToString(volume) + "% now kept with the settings"
        + ((old >= 1 && old <= 301) ? " (taken from this save)" : ""));
    }
    return volume;
  }

  private final func SetVolume(percent: Int32) -> Void {
    let p = Clamp(percent, 0, 300);
    let prefs = SamuraiOSPrefs.Get();
    if IsDefined(prefs) { prefs.SetTvVolume(p); }
    SamuraiTVAudioSetVolume(p);
  }

  // The atlas the game's TV system draws a channel's live picture into (Samurai's table,
  // from his SamuraiComputerTVUI.ChannelAtlas).
  private final static func ChannelAtlas(widget: CName, fallback: Int32) -> ResRef {
    let index = fallback;
    if Equals(widget, n"Channel1_Texture") { index = 0; }
    if Equals(widget, n"Channel2_Texture") { index = 1; }
    if Equals(widget, n"Channel3_Texture") { index = 2; }
    if Equals(widget, n"Channel4_Texture") { index = 3; }
    if Equals(widget, n"Channel5_Texture") { index = 4; }
    if Equals(widget, n"Channel6_Texture") { index = 5; }
    if Equals(widget, n"Channel7_Texture") { index = 6; }
    switch index {
      case 1: return r"base\\gameplay\\gui\\global_tv\\channel_2_atlas.inkatlas";
      case 2: return r"base\\gameplay\\gui\\global_tv\\channel_3_atlas.inkatlas";
      case 3: return r"base\\gameplay\\gui\\global_tv\\channel_4_atlas.inkatlas";
      case 4: return r"base\\gameplay\\gui\\global_tv\\channel_5_atlas.inkatlas";
      case 5: return r"base\\gameplay\\gui\\global_tv\\channel_6.inkatlas";
      case 6: return r"base\\gameplay\\gui\\global_tv\\channel_7.inkatlas";
    }
    return r"base\\gameplay\\gui\\global_tv\\channel_1_atlas.inkatlas";
  }

  // ---- the app's life

  private final func Player() -> ref<SamuraiOSShowPlayer> {
    if !IsDefined(this.m_player) { this.m_player = new SamuraiOSShowPlayer(); }
    return this.m_player;
  }

  public func OnOpen(shell: ref<SamuraiOSShell>) -> Void {
    this.m_open = true;
    this.m_paused = false;
    this.LoadChannels();
    if !this.m_demand { this.Play(); }
  }

  public func OnClose() -> Void {
    this.Player().Stop(this.Tablet(), "TV closed");
    this.m_open = false;
    this.m_fullscreen = false;
    this.Stop();
  }

  // Twice a second, open or not: LIVE stops while the tablet is put away and plays again when it
  // is back out with TV still open; ON DEMAND stops (back to the clip list).
  public func Watch(shell: ref<SamuraiOSShell>) -> Void {
    if !this.m_open { return; }
    let held = SamuraiOSHudHide.TabletOut();
    if this.m_demand {
      if !held && this.Player().IsOn() {
        this.Player().Stop(this.Tablet(), "tablet put away");
        this.m_fullscreen = false;
        this.Rebuild();
      }
      return;
    }
    if !held && this.m_tuned >= 0 {
      this.Stop();
      this.m_paused = true;
    } else if held && this.m_paused {
      this.m_paused = false;
      this.Play();
    }
  }

  // Every frame while TV is open: ON DEMAND's clock (the voices are timed by it).
  public func FrameTick(shell: ref<SamuraiOSShell>) -> Void {
    if !this.m_demand || !IsDefined(this.m_player) { return; }
    // A clip start, in steps (see OnPress): 1 = start the player, 2 = draw the screen.
    if this.m_startStep == 1 {
      this.m_startStep = 2;
      SamuraiOSLog.Info("on demand: step - starting the player");
      SamuraiTVAudioSetVolume(this.Volume());
      this.m_player.Start(this.Tablet(), this.m_startClips, this.m_startPos);
      SamuraiOSLog.Info("on demand: step - player started; the screen is drawn next frame");
      return;
    }
    if this.m_startStep == 2 {
      this.m_startStep = 0;
      SamuraiOSLog.Info("on demand: step - drawing the screen");
      this.Rebuild();
      SamuraiOSLog.Info("on demand: step - screen drawn");
      return;
    }
    if this.m_player.FrameTick(this.Tablet()) {
      if !this.m_player.IsOn() { this.m_fullscreen = false; }
      this.Rebuild();
    }
  }

  private final func Rebuild() -> Void {
    let shell = this.m_shell;
    if IsDefined(shell) { shell.RebuildCurrent(); }
  }

  // ---- building

  public func Build(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>) -> Void {
    this.m_shell = shell;
    this.LoadChannels();
    let m = shell.Metrics();
    let px = SamuraiOSStyle.Pixel();
    let area = shell.AppArea();
    if !this.m_demand && ArraySize(this.m_channels) == 0 {
      let none = SamuraiOSStyle.Text(screen, "No TV channels found", m.BodyText(), SamuraiOSStyle.Dim());
      none.SetAnchor(inkEAnchor.Centered);
      none.SetAnchorPoint(0.5, 0.5);
      return;
    }
    this.m_index = Clamp(this.m_index, 0, Max(ArraySize(this.m_channels) - 1, 0));
    let showing = !this.m_demand || this.Player().IsOn();
    if this.m_fullscreen && showing {
      // The picture as big as the area allows, 16:9, centred; one button to come back.
      let h = SamuraiOSStyle.SnapDown(MinF(area.Y, area.X * 9.0 / 16.0));
      let w = SamuraiOSStyle.SnapDown(h * 16.0 / 9.0);
      this.Picture(screen, shell, (area.X - w) / 2.0, (area.Y - h) / 2.0, w, h);
      let back = SamuraiOSUi.Button(shell, screen, "samuraios/tv/fullscreen", 70.0 * px, 22.0 * px);
      SamuraiOSUi.Place(back, 4.0 * px, 4.0 * px);
      let t = SamuraiOSStyle.Text(back, "WINDOW", m.Font(75.0), SamuraiOSStyle.Accent());
      t.SetAnchor(inkEAnchor.Centered);
      t.SetAnchorPoint(0.5, 0.5);
      return;
    }
    this.m_fullscreen = false;

    // Left: the picture (or ON DEMAND's lists). Right: the panel, 140 px wide.
    let margin = 8.0 * px;
    let panelW = 140.0 * px;
    let maxW = area.X - 3.0 * margin - panelW;
    let h = SamuraiOSStyle.SnapDown(MinF(area.Y - 2.0 * margin, maxW * 9.0 / 16.0));
    let w = SamuraiOSStyle.SnapDown(h * 16.0 / 9.0);
    let top = SamuraiOSStyle.Snap((area.Y - h) / 2.0);
    this.Picture(screen, shell, margin, top, w, h);
    this.Controls(screen, shell, margin + w + margin, top, area.X - (margin + w + margin) - margin, h);
  }

  // The picture in a well (the design system's picture frame): the live channel, the clip
  // playing, or ON DEMAND's series or clip list.
  private final func Picture(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, x: Float, y: Float, w: Float, h: Float) -> Void {
    let box = new inkCanvas();
    box.SetName(n"tv_picture");
    box.SetSize(w, h);
    box.SetInteractive(false);
    box.Reparent(screen);
    SamuraiOSUi.Place(box, x, y);
    let black = new inkRectangle();
    SamuraiOSStyle.Fill(black);
    black.SetTintColor(new HDRColor(0.0, 0.0, 0.0, 1.0));
    black.SetInteractive(false);
    black.Reparent(box);
    if this.m_demand {
      let player = this.Player();
      if player.IsOn() {
        let video = player.Video();
        if IsDefined(video) {
          // The same video, moved into this screen (a rebuild must not restart it).
          SamuraiOSLog.Info("on demand: moving the video into the rebuilt screen");
          video.SetSize(w, h);
          video.Reparent(box);
        } else if player.WantsVideo() {
          // Made, placed and started in one go, in the order of the one-clip test that played.
          SamuraiOSLog.Info("on demand: step - making the video " + player.VideoPath());
          let made = new inkVideo();
          made.SetName(n"samuraios_show_video");
          made.SetAnchor(inkEAnchor.TopLeft);
          made.SetSize(w, h);
          made.SetInteractive(false);
          made.SetLoop(false);
          made.SetSyncToAudio(false);
          made.SetVideoPath(ResRef.FromString(player.VideoPath()));
          made.Reparent(box);
          made.Play();
          player.SetVideo(made);
        }
      } else {
        this.Library(box, shell, w, h);
      }
      SamuraiOSUi.Well(box, w, h);
      return;
    }
    let channel = this.m_channels[this.m_index];
    if IsDefined(channel) {
      let image = new inkImage();
      image.SetName(channel.ChannelWidget());
      image.SetAtlasResource(SamuraiOSTVApp.ChannelAtlas(channel.ChannelWidget(), this.m_index));
      image.SetTexturePart(n"whole");
      image.SetFitToContent(false);
      image.SetAnchor(inkEAnchor.TopLeft);
      image.SetSize(w, h);
      image.SetInteractive(false);
      image.Reparent(box);
    }
    SamuraiOSUi.Well(box, w, h);
  }

  // ON DEMAND's lists, two columns of buttons in the picture: the series, or a series' clips
  // (PLAY ALL first, then each clip numbered: several are just "Intro").
  private final func Library(box: ref<inkCanvas>, shell: ref<SamuraiOSShell>, w: Float, h: Float) -> Void {
    let m = shell.Metrics();
    let px = SamuraiOSStyle.Pixel();
    let names: array<String>;
    let labels: array<String>;
    if this.m_series < 0 {
      let s = 0;
      while s < SamuraiOSShowCatalogue.SeriesCount() {
        ArrayPush(names, "samuraios/tv/series/" + ToString(s));
        ArrayPush(labels, StrUpper(SamuraiOSShowCatalogue.SeriesTitle(s)));
        s += 1;
      }
    } else {
      // The way back to the shows, first in the list, where the eye already is (2026-12-16, the
      // user found no way back: it was only in the panel on the right; as the Journal's
      // "< CATEGORIES" row).
      ArrayPush(names, "samuraios/tv/series_back");
      ArrayPush(labels, "< SHOWS");
      ArrayPush(names, "samuraios/tv/play_all");
      ArrayPush(labels, "PLAY ALL");
      let clips = SamuraiOSShowCatalogue.SeriesClips(this.m_series);
      let i = 0;
      while i < ArraySize(clips) {
        ArrayPush(names, "samuraios/tv/clip/" + ToString(i));
        ArrayPush(labels, ToString(i + 1) + ". " + StrUpper(SamuraiOSShowCatalogue.ClipTitle(clips[i])));
        i += 1;
      }
    }
    let pad = 6.0 * px;
    let gap = 4.0 * px;
    let rows = Max((ArraySize(names) + 1) / 2, 3);
    let bw = SamuraiOSStyle.SnapDown((w - 2.0 * pad - gap) / 2.0);
    let bh = SamuraiOSStyle.SnapDown(MinF(30.0 * px, (h - 2.0 * pad - Cast<Float>(rows - 1) * gap) / Cast<Float>(rows)));
    let font = m.Font(85.0);
    let i = 0;
    while i < ArraySize(names) {
      let col = i % 2;
      let row = i / 2;
      SamuraiOSUi.LabelButton(shell, box, names[i], labels[i], font, pad + Cast<Float>(col) * (bw + gap),
        pad + Cast<Float>(row) * (bh + gap), bw, bh);
      i += 1;
    }
  }

  // The panel on the right: the LIVE / ON DEMAND tabs, then what the mode needs.
  private final func Controls(screen: ref<inkCanvas>, shell: ref<SamuraiOSShell>, x: Float, y: Float, w: Float, h: Float) -> Void {
    let m = shell.Metrics();
    let px = SamuraiOSStyle.Pixel();
    let panel = SamuraiOSUi.Panel(screen, w, h, SamuraiOSStyle.Label());
    SamuraiOSUi.Place(panel, x, y);
    let pw = panel.GetWidth();
    let pad = 7.0 * px;
    let inner = pw - 2.0 * pad;
    // Each step down is the height of what is above it, so nothing overlaps at any text size.
    let nameFont = this.m_demand ? m.Font(95.0) : m.Font(110.0);   // smaller in ON DEMAND, so its rows fit
    let smallFont = m.Font(75.0);
    let bw = SamuraiOSStyle.SnapDown((inner - 4.0 * px) / 2.0);
    let bh = SamuraiOSStyle.Snap(MaxF(22.0 * px, SamuraiOSMetrics.LineH(m.Font(120.0)) + m.U(20.0)));
    let tabFont = m.Font(70.0);
    let tabH = SamuraiOSStyle.Snap(MaxF(16.0 * px, SamuraiOSMetrics.LineH(tabFont) + m.U(16.0)));

    // The tabs: the chosen one outlined in the selection colour.
    let live = SamuraiOSUi.LabelButton(shell, panel, "samuraios/tv/mode_live", "LIVE", tabFont, pad, pad, bw, tabH);
    let demand = SamuraiOSUi.LabelButton(shell, panel, "samuraios/tv/mode_demand", "ON DEMAND", tabFont,
      pad + bw + 4.0 * px, pad, bw, tabH);
    SamuraiOSUi.RowSelected(this.m_demand ? demand : live, bw, tabH);
    let yy = pad + tabH + 4.0 * px;

    // Name (two lines at most) and the line under it.
    let title = "";
    let sub = "";
    let player = this.Player();
    if !this.m_demand {
      let channel = this.m_channels[this.m_index];
      title = IsDefined(channel) ? GetLocalizedText(channel.LocalizedName()) : "";
      sub = "CH " + ToString(this.m_index + 1) + " / " + ToString(ArraySize(this.m_channels));
    } else if player.IsOn() {
      title = SamuraiOSShowCatalogue.ClipTitle(player.Clip());
      if this.m_series >= 0 { title = SamuraiOSShowCatalogue.SeriesTitle(this.m_series) + ": " + title; }
      sub = "CLIP " + ToString(player.Position() + 1) + " / " + ToString(player.QueueSize());
    } else if this.m_series >= 0 {
      title = SamuraiOSShowCatalogue.SeriesTitle(this.m_series);
      let clips = SamuraiOSShowCatalogue.SeriesClips(this.m_series);
      sub = ToString(ArraySize(clips)) + " CLIPS";
    } else {
      title = "Shows";
      sub = ToString(SamuraiOSShowCatalogue.SeriesCount()) + " SERIES";
    }
    let name = SamuraiOSStyle.WrappedText(panel, title, nameFont, SamuraiOSStyle.Accent(), inner, 2);
    name.SetHorizontalAlignment(textHorizontalAlignment.Left);
    name.SetJustificationType(textJustificationType.Left);
    SamuraiOSUi.Place(name, pad, yy);
    yy += 2.0 * SamuraiOSMetrics.LineH(nameFont);
    let number = SamuraiOSStyle.Text(panel, sub, smallFont, SamuraiOSStyle.Dim());
    SamuraiOSUi.Place(number, pad, yy);
    yy += SamuraiOSMetrics.LineH(smallFont) + 2.0 * px;

    // The rows below must fit above the panel's lower edge at every text size (2026-12-28: at LARGE,
    // FULL SCREEN lay over LIVE's volume buttons). Where LIVE's volume does not fit on two lines it
    // takes ON DEMAND's one row, and where three rows still do not fit they get lower.
    let gap = 4.0 * px;
    let space = panel.GetHeight() - pad - yy;
    this.m_volumeShort = this.m_demand
      || 3.0 * bh + 12.0 * px + SamuraiOSMetrics.LineH(smallFont) + gap > space;
    if this.m_volumeShort { bh = MinF(bh, SamuraiOSStyle.SnapDown((space - 2.0 * gap) / 3.0)); }
    let bottom = panel.GetHeight() - pad - bh;
    if !this.m_demand {
      // LIVE: channel < >, VOLUME n% and - +, FULL SCREEN at the bottom.
      this.Button(panel, shell, "samuraios/tv/prev", "@left", pad, yy, bw, bh);
      this.Button(panel, shell, "samuraios/tv/next", "@right", pad + bw + 4.0 * px, yy, bw, bh);
      if this.m_volumeShort {
        this.m_volumeText = this.ValueRow(panel, shell, "vol", this.VolumeLabel(), pad, yy + bh + gap, inner, bh);
        SamuraiOSUi.LabelButton(shell, panel, "samuraios/tv/fullscreen", "FULL SCREEN", m.Font(80.0), pad, bottom, inner, bh);
        return;
      }
      yy += bh + 10.0 * px;
      let vol = SamuraiOSStyle.Text(panel, this.VolumeLabel(), smallFont, SamuraiOSStyle.Label());
      SamuraiOSUi.Place(vol, pad, yy);
      this.m_volumeText = vol;
      yy += SamuraiOSMetrics.LineH(smallFont) + 2.0 * px;
      this.Button(panel, shell, "samuraios/tv/vol_down", "-", pad, yy, bw, bh);
      this.Button(panel, shell, "samuraios/tv/vol_up", "+", pad + bw + 4.0 * px, yy, bw, bh);
      SamuraiOSUi.LabelButton(shell, panel, "samuraios/tv/fullscreen", "FULL SCREEN", m.Font(80.0), pad, bottom, inner, bh);
      return;
    }

    // ON DEMAND: one button height per row, so all of it fits the panel (2026-12-05: the volume
    // buttons sat under STOP / the bottom buttons). Volume is one row, the value between - and +,
    // changed in place (no rebuild while a clip plays). A/V sync is in Settings.
    if player.IsOn() {
      // [<] [STOP] [>]
      let third = SamuraiOSStyle.SnapDown((inner - 2.0 * gap) / 3.0);
      let prev = SamuraiOSUi.SmallButton(shell, panel, "samuraios/tv/clip_prev", "@left", m.Font(120.0), pad, yy, third, bh);
      SamuraiOSUi.LabelButton(shell, panel, "samuraios/tv/stop", "STOP", m.Font(75.0), pad + third + gap, yy, third, bh);
      let next = SamuraiOSUi.SmallButton(shell, panel, "samuraios/tv/clip_next", "@right", m.Font(120.0),
        pad + 2.0 * (third + gap), yy, third, bh);
      SamuraiOSUi.SetEnabled(prev, player.Position() > 0);
      SamuraiOSUi.SetEnabled(next, player.Position() + 1 < player.QueueSize());
      yy += bh + gap;
    }
    // (The "< SHOWS" button that sat here is now the first button of the clip list: Library.)
    // Volume of the sound track (the voices follow the game's dialogue volume).
    this.m_volumeText = this.ValueRow(panel, shell, "vol", this.VolumeLabel(), pad, yy, inner, bh);
    yy += bh + gap;
    if player.IsOn() {
      SamuraiOSUi.LabelButton(shell, panel, "samuraios/tv/fullscreen", "FULL SCREEN", m.Font(80.0), pad, MaxF(yy, bottom), inner, bh);
    }
  }

  private final func VolumeLabel() -> String {
    return (this.m_volumeShort ? "VOL " : "VOLUME ") + ToString(this.Volume()) + "%";
  }

  // [-] value [+] in one row: buttons <key>_down / <key>_up, the value text returned (to update).
  private final func ValueRow(panel: ref<inkCanvas>, shell: ref<SamuraiOSShell>, key: String, value: String,
    x: Float, y: Float, w: Float, h: Float) -> ref<inkText> {
    let m = shell.Metrics();
    let bw = SamuraiOSStyle.SnapDown(w * 0.27);
    SamuraiOSUi.SmallButton(shell, panel, "samuraios/tv/" + key + "_down", "-", m.Font(120.0), x, y, bw, h);
    SamuraiOSUi.SmallButton(shell, panel, "samuraios/tv/" + key + "_up", "+", m.Font(120.0), x + w - bw, y, bw, h);
    // A fixed box between the buttons, the text centred in it (Place resets the anchor point,
    // so centring by anchor put the text's left edge at the middle: seen 2026-12-05).
    let font = m.Font(70.0);
    let gap = 2.0 * SamuraiOSStyle.Pixel();
    let t = SamuraiOSStyle.OneLine(panel, value, font, SamuraiOSStyle.Label(), w - 2.0 * bw - 2.0 * gap);
    t.SetHorizontalAlignment(textHorizontalAlignment.Center);
    t.SetJustificationType(textJustificationType.Center);
    SamuraiOSUi.Place(t, x + bw + gap, y + (h - SamuraiOSMetrics.LineH(font)) / 2.0);
    return t;
  }


  // A button with a chevron ("@left" / "@right") or a short text label.
  private final func Button(parent: ref<inkCompoundWidget>, shell: ref<SamuraiOSShell>, name: String, label: String,
    x: Float, y: Float, w: Float, h: Float) -> Void {
    SamuraiOSUi.SmallButton(shell, parent, name, label, shell.Metrics().Font(120.0), x, y, w, h);
  }

  // ---- presses

  public func OnPress(action: String, shell: ref<SamuraiOSShell>) -> Void {
    let player = this.Player();
    let tablet = this.Tablet();
    // Volume: the text changes in place (no rebuild, so a clip is not disturbed).
    if Equals(action, "vol_down") || Equals(action, "vol_up") {
      this.SetVolume(this.Volume() + (Equals(action, "vol_up") ? 25 : -25));
      let t = this.m_volumeText;
      if IsDefined(t) { t.SetText(this.VolumeLabel()); }
      return;
    }
    if Equals(action, "fullscreen") { this.m_fullscreen = !this.m_fullscreen; this.Rebuild(); return; }
    // The tabs.
    if Equals(action, "mode_live") || Equals(action, "mode_demand") {
      let demand = Equals(action, "mode_demand");
      if Equals(demand, this.m_demand) { return; }
      this.m_demand = demand;
      this.m_fullscreen = false;
      if demand {
        this.Stop();
        this.m_series = -1;
      } else {
        player.Stop(tablet, "LIVE chosen");
        this.Play();
      }
      SamuraiOSLog.Info("tv: " + (demand ? "ON DEMAND" : "LIVE"));
      this.Rebuild();
      return;
    }
    if this.m_demand {
      if StrBeginsWith(action, "series/") {
        this.m_series = StringToInt(StrAfterFirst(action, "/"), -1);
        this.Rebuild();
        return;
      }
      if Equals(action, "series_back") { this.m_series = -1; this.Rebuild(); return; }
      if (Equals(action, "play_all") || StrBeginsWith(action, "clip/")) && this.m_series >= 0 {
        let pos = Equals(action, "play_all") ? 0 : StringToInt(StrAfterFirst(action, "/"), 0);
        let clips = SamuraiOSShowCatalogue.SeriesClips(this.m_series);
        if !Equals(action, "play_all") {
          // One clip: a queue of just that clip.
          let one: array<Int32>;
          ArrayPush(one, clips[Clamp(pos, 0, ArraySize(clips) - 1)]);
          clips = one;
          pos = 0;
        }
        // In steps, one per frame, each logged first (2026-12-05: the game crashed three times in
        // the frame a clip was started, before any of its log lines reached the disk): this
        // press only queues it; FrameTick starts it next frame and rebuilds the frame after.
        this.m_startClips = clips;
        this.m_startPos = pos;
        this.m_startStep = 1;
        SamuraiOSLog.Info("on demand: step - clip start queued (" + ToString(ArraySize(clips)) + " clip(s) from "
          + ToString(pos + 1) + ")");
        return;
      }
      if Equals(action, "clip_prev") || Equals(action, "clip_next") {
        if player.Step(tablet, Equals(action, "clip_next") ? 1 : -1) { this.Rebuild(); }
        return;
      }
      if Equals(action, "stop") {
        player.Stop(tablet, "STOP pressed");
        this.m_fullscreen = false;
        this.Rebuild();
        return;
      }
      return;
    }
    let count = ArraySize(this.m_channels);
    if count == 0 { return; }
    if Equals(action, "prev") { this.m_index = (this.m_index - 1 + count) % count; this.Play(); this.Rebuild(); return; }
    if Equals(action, "next") { this.m_index = (this.m_index + 1) % count; this.Play(); this.Rebuild(); return; }
  }
}
