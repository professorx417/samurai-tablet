// SamuraiOS TV, ON DEMAND: plays the game's own TV shows from Samurai's catalogue
// (ShowCatalogue.reds, generated from parked\shows), one clip or a whole series.
//
// A CLIP is three things kept together by the video's clock:
//   picture  the show's video (.bk2) in an inkVideo, which the TV app places in its picture
//            area (TV.reds Picture; the same video is moved, not remade, when the screen is
//            rebuilt, so a volume press or a notice does not restart it)
//   sound    the show's sound track (music, effects), from the tablet through the audio
//            plugin's moving sound path, as live TV (Computer.SamuraiTVPlayAudio)
//   voices   the characters' lines: dialogue events on the tablet's computer, each started when
//            the video reaches its time (and seeked into, if late)
//
// Measured in the tests (2026-12-05): the video plays (480 x 270, 15 frames/s); lines were sent
// within 22 ms of their time; the video loops at its end even with SetLoop(false), so the end is
// taken from the frame count. STOP: the audio plugin replays every line on its own emitter (the
// TV sound's), so the stop event to the tablet, AudioSystem.Stop "vo_matrix" and removing a
// speaker entity never cut a line (2026-12-05). Samurai's newer plugin keeps the lines it
// replayed, and its voice clear (SamuraiTVVoiceClear) cuts them: confirmed 2026-12-06. Each
// line is announced to the plugin just before it is played (SamuraiTVVoiceSeek), and only
// announced lines are replayed, so other people's voices stay with them. Every step is logged
// ("on demand: ...").
//
// A/V SYNC (the voices' lead, in tenths of a second) is a setting (Settings app, SamuraiOSPrefs.AvSync),
// read at each clip's start. (A SYNC switch on the TV panel, -0.5 to +0.5 s, did not line the voices up:
// they are not off by one steady amount.)

module SamuraiOS.OnDemand
import SamuraiOS.Core.*
import SamuraiOS.Log.*
import SamuraiOS.Shows.*

public class SamuraiOSShowPlayer extends IScriptable {
  private let m_ready: Bool;
  private let m_queue: array<Int32>;   // clips, in play order
  private let m_pos: Int32;            // into m_queue
  private let m_clip: Int32;           // the clip playing; -1 = none
  private let m_phase: Int32;          // 0 stopped, 2 playing
  private let m_video: ref<inkVideo>;
  private let m_ats: array<Float>;
  private let m_durations: array<Float>;
  private let m_ids: array<String>;
  private let m_community: array<Bool>;
  private let m_next: Int32;           // the next voice line to start
  private let m_soundStarted: Bool;
  private let m_seenPlaying: Bool;
  private let m_videoStarted: Bool;   // the TV app made and played it (SetVideo)
  private let m_videoFrames: Int32;   // frames since then
  private let m_frames: Int32;         // frames since the clip was asked for
  private let m_lastLog: Int32;        // the video second last logged
  private let m_spoken: array<CRUID>;
  private let m_leadTenths: Int32;

  private final func Ready() -> Void {
    if this.m_ready { return; }
    this.m_ready = true;
    this.m_clip = -1;
  }

  public final func IsOn() -> Bool { this.Ready(); return this.m_clip >= 0; }
  public final func Clip() -> Int32 { this.Ready(); return this.m_clip; }
  public final func Position() -> Int32 { return this.m_pos; }
  public final func QueueSize() -> Int32 { return ArraySize(this.m_queue); }
  public final func Video() -> ref<inkVideo> { return this.m_video; }
  // A clip ready for its picture that has none yet: the TV app makes it (VideoPath), plays it,
  // and hands it over (SetVideo).
  public final func WantsVideo() -> Bool { return this.IsOn() && this.m_phase == 2 && !IsDefined(this.m_video); }
  public final func VideoPath() -> String { return SamuraiOSShowCatalogue.ClipVideo(this.m_clip); }
  public final func SetVideo(video: ref<inkVideo>) -> Void {
    this.m_video = video;
    this.m_videoStarted = true;
    this.m_videoFrames = 0;
    SamuraiOSLog.Info("on demand: video made and started");
  }

