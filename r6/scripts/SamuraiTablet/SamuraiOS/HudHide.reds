// SamuraiOS HUD hide: while the tablet is out AND a call rings or runs, the game's
// holocall window, its incoming-call notification, its subtitles and its dialogue reply
// choices are made invisible
// (opacity 0). The VR port shows those HUD pieces on floating panels in front of you
// (and over the tablet); SamuraiOS shows the same instead: the call and subtitles on
// the tablet's call view, the reply choices on the panel below the tablet (Panel.reds).
// The choices only: the game's other prompts (pick up, open...) are separate and stay. Put the
// tablet away and they come back as they were. Only opacity changes: the game still runs, shows and hides them,
// and the audio is untouched.
//
// "Tablet out" = the tablet is attached to your hand (see TabletOut); "a call" =
// the game phone's call state (SamuraiOSPhone.CallActive: incoming or in call).
//
// The HUD pieces register themselves when the game builds them (wraps of their
// OnInitialize below); a 0.1 s tick then follows the tablet and keeps them hidden
// (re-applied every tick, in case a game animation changes the opacity).

module SamuraiOS.HudHide
import SamuraiOS.Log.*
import SamuraiOS.Phone.*

public class SamuraiOSHudHide extends ScriptableSystem {
  private let m_widgets: array<wref<inkWidget>>;
  private let m_saved: array<Float>;      // the opacity before hiding
  private let m_hidden: Bool;
  private let m_ticking: Bool;
  // A piece lent out (the choice list, moved onto the panel under the tablet by
  // Panel.reds): its opacity is left alone while lent, and it is hidden again here
  // the moment it comes back.
  private let m_lent: wref<inkWidget>;

  public static func Get() -> ref<SamuraiOSHudHide> {
    return GameInstance.GetScriptableSystemsContainer(GetGameInstance())
      .Get(n"SamuraiOS.HudHide.SamuraiOSHudHide") as SamuraiOSHudHide;
  }

  // The tablet is in your hand: the tablet's own flag (Tablet\Input.reds),
  // set by its Lua from the moment it attaches to your hand until it is put away,
  // whenever it is out.
  public static func TabletOut() -> Bool {
    let player = GetPlayer(GetGameInstance());
    return IsDefined(player) && player.samuraiTabletHeld;
  }

  // The tablet is on its way back after a game menu (Tablet\Input.reds): for the HUD it
  // counts as out, so the call does not flash on the HUD before the tablet is back.
  public static func TabletReturning() -> Bool {
    let player = GetPlayer(GetGameInstance());
    return IsDefined(player) && player.samuraiTabletReturning;
  }

  public final func Register(widget: ref<inkWidget>, name: String) -> Void {
    if !IsDefined(widget) { return; }
    this.DropDead();
    let i = 0;
    while i < ArraySize(this.m_widgets) {
      if this.m_widgets[i] == widget { return; }
      i += 1;
    }
    ArrayPush(this.m_widgets, widget);
    ArrayPush(this.m_saved, widget.GetOpacity());
    if this.m_hidden { widget.SetOpacity(0.0); }
    SamuraiOSLog.Info("hud hide: following the " + name + " HUD");
    this.Schedule();
  }

  // The piece is somewhere else now: its opacity is not touched until Unlend.
  public final func Lend(widget: wref<inkWidget>) -> Void { this.m_lent = widget; }

  // Back in its place: hidden again at once if the HUD pieces are hidden now.
  public final func Unlend() -> Void {
    let w = this.m_lent;
    this.m_lent = null;
    if this.m_hidden && IsDefined(w) { w.SetOpacity(0.0); }
  }

