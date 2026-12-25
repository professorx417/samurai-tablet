// SamuraiTabletGps.dll: the game's own GPS line to a crime on the map (2026-12-24). One native, for modules\os\gps.lua:
//   SamuraiTrackPin(id: String) -> String    tracks the map pin with that id, as the full screen map does
//                                            for a shop or a crime; "" when the game took the call, else why not
// The map's own TrackMappin (game 2.51, handler 0x300B500, body 0x3007EE0) does just this: it asks the
// game for its pin system and calls that system's function at +0x220 with the pin's id. That function
// (0x2FC65D0) keeps the id at +0x1B8 (what MappinSystem.GetManuallyTrackedMappinID reads), marks the pin
// tracked and tells its listeners; an id it doesn't know it leaves alone. The scripts can undo it
// themselves (MappinSystem.UntrackMappin).
// For game 2.51 only: RED4ext skips it on another version, and the checks in track() refuse if the function
// isn't the one read there. The tablet then has no line (Crimes.reds), nothing else changes.
// Tried in the game with a crime (2026-12-23).
#include <RED4ext/RED4ext.hpp>
#include <Windows.h>
#include <cstdint>
#include <cstdlib>
#include <cstring>

namespace {
const RED4ext::v1::Sdk* sdk=nullptr;
RED4ext::v1::PluginHandle plugin=nullptr;
constexpr uintptr_t VTABLE=0x4931198;   // the pin system's functions
constexpr uintptr_t TRACK=0x2FC65D0;    // the one at +0x220
constexpr size_t SLOT=0x220/8;
// How that function begins, up to its lock at +0x198.
constexpr uint8_t BEGINS[]={0x48,0x89,0x5C,0x24,0x08,0x48,0x89,0x74,0x24,0x10,0x57,0x48,0x83,0xEC,0x20,0x48,0x8B,0xF1,0x48,0x8B,0xDA,0x48,0x81,0xC1,0x98,0x01,0x00,0x00};

const char* track(uint64_t id){
 if(!id)return "no pin id";
 auto engine=RED4ext::CGameEngine::Get();
 if(!engine||!engine->framework||!engine->framework->gameInstance)return "no game yet";
 auto type=RED4ext::CRTTISystem::Get()->GetClass("gamemappinsIMappinSystem");if(!type)return "no pin system type";
 auto system=engine->framework->gameInstance->GetSystem(type);if(!system)return "no pin system";
 auto base=(uintptr_t)GetModuleHandleW(nullptr);auto functions=*(uintptr_t**)system;
 if((uintptr_t)functions!=base+VTABLE)return "the pin system is not the one expected";
 if(functions[SLOT]!=base+TRACK||memcmp((const void*)functions[SLOT],BEGINS,sizeof BEGINS)!=0)return "its track function is not the one expected";
 ((void(*)(void*,uint64_t))functions[SLOT])(system,id);
 return "";
}
void Track(RED4ext::IScriptable*,RED4ext::CStackFrame* fr,RED4ext::CString* out,const RED4ext::rtti::IType*){
 RED4ext::CString text;RED4ext::GetParameter(fr,&text);++fr->code;
 const char* why=track(strtoull(text.c_str(),nullptr,10));
 sdk->logger->InfoF(plugin,"track pin %s: %s",text.c_str(),*why?why:"called");
 if(out)*out=RED4ext::CString(why);
}
}

RED4EXT_C_EXPORT void RED4EXT_CALL RegisterTypes(){}
RED4EXT_C_EXPORT void RED4EXT_CALL PostRegisterTypes(){
 auto r=RED4ext::CRTTISystem::Get();RED4ext::CBaseFunction::Flags flags{};flags.isNative=true;flags.isStatic=true;
 auto t=RED4ext::CGlobalFunction::Create("SamuraiTrackPin","SamuraiTrackPin",&Track);t->flags=flags;t->AddParam("String","id");t->SetReturnType("String");r->RegisterFunction(t);
}
RED4EXT_C_EXPORT bool RED4EXT_CALL Main(RED4ext::v1::PluginHandle h,RED4ext::v1::EMainReason reason,const RED4ext::v1::Sdk* api){
 if(reason==RED4ext::v1::EMainReason::Load){
  plugin=h;sdk=api;auto r=RED4ext::CRTTISystem::Get();r->AddRegisterCallback(RegisterTypes);r->AddPostRegisterCallback(PostRegisterTypes);
  api->logger->Info(h,"SamuraiTabletGps loaded");
 }
 return true;
}
RED4EXT_C_EXPORT void RED4EXT_CALL Query(RED4ext::v1::PluginInfo* p){p->name=L"SamuraiTabletGps";p->author=L"SamuraiOS";p->version=RED4EXT_V1_SEMVER(1,0,0);p->runtime=RED4EXT_V1_RUNTIME_VERSION_2_51;p->sdk=RED4EXT_V1_SDK_VERSION_CURRENT;}
RED4EXT_C_EXPORT uint32_t RED4EXT_CALL Supports(){return RED4EXT_API_VERSION_1;}
