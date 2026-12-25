// SamuraiOS tablet button: the left grip chords on the d-pad (2026-12-03/04).
//
//   left grip + d-pad down   show / hide the tablet (a tap; a hold does nothing)
//   left grip + d-pad up     pin the tablet in a vehicle, or set it down (2026-12-17,
//                            modules\tablet\pin.lua; while pinned only down works); until
//                            then the newest notification, now a tap on the status strip
//   left grip + d-pad left   HOME
//   left grip + d-pad right  the MAP; pressed on the MAP, back to the app before it
// Left and right take the tablet out first if it is away. (Until 2026-12-04 grip + up
// switched cursor control <-> walk + touch; cursor control was removed then.) The chords
// step aside in scenes, photo mode, braindance and a fight with a weapon drawn (the guard).
//
// Without the grip the d-pad is the game's own: d-pad down is PhoneInteract (a tap answers a
// ringing call, a hold opens the phone) and opens a notification; d-pad up uses a consumable;
// left is the pocket radio and right calls the vehicle.
// (Until 2026-12-03 d-pad down alone was the tablet button and replaced all of that, and Y
// switched the mode.)
//
// HOW THE PRESSES ARRIVE.
//   d-pad down  PhoneInteract and PhoneReject on the HUD phone (NewHudPhoneGameController,
//               and HudPhoneGameController for Songbird's calls), NotificationOpen(SMS) on
//               the notifications: each is held back while the press is a grip chord.
//   d-pad up    UseConsumable, to the player (PlayerPuppet.OnAction); the consumable
//               itself is held back in Tablet\Input.reds.
//   left/right  PocketRadio / CallVehicle, to the player. In a vehicle those aren't bound (the
//               vehicle contexts, r6\config\inputContexts.xml VehicleDriveBase): there left is
//               CycleLights and right ToggleVehCamera, heard the same way (2026-12-17: grip +
//               right switched the car's camera and the map never came). The game reads those
//               itself as well, so a chord holds them back where it acts on them: the camera
//               (DefaultTransition.IsVehicleCameraChangeBlocked) and the headlights
//               (VehicleComponent.OnVehicleCycleHeadLightsEvent), at the bottom of this file.
//   the grip    redscript cannot read the VR controllers; the CET side (modules\os\
//               tablet_button.lua) reads the left grip from the VR port every frame and
//               hands it over (SetGrip). A grip held before the d-pad press is always seen.
//
// THE HANDOVER BACK. Redscript cannot call the tablet's Lua either, so the chords are counted
// here and the CET side takes the counts every frame (Take, TakeShow): at most a frame later.

module SamuraiOS.TabletButton
import SamuraiOS.Core.*
import SamuraiOS.Log.*

public class SamuraiOSTabletButton extends ScriptableSystem {
  private let m_grip: Bool;          // the left grip is held (from the CET side)
  private let m_wanted: Int32;       // show / hide chords waiting for the CET side
  private let m_downOurs: Bool;      // the d-pad down press now going on is a chord
  private let m_downHeld: Bool;
  private let m_upOurs: Bool;        // the d-pad up press now going on is a chord
  private let m_leftOurs: Bool;      // ... left (HOME)
  private let m_rightOurs: Bool;     // ... right (MAP)
  private let m_leftUntil: Float;    // a left / right chord's press counts as ours until then
  private let m_rightUntil: Float;   // (engine time), for the vehicle's own reading of it
  private let m_showWanted: Int32;   // HOME / MAP chords: take the tablet out if it is away
  private let m_pinWanted: Int32;    // grip + up presses waiting for the CET side (pinning)

  public static func Get() -> ref<SamuraiOSTabletButton> {
    return GameInstance.GetScriptableSystemsContainer(GetGameInstance())
      .Get(n"SamuraiOS.TabletButton.SamuraiOSTabletButton") as SamuraiOSTabletButton;
  }

  // ---- from and to the CET side, every frame

  public final func SetGrip(held: Bool) -> Void {
    this.m_grip = held;
    let player = GetPlayer(this.GetGameInstance());
    if IsDefined(player) { player.samuraiTabletGrip = held; }
  }

  // PINNED (2026-12-17, the user's rule): the chords are for a tablet in the hand. While it is
  // pinned (modules\tablet\pin.lua) only grip + d-pad down counts, and puts it away; up, left
  // and right are the game's (a consumable, the vehicle's lights and camera). Set by the CET side
  // every frame, with the grip (which is then either free hand's: tablet_button.lua).
  private let m_pinned: Bool;
  public final func SetPinned(on: Bool) -> Void { this.m_pinned = on; }

