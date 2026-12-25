// The TV app's sound: a channel's sound played from the tablet, wherever the hand takes it.
//
// From Samurai's SamuraiComputerTV.reds (tablet 2.0.0-beta1): only its sound part is kept.
// His TV screen in the browser (the nightcity-tv.pub site, its panel, buttons and
// fullscreen) was removed on 2026-12-03 in favour of SamuraiOS's TV app (TV.reds), which
// calls SamuraiTVPlayAudio / SamuraiTVStopAudio below.
//
// HOW THE SOUND FOLLOWS THE TABLET. The audio plugin (red4ext\plugins\SamuraiTablet\
// SamuraiTabletAudio.dll, Samurai's; source in source\audio-plugin) plays an event from its own
// emitter. While
// the tablet is out, the CET side (modules\tablet\audio_follow.lua) spawns a small proxy
// entity (samurai\tablet\audio_follow.ent), binds it here (SamuraiTVSetAudioProxy), keeps
// it at the tablet's screen and moves the emitter with it (SamuraiTVAudioMove).
//
// No module line on purpose: the plugin registers these natives as global functions, and
// the Lua calls them as Game.SamuraiTVAudio...

public native func SamuraiTVAudioStart(eventName: String, position: Vector4) -> Bool;
public native func SamuraiTVAudioRead() -> Vector4;
public native func SamuraiTVAudioClear() -> Void;
public native func SamuraiTVAudioMove(position: Vector4) -> Int32;
public native func SamuraiTVAudioStatus() -> Int32;
public native func SamuraiTVAudioSetVolume(percent: Int32) -> Bool;
public native func SamuraiTVAudioVolumeStatus() -> Int32;
public native func SamuraiTVAudioPump() -> Void;
// The plugin's show voices (ON DEMAND, OnDemand.reds). The plugin replays a show line on the TV
// sound's emitter, so it follows the tablet and can be cut:
//   SamuraiTVVoiceSeek   announces the next line (seek into it, its length; seconds) just before
//                        it is played; only announced lines are replayed, every other voice line
//                        in the game is left alone (our change to the plugin, 2026-12-06; the
//                        plugin before it has no such function)
//   SamuraiTVVoiceClear  stops every line it replayed (STOP; cuts mid-line, confirmed 2026-12-06)
public native func SamuraiTVVoiceSeek(seek: Float, duration: Float) -> Void;
public native func SamuraiTVVoiceClear() -> Void;

@addField(Computer)
private let samuraiTVHandheldAudio: Bool;
@addField(Computer)
private let samuraiTVAudioProxy: wref<GameObject>;
@addField(Computer)
private let samuraiTVAudioPlaying: Bool;

@addMethod(Computer)
public final func SamuraiTVAudioIsPlaying() -> Bool { return this.samuraiTVAudioPlaying; }

@addMethod(Computer)
public final func SamuraiTVSetAudioProxy(proxy: ref<GameObject>) -> Bool {
  this.samuraiTVHandheldAudio = true;
  this.samuraiTVAudioProxy = proxy;
  return IsDefined(proxy);
}

@addMethod(Computer)
public final func SamuraiTVPlayAudio(event: CName) -> Void {
  this.samuraiTVAudioPlaying = true;
  if this.samuraiTVHandheldAudio {
    if IsDefined(this.samuraiTVAudioProxy) {
      this.samuraiTVAudioPlaying = SamuraiTVAudioStart(NameToString(event), this.samuraiTVAudioProxy.GetWorldPosition());
    };
  } else {
    this.samuraiTVAudioPlaying = SamuraiTVAudioStart(NameToString(event), this.GetWorldPosition());
  };
}

@addMethod(Computer)
public final func SamuraiTVStopAudio(event: CName) -> Void {
  this.samuraiTVAudioPlaying = false;
  SamuraiTVAudioClear();
  if this.samuraiTVHandheldAudio {
    if IsDefined(this.samuraiTVAudioProxy) {
      GameInstance.GetAudioSystem(this.GetGame()).Stop(event, this.samuraiTVAudioProxy.GetEntityID(), n"samurai_tablet_tv");
    };
  };
}
