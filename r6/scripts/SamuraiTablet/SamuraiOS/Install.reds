// SamuraiOS install: puts SamuraiOS on the Samurai VR Tablet's screen.
//
// WHAT IT DOES. On the Samurai VR Tablet only, every time its computer screen
// finishes loading, SamuraiOS adds one full-screen branch to the screen's UI
// tree, in front of everything, and switches the computer screen's branch to
// invisible. Every other computer in Night City is left exactly as it was.
//
//   screen surface ("terminalui")
//   +-- root
//       +-- computer screen  (m_mainLayout)  -> switched to invisible
//       +-- SamuraiOS                        -> added here, drawn in front
//
// WHY THIS HOOK. The computer screen's whole UI is one branch, m_mainLayout,
// that ComputerInkGameController adds to the root in OnMainLayoutSpawned when it
// finishes loading, and the game can replace it with a new branch later. Running
// right after every load lets SamuraiOS put itself back in front each time.
//
// CLICKS. Native clicks are delivered to a method on a screen controller, as the
// tablet's own TV and CLOSE PC buttons do. The three methods added below receive
// them for every SamuraiOS button and pass the button's name to the shell's router
// (Core.reds). They came from cursor mode (removed 2026-12-04); finger touch
// (touch.lua) goes to the same router without them.
//
// HOW TO REMOVE. Run undeploy.ps1; the game compiles without these files at the
// next start. Nothing here is saved into the save game.

module SamuraiOS.Install
import SamuraiOS.Log.*
import SamuraiOS.Core.*
import SamuraiOS.Apps.*

@addField(ComputerInkGameController)
private let samuraiOSShell: ref<SamuraiOSShell>;

@wrapMethod(ComputerInkGameController)
protected cb func OnMainLayoutSpawned(widget: ref<inkWidget>, userData: ref<IScriptable>) -> Bool {
  let result = wrappedMethod(widget, userData);
  this.SamuraiOSInstall();
  return result;
}

// True only for the Samurai VR Tablet (the tablet mod's own marker).
@addMethod(ComputerInkGameController)
public final func SamuraiOSIsTablet() -> Bool {
  let computer = this.GetOwner() as Computer;
  return IsDefined(computer) && computer.GetDevicePS().SamuraiPCIsFloating();
}

@addMethod(ComputerInkGameController)
public final func SamuraiOSInstall() -> Void {
  if !this.SamuraiOSIsTablet() { return; }
  let root = this.GetRootWidget() as inkCompoundWidget;
  if !IsDefined(root) { return; }

  if !IsDefined(this.samuraiOSShell) {
    this.samuraiOSShell = SamuraiOSShell.Create(this, SamuraiOSApps.All(), SamuraiOSApps.Hidden());
    this.samuraiOSShell.GetLayer().Reparent(root);
    SamuraiOSLog.Info("SamuraiOS added to the tablet screen");
  }
  let layer = this.samuraiOSShell.GetLayer();

  // In front of everything else on the screen, respecting the root's drawing
  // order (the same way the tablet's TV goes fullscreen).
  if Equals(root.GetChildOrder(), inkEChildOrder.Backward) {
    root.ReorderChild(layer, 0);
  } else {
    root.ReorderChild(layer, root.GetNumChildren() - 1);
  }

  // Switch the computer screen's branch to invisible: not drawn, no clicks.
  if IsDefined(this.m_mainLayout) {
    this.m_mainLayout.SetVisible(false);
  }

  this.samuraiOSShell.ShowHome();
  // Straight onto the app it showed last time (Core.reds BACK ON THE SAME SCREEN), in this same
  // frame, so HOME is never drawn; and a call that is going on over it.
  let registry = SamuraiOSShellRegistry.Get();
  let startApp = IsDefined(registry) ? registry.TakeStartApp() : "";
  if StrLen(startApp) > 0 { this.samuraiOSShell.OpenApp(startApp); }
  this.samuraiOSShell.WatchCall();
}

// (Finger touch: the CET mod's modules\os\touch.lua, through SamuraiOSShellRegistry.TouchPress
// in Core.reds. The port-patch entry point SamuraiOSPress, used until VR port 0.2.6, was
// removed on 2026-12-04.)

// ---------------------------------------------------------------- click receivers

@addMethod(ComputerInkGameController)
protected cb func SamuraiOSOnRelease(event: ref<inkPointerEvent>) -> Bool {
  if !IsDefined(this.samuraiOSShell) { return false; }
  if event.IsAction(n"click") || event.IsAction(n"click_devices") || event.IsAction(n"tap") {
    let target = event.GetCurrentTarget();
    if IsDefined(target) {
      this.samuraiOSShell.Press(NameToString(target.GetName()));
      return true;
    }
  }
  return false;
}

@addMethod(ComputerInkGameController)
protected cb func SamuraiOSOnHoverOver(event: ref<inkPointerEvent>) -> Bool {
  if IsDefined(this.samuraiOSShell) { this.samuraiOSShell.Hover(event.GetCurrentTarget(), true); }
  return false;
}

@addMethod(ComputerInkGameController)
protected cb func SamuraiOSOnHoverOut(event: ref<inkPointerEvent>) -> Bool {
  if IsDefined(this.samuraiOSShell) { this.samuraiOSShell.Hover(event.GetCurrentTarget(), false); }
  return false;
}
