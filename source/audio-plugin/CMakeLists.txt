cmake_minimum_required(VERSION 3.21)
project(SamuraiTabletAudio LANGUAGES C CXX)
set(CMAKE_CXX_STANDARD 20)
set(RED4EXT_HEADER_ONLY ON CACHE BOOL "" FORCE)
# RED4ext.SDK is not in the repository (42 MB): see README.md for the commit and how to get it.
set(RED4EXT_SDK_DIR "${CMAKE_CURRENT_SOURCE_DIR}/third_party/RED4ext.SDK" CACHE PATH "RED4ext.SDK at commit a34f0ad0")
if(NOT EXISTS "${RED4EXT_SDK_DIR}/CMakeLists.txt")
  message(FATAL_ERROR "RED4ext.SDK not found in ${RED4EXT_SDK_DIR}. Clone https://github.com/WopsS/RED4ext.SDK there and check out a34f0ad0a9e4f37cbe1fe001e4ff68c2949d0665, or pass -DRED4EXT_SDK_DIR=<folder> (README.md).")
endif()
add_subdirectory("${RED4EXT_SDK_DIR}" sdk)
add_library(SamuraiTabletAudio SHARED Main.cpp
  third_party/minhook/src/buffer.c
  third_party/minhook/src/hook.c
  third_party/minhook/src/trampoline.c
  third_party/minhook/src/hde/hde64.c)
target_link_libraries(SamuraiTabletAudio PRIVATE RED4ext.SDK)
target_include_directories(SamuraiTabletAudio PRIVATE third_party/minhook/include third_party/minhook/src)
target_compile_definitions(SamuraiTabletAudio PRIVATE WIN32_LEAN_AND_MEAN NOMINMAX MINHOOK_ARCH_X64 _CRT_SECURE_NO_WARNINGS)
add_executable(audio_core_test audio_core_test.cpp)
target_compile_options(audio_core_test PRIVATE /UNDEBUG)
enable_testing()
add_test(NAME audio_core COMMAND audio_core_test)
add_executable(audio_gain_test audio_gain_test.cpp)
target_compile_options(audio_gain_test PRIVATE /UNDEBUG)
add_test(NAME audio_gain COMMAND audio_gain_test)

add_executable(voice_follow_test voice_follow_test.cpp)
target_compile_options(voice_follow_test PRIVATE /UNDEBUG)
add_test(NAME voice_follow COMMAND voice_follow_test)
