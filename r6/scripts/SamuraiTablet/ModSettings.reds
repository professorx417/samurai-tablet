// THE MOD SETTINGS PAGE (Mod Settings > Samurai Tablet), 2026-12-23: how the tablet is taken out and held. What it
// shows (text size, colours, sounds) is set on the tablet itself, in SamuraiOS's Settings app.
//
// With Mod Settings installed, it shows these fields in its menu and fills in the player's choices, saved in its
// user.ini under [SamuraiTablet.SamuraiTabletSettings]: the module, class and field names must not change. Without
// it, the defaults here apply. The CET side reads them twice a second (modules\os\mod_settings.lua) through the
// functions at the end: Lua gets plain numbers and booleans, no enums. Changes apply once the game runs again.
module SamuraiTablet

// The numbers are those of modules\tablet\grips.lua.
public enum SamuraiTabletGrip {
  Loose = 0,
  Flat = 1,
  Curled = 2
}

public enum SamuraiTabletHold {
  Hold = 0,
  Toggle = 1
}

public class SamuraiTabletSettings extends ScriptableService {
  @runtimeProperty("ModSettings.mod", "Samurai Tablet")
  @runtimeProperty("ModSettings.category", "Holding the tablet")
  @runtimeProperty("ModSettings.category.order", "0")
  @runtimeProperty("ModSettings.order", "10")
  @runtimeProperty("ModSettings.displayName", "Keep holding the tablet")
  @runtimeProperty("ModSettings.description", "Hold the grip: open your hand to let go. Squeeze once: the tablet stays in your hand, and a short squeeze lets go. Let go in a vehicle and the tablet stays there; at a desk or wall you set the tablet down; anywhere else the tablet goes back to your shoulder. While you hold the left grip, clicking the left stick also counts as letting go.")
  @runtimeProperty("ModSettings.displayValues.Hold", "Hold the grip")
  @runtimeProperty("ModSettings.displayValues.Toggle", "Squeeze once")
  public let hold: SamuraiTabletHold = SamuraiTabletHold.Hold;

  @runtimeProperty("ModSettings.mod", "Samurai Tablet")
  @runtimeProperty("ModSettings.category", "Holding the tablet")
  @runtimeProperty("ModSettings.category.order", "0")
  @runtimeProperty("ModSettings.order", "20")
  @runtimeProperty("ModSettings.displayName", "Grip style")
  @runtimeProperty("ModSettings.description", "How your hand holds the tablet. Loose: relaxed, near the bottom corner. Flat: thumb in front, straight fingers behind. Curled: your forearm behind the tablet, fingers hooked over the far edge.")
  @runtimeProperty("ModSettings.displayValues.Loose", "Loose")
  @runtimeProperty("ModSettings.displayValues.Flat", "Flat")
  @runtimeProperty("ModSettings.displayValues.Curled", "Curled")
  public let grip: SamuraiTabletGrip = SamuraiTabletGrip.Loose;

  @runtimeProperty("ModSettings.mod", "Samurai Tablet")
  @runtimeProperty("ModSettings.category", "Holding the tablet")
  @runtimeProperty("ModSettings.category.order", "0")
  @runtimeProperty("ModSettings.order", "30")
  @runtimeProperty("ModSettings.displayName", "Vibrate on gestures")
  @runtimeProperty("ModSettings.description", "A short buzz when you reach for, grab or place the tablet, or switch hands. Calls and texts have their own switch, in the Settings app on the tablet.")
  public let buzz: Bool = true;

  @runtimeProperty("ModSettings.mod", "Samurai Tablet")
  @runtimeProperty("ModSettings.category", "Taking out the tablet")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.order", "10")
  @runtimeProperty("ModSettings.displayName", "Take the tablet from your shoulder")
  @runtimeProperty("ModSettings.description", "Reach across to the shoulder on your weapon side with your other hand, squeeze the grip and pull. If this is off, the d-pad shortcuts are always on.")
  public let shoulder: Bool = true;

  @runtimeProperty("ModSettings.mod", "Samurai Tablet")
  @runtimeProperty("ModSettings.category", "Taking out the tablet")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.order", "20")
  @runtimeProperty("ModSettings.displayName", "D-pad shortcuts (legacy)")
  @runtimeProperty("ModSettings.description", "Grip + d-pad: down takes out or puts away the tablet, up pins the tablet or sets the tablet down, left is HOME, right is MAP. A tablet taken out this way stays in your hand. While you hold the tablet by the grip, the d-pad is the game's.")
  public let dpad: Bool = true;

  @runtimeProperty("ModSettings.mod", "Samurai Tablet")
  @runtimeProperty("ModSettings.category", "Taking out the tablet")
  @runtimeProperty("ModSettings.category.order", "1")
  @runtimeProperty("ModSettings.order", "30")
  @runtimeProperty("ModSettings.displayName", "Taking out the tablet answers a call")
  @runtimeProperty("ModSettings.description", "While someone is calling you, taking the tablet out picks up. If this is off, the call keeps ringing and you choose ANSWER or REJECT on the screen. A tablet that is already out always waits for you to choose.")
  public let answer: Bool = true;

  @runtimeProperty("ModSettings.mod", "Samurai Tablet")
  @runtimeProperty("ModSettings.category", "In vehicles")
  @runtimeProperty("ModSettings.category.order", "2")
  @runtimeProperty("ModSettings.order", "10")
  @runtimeProperty("ModSettings.displayName", "The tablet waits in your vehicles")
  @runtimeProperty("ModSettings.description", "Let go of the tablet while you drive and that kind of vehicle remembers the spot. The next time you get behind the wheel of one, the tablet comes out there by itself. Move the tablet to change the spot. Put the tablet away while you're driving and that vehicle forgets the spot.")
  public let car: Bool = true;

  // ---- for the CET side

  public final func Grip() -> Int32 { return EnumInt(this.grip); }
  public final func IsBuzz() -> Bool { return this.buzz; }
  public final func IsToggle() -> Bool { return Equals(this.hold, SamuraiTabletHold.Toggle); }
  public final func IsShoulder() -> Bool { return this.shoulder; }
  public final func IsDpad() -> Bool { return this.dpad || !this.shoulder; }   // never without a way to take it out

  public final func IsAnswer() -> Bool { return this.answer; }
  public final func IsCar() -> Bool { return this.car; }

  private cb func OnInitialize() {
    SamuraiTabletRegisterSettings(this);
  }
  private cb func OnUninitialize() {
    SamuraiTabletUnregisterSettings(this);
  }
}

// Only these touch Mod Settings, so only they depend on it (Immersive VR Healing's pattern).
@if(ModuleExists("ModSettingsModule"))
public func SamuraiTabletRegisterSettings(s: ref<IScriptable>) {
  ModSettings.RegisterListenerToClass(s);
  ModSettings.RegisterListenerToModifications(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func SamuraiTabletRegisterSettings(s: ref<IScriptable>) {}

@if(ModuleExists("ModSettingsModule"))
public func SamuraiTabletUnregisterSettings(s: ref<IScriptable>) {
  ModSettings.UnregisterListenerToModifications(s);
  ModSettings.UnregisterListenerToClass(s);
}

@if(!ModuleExists("ModSettingsModule"))
public func SamuraiTabletUnregisterSettings(s: ref<IScriptable>) {}