  // Plays `clips` from `pos`.
  public final func Start(tablet: ref<Computer>, clips: array<Int32>, pos: Int32) -> Void {
    this.Ready();
    this.Stop(tablet, "a new start");
    this.m_queue = clips;
    this.m_pos = Clamp(pos, 0, ArraySize(clips) - 1);
    this.PlayCurrent(tablet);
  }

  // Another clip in the queue (-1 / +1); false at either end.
  public final func Step(tablet: ref<Computer>, delta: Int32) -> Bool {
    let pos = this.m_pos + delta;
    if !this.IsOn() || pos < 0 || pos >= ArraySize(this.m_queue) { return false; }
    this.StopClip(tablet, "skipped");
    this.m_pos = pos;
    this.PlayCurrent(tablet);
    return true;
  }

  public final func Stop(tablet: ref<Computer>, why: String) -> Void {
    this.Ready();
    if this.m_clip < 0 { return; }
    this.StopClip(tablet, why);
    this.m_clip = -1;
    this.m_phase = 0;
    ArrayClear(this.m_queue);
  }

  private final func PlayCurrent(tablet: ref<Computer>) -> Void {
    let clip = this.m_queue[this.m_pos];
    this.m_clip = clip;
    SamuraiOSLog.Info("on demand: step - reading clip " + ToString(clip) + "'s voice lines");
    this.m_ats = SamuraiOSShowCatalogue.ClipLineAts(clip);
    this.m_durations = SamuraiOSShowCatalogue.ClipLineDurations(clip);
    this.m_ids = SamuraiOSShowCatalogue.ClipLineIds(clip);
    this.m_community = SamuraiOSShowCatalogue.ClipLineCommunity(clip);
    this.m_next = 0;
    this.m_soundStarted = false;
    this.m_seenPlaying = false;
    this.m_videoStarted = false;
    this.m_frames = 0;
    this.m_lastLog = -1;
    this.m_leadTenths = SamuraiOSPrefs.AvSync();
    // The video itself is made by the TV app (TV.reds Picture), placed and started in one go,
    // in the order of the one-clip test that played (2026-12-05: two crashes after the video
    // was made here, before it had a place on the screen). WantsVideo tells it when.
    this.m_video = null;
    this.m_phase = 2;
    SamuraiOSLog.Info("on demand: clip " + ToString(this.m_pos + 1) + " / " + ToString(ArraySize(this.m_queue)) + " '"
      + SamuraiOSShowCatalogue.ClipTitle(clip) + "' (clip " + ToString(clip) + "), " + ToString(ArraySize(this.m_ats))
      + " voice lines, lead " + ToString(this.m_leadTenths) + " tenth(s)");
  }

  // Stops this clip's picture, sound and voices (the queue stays).
  private final func StopClip(tablet: ref<Computer>, why: String) -> Void {
    // Only a started video is stopped: the game crashed (a null read) when a video that had not
    // been played yet was asked for its summary (2026-12-05); Stop() is kept to the same rule.
    if IsDefined(this.m_video) && this.m_videoStarted { this.m_video.Stop(); }
    this.m_videoStarted = false;
    let n = ArraySize(this.m_spoken);
    if IsDefined(tablet) {
      // The voice: the plugin's voice clear cuts the line it replays (2026-12-06). The stop event
      // per line and the vo_matrix stop are kept for a line the plugin did not take.
      for id in this.m_spoken {
        let stop = new gameaudioeventsStopDialogLine();
        stop.stringId = id;
        stop.fadeOut = 0.05;
        tablet.QueueEvent(stop);
      }
      if n > 0 {
        GameInstance.GetAudioSystem(tablet.GetGame()).Stop(n"vo_matrix", tablet.GetEntityID());
        SamuraiTVVoiceClear();
      }
      if this.m_soundStarted { tablet.SamuraiTVStopAudio(StringToName(SamuraiOSShowCatalogue.ClipSound(this.m_clip))); }
    }
    ArrayClear(this.m_spoken);
    SamuraiOSLog.Info("on demand: clip stopped (" + why + "): " + ToString(this.m_next) + " voice line(s) started, "
      + ToString(n) + " stop event(s), a vo_matrix stop and the plugin's voice clear");
    this.m_soundStarted = false;
  }

