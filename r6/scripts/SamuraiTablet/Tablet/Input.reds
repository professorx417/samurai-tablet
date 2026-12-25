// The tablet's input state: whether it is out and whether the left grip is held.
//
// THE CHORDS (2026-12-03/04; SamuraiOS\TabletButton.reds reads them):
//   left grip + d-pad down   show / hide the tablet
//   left grip + d-pad up / left / right   pin or set down / HOME / the MAP
// Everything else on the d-pad and Y is the game's own. (Samurai's cursor control, the game's
// device zoom with its mode switch on Y and later on grip + up, was removed on 2026-12-04:
// the tablet is used by touch only.)

import SamuraiOS.TabletButton.*   // the chord guard (ChordNow), for the consumable below

// The tablet is out (set by the CET side, modules\tablet\tablet.lua).
@addField(PlayerPuppet)
public let samuraiTabletHeld: Bool;
// The left grip is held (set every frame by SamuraiOS\TabletButton.reds from the CET side).
@addField(PlayerPuppet)
public let samuraiTabletGrip: Bool;

@addMethod(PlayerPuppet)
public final func SamuraiTabletInputState(held: Bool) -> Void {
  this.samuraiTabletHeld = held;
}

// (SamuraiTabletDriving, "V is in the driver's seat", went on 2026-12-17: it put the tablet away for
// a driver, from 2026-12-15; the tablet now stays out while driving, and can be pinned.)

// The tablet is coming back: a game menu put it away and it returns when the menu closes
// (set by the CET side, modules\tablet\tablet.lua, 2026-12-14). SamuraiOS\HudHide.reds keeps
// the call's HUD hidden meanwhile, so the call does not flash on the HUD for the moment
// before the tablet is back in the hand.
@addField(PlayerPuppet)
public let samuraiTabletReturning: Bool;

@addMethod(PlayerPuppet)
public final func SamuraiTabletReturning(on: Bool) -> Void {
  this.samuraiTabletReturning = on;
}

// Grip + d-pad up pins the tablet or sets it down instead of using a consumable: d-pad up is
// the game's UseConsumable, and its upper-body states send RequestConsumable when it is
// released (EmptyHandsEvents and the others). Held back while the left grip is held and the
// chord is allowed (the chord works with the tablet away too, but not in scenes, photo mode,
// braindance or a fight with a weapon drawn: SamuraiOSTabletButton.ChordNow); d-pad up alone
// still uses the consumable.
@wrapMethod(DefaultTransition)
protected const func SendEquipmentSystemWeaponManipulationRequest(
  const scriptInterface: ref<StateGameScriptInterface>, requestType: EquipmentManipulationAction,
  opt equipAnimType: gameEquipAnimationType) -> Void {
  let player = scriptInterface.executionOwner as PlayerPuppet;
  if IsDefined(player) && player.samuraiTabletGrip
    && Equals(requestType, EquipmentManipulationAction.RequestConsumable) {
    let button = SamuraiOSTabletButton.Get();
    if IsDefined(button) && button.ChordNow() { return; };
  };
  wrappedMethod(scriptInterface, requestType, equipAnimType);
}
