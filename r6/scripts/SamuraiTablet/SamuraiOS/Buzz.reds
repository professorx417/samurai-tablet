// SamuraiOS buzz: counts the moments the left controller should buzz that the CET half
// (the CET mod's modules\os\ring.lua) cannot see by itself.
//
//   new text   the game's own new-message pop-up (MessengerNotification, the HUD's
//              "message received" notification) is filled once per incoming text,
//              with or without the tablet out
//
// ring.lua takes the count every frame and plays a short double buzz on the left hand.
// (Calls ring through SamuraiOS.Call.SamuraiOSSubtitleBus.IsRinging instead.)

module SamuraiOS.Buzz
import SamuraiOS.Log.*

public class SamuraiOSBuzz extends ScriptableSystem {
  private let m_texts: Int32;

  public static func Get() -> ref<SamuraiOSBuzz> {
    return GameInstance.GetScriptableSystemsContainer(GetGameInstance())
      .Get(n"SamuraiOS.Buzz.SamuraiOSBuzz") as SamuraiOSBuzz;
  }

  public final func NewText() -> Void {
    this.m_texts += 1;
    SamuraiOSLog.Info("buzz: new text");
  }

  // Called by ring.lua every frame: new texts since the last call.
  public final func TakeTexts() -> Int32 {
    let n = this.m_texts;
    this.m_texts = 0;
    return n;
  }
}

// The pop-up is made once per incoming text (its SetNotificationData overrides a native
// method, which can't be wrapped, so this is its OnInitialize).
@wrapMethod(MessengerNotification)
protected cb func OnInitialize() -> Bool {
  let result = wrappedMethod();
  let buzz = SamuraiOSBuzz.Get();
  if IsDefined(buzz) { buzz.NewText(); }
  return result;
}