  // ---- the guard (2026-12-04)
  //
  // Why the tablet may not come out now ("" = it may): a scripted scene of tier 3 or more
  // (dialogue sequences and cinematics; holocalls and ordinary play are tiers 0-2), photo
  // mode, a braindance. Also read by the CET side: it does not open the tablet then, and
  // puts it away when one starts (modules\tablet\tablet.lua).
  public final func Blocked() -> String {
    let game = this.GetGameInstance();
    let player = GetPlayer(game);
    if !IsDefined(player) { return "no player"; }
    let tier = PlayerPuppet.GetSceneTier(player);
    if tier >= 3 { return "a scene (tier " + ToString(tier) + ")"; }
    if GameInstance.GetPhotoModeSystem(game).IsPhotoModeActive() { return "photo mode"; }
    let hud = GameInstance.GetScriptableSystemsContainer(game).Get(n"HUDManager") as HUDManager;
    if IsDefined(hud) && hud.IsBraindanceActive() { return "braindance"; }
    return "";
  }

  // The vehicle V is at the wheel of, by its record's name ("Vehicle.v_sport2_quadra_type66_player"); "" on
  // foot, as a passenger, while getting in or out, and in a scripted scene. Read by the CET side: the tablet
  // waits in each vehicle where it was last let go of (modules\tablet\tablet.lua THE CAR KEEPS IT). The game
  // says Driving once V is seated (DriveEvents.OnEnter), DriverCombat with a weapon out at the wheel.
  public final func Driving() -> String {
    let game = this.GetGameInstance();
    let player = GetPlayer(game);
    if !IsDefined(player) { return ""; }
    let defs = GetAllBlackboardDefs().PlayerStateMachine;
    let board = GameInstance.GetBlackboardSystem(game).GetLocalInstanced(player.GetEntityID(), defs);
    if !IsDefined(board) { return ""; }
    let state = board.GetInt(defs.Vehicle);
    if state != EnumInt(gamePSMVehicle.Driving) && state != EnumInt(gamePSMVehicle.DriverCombat) { return ""; }
    let vehicle: wref<VehicleObject>;
    if !VehicleComponent.GetVehicle(game, player, vehicle) || !IsDefined(vehicle) || !vehicle.IsPlayerDriver() { return ""; }
    return TDBID.ToStringDEBUG(vehicle.GetRecordID());
  }

  // In a fight (the game's own combat state) with a weapon drawn, grip + up stays off: d-pad up
  // must heal then. Down, left and right still work, so the map can come out in a fight
  // (2026-12-16; until then every chord was off in a fight with a weapon drawn). The grip itself
  // already counts as not held while that hand holds something, such as the gun's foregrip
  // (modules\tablet\tablet.lua handOnGun, the VR port's VRHandHolds), so a hand on the gun
  // never takes the tablet out.
  private final func ChordBlocked(up: Bool) -> String {
    let why = this.Blocked();
    if StrLen(why) > 0 { return why; }
    if !up { return ""; }
    let player = GetPlayer(this.GetGameInstance());
    let psm = player.GetPlayerStateMachineBlackboard();
    if IsDefined(psm) && psm.GetInt(GetAllBlackboardDefs().PlayerStateMachine.Combat) == EnumInt(gamePSMCombat.InCombat) {
      let hands: array<wref<WeaponObject>>;
      ArrayPush(hands, ScriptedPuppet.GetWeaponRight(player));
      ArrayPush(hands, ScriptedPuppet.GetWeaponLeft(player));
      for weapon in hands {
        if IsDefined(weapon) && !WeaponObject.IsFists(weapon.GetItemID()) {
          return "combat with a weapon drawn (d-pad up heals)";
        }
      }
    }
    return "";
  }

  // A grip + up chord may be taken now (read when the game is about to use a consumable:
  // Tablet\Input.reds).
  public final func ChordNow() -> Bool {
    return this.m_grip && !this.m_pinned && StrLen(this.ChordBlocked(true)) == 0;
  }

  // The same for d-pad down (the phone's press: DownIsChord).
  public final func ChordNowDown() -> Bool {
    return this.m_grip && StrLen(this.ChordBlocked(false)) == 0;
  }