  public final func Tick() -> Void {
    this.m_ticking = false;
    this.DropDead();
    // Only while the tablet's call view takes over: tablet in hand and a call
    // ringing or running. Any other time the subtitles stay where they always are.
    let out = (SamuraiOSHudHide.TabletOut() || SamuraiOSHudHide.TabletReturning())
      && SamuraiOSPhone.CallActive();
    if out && !this.m_hidden {
      this.m_hidden = true;
      let i = 0;
      while i < ArraySize(this.m_widgets) {
        let w = this.m_widgets[i];
        if IsDefined(w) { this.m_saved[i] = w.GetOpacity(); }
        i += 1;
      }
      SamuraiOSLog.Info("hud hide: tablet out during a call - holocall, subtitle and choice HUD hidden");
    } else if !out && this.m_hidden {
      this.m_hidden = false;
      let i = 0;
      while i < ArraySize(this.m_widgets) {
        let w = this.m_widgets[i];
        if IsDefined(w) { w.SetOpacity(this.m_saved[i]); }
        i += 1;
      }
      SamuraiOSLog.Info("hud hide: tablet away or call over - holocall, subtitle and choice HUD back");
    }
    if this.m_hidden {
      for w in this.m_widgets {
        if IsDefined(w) && w != this.m_lent && w.GetOpacity() > 0.0 { w.SetOpacity(0.0); }
      }
    }
    this.Schedule();
  }

  private final func Schedule() -> Void {
    if this.m_ticking || ArraySize(this.m_widgets) == 0 { return; }
    this.m_ticking = true;
    let callback = new SamuraiOSHudHideTick();
    callback.system = this;
    GameInstance.GetDelaySystem(GetGameInstance()).DelayCallback(callback, 0.1, false);
  }

  // Forget HUD pieces the game has freed (a new game or load builds new ones).
  private final func DropDead() -> Void {
    let i = ArraySize(this.m_widgets) - 1;
    while i >= 0 {
      if !IsDefined(this.m_widgets[i]) {
        ArrayErase(this.m_widgets, i);
        ArrayErase(this.m_saved, i);
      }
      i -= 1;
    }
  }
}

public class SamuraiOSHudHideTick extends DelayCallback {
  public let system: wref<SamuraiOSHudHide>;
  public func Call() -> Void {
    let s = this.system;
    if IsDefined(s) { s.Tick(); }
  }
}

// The holocall window (the game's phone HUD: contact video or portrait, name).
@wrapMethod(HoloAudioCallLogicController)
protected cb func OnInitialize() -> Bool {
  let result = wrappedMethod();
  let hide = SamuraiOSHudHide.Get();
  if IsDefined(hide) { hide.Register(this.GetRootWidget(), "holocall"); }
  return result;
}

// The main subtitles (not the overhead chatter above people's heads).
@wrapMethod(SubtitlesGameController)
protected cb func OnInitialize() -> Bool {
  let result = wrappedMethod();
  let hide = SamuraiOSHudHide.Get();
  if IsDefined(hide) { hide.Register(this.GetRootWidget(), "subtitle"); }
  return result;
}

// The dialogue reply choices (the game's choice list; the VR port's floating panel).
@wrapMethod(dialogWidgetGameController)
protected cb func OnInitialize() -> Bool {
  let result = wrappedMethod();
  let hide = SamuraiOSHudHide.Get();
  if IsDefined(hide) { hide.Register(this.GetRootWidget(), "dialogue choice"); }
  return result;
}

// The phone icon: the small phone / messages hint the game's phone HUD keeps on screen
// (NewHudPhoneGameController.phoneIconElement). It is always hidden: the tablet shows
// messages and calls. The rest of that HUD piece (the call window, the incoming-call notice,
// the contacts list) is a set of separate elements and stays, so calls still show on the HUD
// whenever the tablet is away (in a vehicle, in a scene). The game shows the icon only in
// ResolveVisibility (game-2.5.reds:452602), so it is hidden again right after each call of it.
// (The VR port's "Phone / messages" HUD piece hid all of it at once, the call too.)
@addField(NewHudPhoneGameController)
private let samuraiOSIconHidden: Bool;

@wrapMethod(NewHudPhoneGameController)
private final func ResolveVisibility() -> Void {
  wrappedMethod();
  let icon = this.phoneIconElement.widget;
  if IsDefined(icon) {
    icon.SetVisible(false);
    if !this.samuraiOSIconHidden {
      this.samuraiOSIconHidden = true;
      SamuraiOSLog.Info("hud hide: the phone icon is hidden (calls still show on the HUD)");
    }
  }
}

// The incoming-call notification on the HUD (the game's IncomingCallGameController).
@wrapMethod(IncomingCallGameController)
protected cb func OnInitialize() -> Bool {
  let result = wrappedMethod();
  let hide = SamuraiOSHudHide.Get();
  if IsDefined(hide) { hide.Register(this.GetRootWidget(), "incoming call"); }
  return result;
}