  // Every frame while TV is open. Returns true when the screen should be rebuilt (the clip
  // changed or the queue ended).
  public final func FrameTick(tablet: ref<Computer>) -> Bool {
    this.Ready();
    if this.m_clip < 0 || !IsDefined(tablet) { return false; }
    this.m_frames += 1;
    let video = this.m_video;
    // Not made yet, or made this frame: the summary is read from the next frame on (asking a
    // video that has not started crashed the game, 2026-12-05).
    if !IsDefined(video) { return false; }
    this.m_videoFrames += 1;
    if this.m_videoFrames < 2 { return false; }
    let info = video.GetVideoWidgetSummary();
    let playing = video.IsPlayingVideo();
    let valid = info.totalFrames > 0u && info.frameRate > 0u;
    let now = Cast<Float>(info.currentTimeMs) / 1000.0;
    let second = Cast<Int32>(now);
    if valid && (this.m_lastLog < 0 || second / 5 != this.m_lastLog / 5) {
      this.m_lastLog = second;
      SamuraiOSLog.Info("on demand: video " + ToString(now) + " s (frame " + ToString(info.currentFrame) + " / "
        + ToString(info.totalFrames) + " = " + ToString(Cast<Float>(info.currentFrame) / Cast<Float>(info.frameRate))
        + " s at " + ToString(info.frameRate) + "/s), playing " + ToString(playing));
    }
    // The end, by the frame count (it loops by itself, and a looped "0 / 0" summary comes between).
    if valid && this.m_seenPlaying && info.currentFrame + 1u >= info.totalFrames {
      this.StopClip(tablet, "the clip ended");
      if this.m_pos + 1 < ArraySize(this.m_queue) {
        this.m_pos += 1;
        this.PlayCurrent(tablet);
      } else {
        SamuraiOSLog.Info("on demand: the queue ended");
        this.m_clip = -1;
        this.m_phase = 0;
        ArrayClear(this.m_queue);
      }
      return true;
    }
    if !playing {
      if this.m_frames == 600 && !this.m_seenPlaying { SamuraiOSLog.Info("on demand: the video has not started after 600 frames"); }
      return false;
    }
    this.m_seenPlaying = true;
    if !this.m_soundStarted {
      this.m_soundStarted = true;
      tablet.SamuraiTVPlayAudio(StringToName(SamuraiOSShowCatalogue.ClipSound(this.m_clip)));
      SamuraiOSLog.Info("on demand: sound track started at " + ToString(now) + " s");
    }
    let t = now + Cast<Float>(this.m_leadTenths) / 10.0;
    while this.m_next < ArraySize(this.m_ats) && this.m_ats[this.m_next] <= t {
      let i = this.m_next;
      this.m_next += 1;
      if t < this.m_ats[i] + this.m_durations[i] { this.Speak(tablet, i, t - this.m_ats[i]); }
    }
    return false;
  }

  private final func Speak(tablet: ref<Computer>, i: Int32, seek: Float) -> Void {
    let event = new DialogLineEvent();
    event.data.stringId = HashToCRUID(StringToUint64(this.m_ids[i]));
    event.data.context = this.m_community[i] ? locVoiceoverContext.Vo_Context_Community : locVoiceoverContext.Vo_Context_Quest;
    // Spoken: heard from the tablet. (The catalogue marks every line GlobalTV, the TV voice route:
    // tried 2026-12-05, silent from the tablet.)
    event.data.expression = locVoiceoverExpression.Vo_Expression_Spoken;
    event.data.customVoEvent = n"None";
    event.data.seekTime = MaxF(seek, 0.0);
    event.data.playbackSpeedParameter = 1.0;
    ArrayPush(this.m_spoken, event.data.stringId);
    // Announced to the audio plugin first: it replays only announced lines (on the TV sound's
    // emitter, so STOP can cut them) and leaves everyone else's voice alone. Length 0: the
    // plugin's own end-cut by length stays off.
    SamuraiTVVoiceSeek(MaxF(seek, 0.0), 0.0);
    tablet.QueueEvent(event);
    SamuraiOSLog.Info("on demand: line " + ToString(i + 1) + " / " + ToString(ArraySize(this.m_ats)) + " ("
      + this.m_ids[i] + "), seek " + ToString(seek) + " s");
  }
}