  // At a d-pad press: is it a chord? With the grip held but the guard against it, the press
  // goes to the game as usual, and the log says why.
  private final func Claim(what: String) -> Bool {
    if !this.m_grip { return false; }
    if this.m_pinned && !StrBeginsWith(what, "down") { return false; }   // pinned: only down (SetPinned)
    let why = this.ChordBlocked(Equals(what, "up"));
    if StrLen(why) > 0 {
      SamuraiOSLog.Info("tablet button: grip + d-pad " + what + " ignored: " + why);
      return false;
    }
    return true;
  }

  // ---- quick presses (2026-12-14)
  //
  // A chord within LockoutSeconds of the last chord that acted does nothing, and the log says
  // so. It is still held back from the game, like any chord. Two chords pressed close together
  // by mistake (HOME, then show / hide) put the tablet away right after it had been told to go
  // home, or right after it came out.
  public static func LockoutSeconds() -> Float { return 0.4; }
  private let m_acted: Bool;
  private let m_actedAt: Float;      // engine time, in seconds (it runs while the game is paused)

  private final func Act(what: String) -> Bool {
    let now = EngineTime.ToFloat(GameInstance.GetEngineTime(this.GetGameInstance()));
    let since = now - this.m_actedAt;
    if this.m_acted && since >= 0.0 && since < SamuraiOSTabletButton.LockoutSeconds() {
      SamuraiOSLog.Info("tablet button: grip + d-pad " + what + " ignored: " + FloatToStringPrec(since, 2) + " s after the last one");
      return false;
    }
    this.m_acted = true;
    this.m_actedAt = now;
    return true;
  }

  // The show / hide chords since the last call.
  public final func Take() -> Int32 {
    let n = this.m_wanted;
    this.m_wanted = 0;
    return n;
  }

  // ---- d-pad down

  // The HUD phone's PhoneInteract: true = a chord, held back from the phone. Counts the tap;
  // call it from one place only (NewHudPhoneGameController).
  public final func Down(type: gameinputActionType) -> Bool {
    if Equals(type, gameinputActionType.BUTTON_PRESSED) {
      this.m_downOurs = this.Claim("down");
      this.m_downHeld = false;
    } else if Equals(type, gameinputActionType.BUTTON_HOLD_COMPLETE) {
      if this.m_downOurs { this.m_downHeld = true; }
    } else if Equals(type, gameinputActionType.BUTTON_RELEASED) {
      let ours = this.m_downOurs;
      if ours && !this.m_downHeld && this.Act("down") {
        this.m_wanted += 1;
        SamuraiOSLog.Info("tablet button: grip + d-pad down - tablet show/hide");
      }
      this.m_downOurs = false;
      this.m_downHeld = false;
      return ours;
    }
    return this.m_downOurs;
  }

  // D-pad down while reply choices are up (2026-12-14). The game then reads the d-pad as the
  // choice controls (ChoiceScrollDown, r6\config\inputContexts.xml), so PhoneInteract never
  // comes and grip + down did nothing. The player hears ChoiceScrollDown too (registered below),
  // so the chord works here as well. The engine moves the choice highlight itself, with no
  // script in between, so the highlight still moves one step: it does not pick the reply. If
  // PhoneInteract ever comes for the same press as well, the lockout drops the second one, and
  // the log shows it.
  // It acts on the PRESS: the game sends ChoiceScrollDown only as BUTTON_PRESSED, never a
  // release (inputContexts.xml acceptedEvents; the first version waited for the release and
  // never acted, test of 2026-12-14 18:32).
  // Only while dialogue reply choices are really up (2026-12-16): the game sends ChoiceScrollDown
  // in ordinary play too, so every grip + down was taken here, on the press, and the usual
  // PhoneInteract path (on the release, which tells a tap from a hold) was dropped by the
  // lockout. The game's own list of reply choices: UIInteractions.DialogChoiceHubs.
  public final func ChoiceDown(type: gameinputActionType) -> Bool {
    if !Equals(type, gameinputActionType.BUTTON_PRESSED) { return false; }
    let bb = GameInstance.GetBlackboardSystem(this.GetGameInstance()).Get(GetAllBlackboardDefs().UIInteractions);
    if !IsDefined(bb) { return false; }
    let hubs = FromVariant<DialogChoiceHubs>(bb.GetVariant(GetAllBlackboardDefs().UIInteractions.DialogChoiceHubs));
    if ArraySize(hubs.choiceHubs) == 0 { return false; }
    if !this.Claim("down (reply choices up)") { return false; }
    if this.Act("down (reply choices up)") {
      this.m_wanted += 1;
      SamuraiOSLog.Info("tablet button: grip + d-pad down - tablet show/hide (reply choices up; the highlight may have moved)");
    }
    return true;
  }

  // The same press seen elsewhere (PhoneReject, the other phone, notifications): a chord?
  public final func DownIsChord(type: gameinputActionType) -> Bool {
    if Equals(type, gameinputActionType.BUTTON_PRESSED) { return this.ChordNowDown(); }
    return this.m_downOurs || this.ChordNowDown();
  }

  // ---- d-pad left and right

  // PocketRadio (left) and CallVehicle (right), to the player.
  // True = a chord, held back. Left goes HOME, right to the MAP (Core.reds
  // SamuraiOSShellRegistry.GoTo), with the tablet taken out first if it is away.
  public final func Side(type: gameinputActionType, right: Bool) -> Bool {
    if Equals(type, gameinputActionType.BUTTON_PRESSED) {
      let ours = this.Claim(right ? "right" : "left");
      if right { this.m_rightOurs = ours; } else { this.m_leftOurs = ours; }
      if ours && this.Act(right ? "right" : "left") {
        SamuraiOSLog.Info("tablet button: grip + d-pad " + (right ? "right - map" : "left - home"));
        this.m_showWanted += 1;
        let registry = SamuraiOSShellRegistry.Get();
        if IsDefined(registry) { registry.GoTo(right ? "map" : "home"); }
      }
      return ours;
    }
    let held = right ? this.m_rightOurs : this.m_leftOurs;
    if Equals(type, gameinputActionType.BUTTON_RELEASED) {
      // The vehicle reads the release itself (the camera toggles on it), maybe after this in the
      // same frame: the press stays ours a moment longer (VehicleSideIsChord).
      let until = EngineTime.ToFloat(GameInstance.GetEngineTime(this.GetGameInstance())) + 0.5;
      if right {
        if this.m_rightOurs { this.m_rightUntil = until; }
        this.m_rightOurs = false;
      } else {
        if this.m_leftOurs { this.m_leftUntil = until; }
        this.m_leftOurs = false;
      }
    }
    return held;
  }

  // In a vehicle (2026-12-17): is d-pad right (the camera) or left (the headlights) a chord now,
  // so the vehicle must leave it alone? Yes while the tablet grip is held and the guard allows
  // the chords, while a chord's press is going on, and for a moment after it.
  public final func VehicleSideIsChord(right: Bool) -> Bool {
    // The grip held, the guard not against (as for left / right); never while pinned (only down then).
    if !this.m_pinned && this.ChordNowDown() { return true; }
    let now = EngineTime.ToFloat(GameInstance.GetEngineTime(this.GetGameInstance()));
    if right { return this.m_rightOurs || now < this.m_rightUntil; }
    return this.m_leftOurs || now < this.m_leftUntil;
  }

  // HOME / MAP chords since the last call: the CET side takes the tablet out
  // if it is away.
  public final func TakeShow() -> Int32 {
    let n = this.m_showWanted;
    this.m_showWanted = 0;
    return n;
  }

  // The grip + up presses since the last call.
  public final func TakePin() -> Int32 {
    let n = this.m_pinWanted;
    this.m_pinWanted = 0;
    return n;
  }

  // ---- d-pad up

  // UseConsumable: true = a chord, held back.
  // Pinning (2026-12-17; modules\tablet\pin.lua): the press is counted for the CET
  // side (TakePin), which pins the tablet in a vehicle or sets it down on a surface. Until then it
  // opened the newest notification, with the tablet taken out first: that is now a tap on the
  // status strip.
  public final func Up(type: gameinputActionType) -> Bool {
    if Equals(type, gameinputActionType.BUTTON_PRESSED) {
      this.m_upOurs = this.Claim("up");
      if this.m_upOurs && this.Act("up") {
        SamuraiOSLog.Info("tablet button: grip + d-pad up - pin");
        this.m_pinWanted += 1;
      }
      return this.m_upOurs;
    }
    let ours = this.m_upOurs;
    if Equals(type, gameinputActionType.BUTTON_RELEASED) { this.m_upOurs = false; }
    return ours;
  }
}

// ---- d-pad down: the HUD phone and the notifications

@wrapMethod(NewHudPhoneGameController)
protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
  let name = ListenerAction.GetName(action);
  if Equals(name, n"PhoneInteract") || Equals(name, n"PhoneReject") {
    let button = SamuraiOSTabletButton.Get();
    if IsDefined(button) {
      if Equals(name, n"PhoneInteract") && button.Down(ListenerAction.GetType(action)) { return true; }
      if Equals(name, n"PhoneReject") && button.DownIsChord(ListenerAction.GetType(action)) { return true; }
    }
  }
  return wrappedMethod(action, consumer);
}

// The other HUD phone (Songbird's calls in Phantom Liberty) reads the same press.
@wrapMethod(HudPhoneGameController)
protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
  let name = ListenerAction.GetName(action);
  let button = SamuraiOSTabletButton.Get();
  if IsDefined(button) && (Equals(name, n"PhoneInteract") || Equals(name, n"PhoneReject"))
    && button.DownIsChord(ListenerAction.GetType(action)) {
    return true;
  }
  return wrappedMethod(action, consumer);
}

@wrapMethod(GenericNotificationController)
protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
  let name = ListenerAction.GetName(action);
  let button = SamuraiOSTabletButton.Get();
  if (Equals(name, n"NotificationOpen") || Equals(name, n"NotificationOpenSMS"))
    && IsDefined(button) && button.DownIsChord(ListenerAction.GetType(action)) {
    return false;
  }
  return wrappedMethod(action, consumer);
}

@wrapMethod(PhoneMessageNotificationsGameController)
protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
  let button = SamuraiOSTabletButton.Get();
  if Equals(ListenerAction.GetName(action), n"NotificationOpenSMS")
    && IsDefined(button) && button.DownIsChord(ListenerAction.GetType(action)) {
    return false;
  }
  return wrappedMethod(action, consumer);
}

// ---- d-pad up, left and right, and down while reply choices are up: the player

@wrapMethod(PlayerPuppet)
protected cb func OnGameAttached() -> Bool {
  let result = wrappedMethod();
  // The game does not send the player the choice controls; the tablet button needs d-pad down
  // while reply choices are up (SamuraiOSTabletButton.ChoiceDown).
  this.RegisterInputListener(this, n"ChoiceScrollDown");
  // Nor the vehicle's d-pad left / right (2026-12-17): the chords in a vehicle.
  this.RegisterInputListener(this, n"CycleLights");
  this.RegisterInputListener(this, n"ToggleVehCamera");
  return result;
}

@wrapMethod(PlayerPuppet)
protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
  // The action name first: the player hears many actions, only these six concern us.
  let name = ListenerAction.GetName(action);
  if Equals(name, n"UseConsumable") || Equals(name, n"PocketRadio") || Equals(name, n"CallVehicle")
    || Equals(name, n"ChoiceScrollDown") || Equals(name, n"CycleLights") || Equals(name, n"ToggleVehCamera") {
    let button = SamuraiOSTabletButton.Get();
    if IsDefined(button) {
      let type = ListenerAction.GetType(action);
      if Equals(name, n"UseConsumable") && button.Up(type) { return true; }
      if Equals(name, n"PocketRadio") && button.Side(type, false) { return true; }
      if Equals(name, n"CallVehicle") && button.Side(type, true) { return true; }
      // In a vehicle the same d-pad left / right (2026-12-17).
      if Equals(name, n"CycleLights") && button.Side(type, false) { return true; }
      if Equals(name, n"ToggleVehCamera") && button.Side(type, true) { return true; }
      if Equals(name, n"ChoiceScrollDown") && button.ChoiceDown(type) { return true; }
    }
  }
  return wrappedMethod(action, consumer);
}


// ---- in a vehicle: the camera and the headlights stand aside for a chord (2026-12-17)
//
// The vehicle reads d-pad right and left itself, besides the player hearing them: the camera
// toggles on the release (VehicleEventsTransition.HandleCameraInput, unless this says it may
// not change), and the headlights cycle on a VehicleCycleLightsEvent the game sends the car's
// VehicleComponent. While the press is a grip chord (SamuraiOSTabletButton.VehicleSideIsChord),
// neither happens; any other time both are the game's as before.

@wrapMethod(DefaultTransition)
protected const final func IsVehicleCameraChangeBlocked(const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  let button = SamuraiOSTabletButton.Get();
  if IsDefined(button) && button.VehicleSideIsChord(true) { return true; }
  return wrappedMethod(scriptInterface);
}

@wrapMethod(VehicleComponent)
protected cb func OnVehicleCycleHeadLightsEvent(evt: ref<VehicleCycleLightsEvent>) -> Bool {
  let button = SamuraiOSTabletButton.Get();
  if IsDefined(button) && button.VehicleSideIsChord(false) {
    SamuraiOSLog.Info("tablet button: the headlights left as they were (grip + d-pad left is a chord)");
    return true;
  }
  return wrappedMethod(evt);
}
