cmake_minimum_required(VERSION 3.21)
project(SamuraiTabletWeb LANGUAGES C CXX)
# SamuraiTabletWeb.dll: the web on the tablet (README.md). The browser itself builds apart: browser\.
set(CMAKE_CXX_STANDARD 20)
set(RED4EXT_HEADER_ONLY ON CACHE BOOL "" FORCE)
set(AUDIO "${CMAKE_CURRENT_SOURCE_DIR}/../audio-plugin")
set(RED4EXT_SDK_DIR "${AUDIO}/third_party/RED4ext.SDK-2.51" CACHE PATH "RED4ext.SDK for game 2.51")
add_subdirectory("${RED4EXT_SDK_DIR}" sdk)
set(MINHOOK "${AUDIO}/third_party/minhook")
add_library(SamuraiTabletWeb SHARED Main.cpp ${MINHOOK}/src/buffer.c ${MINHOOK}/src/hook.c
  ${MINHOOK}/src/trampoline.c ${MINHOOK}/src/hde/hde64.c)
target_link_libraries(SamuraiTabletWeb PRIVATE RED4ext.SDK)
target_include_directories(SamuraiTabletWeb PRIVATE ${MINHOOK}/include ${MINHOOK}/src)
target_compile_definitions(SamuraiTabletWeb PRIVATE WIN32_LEAN_AND_MEAN NOMINMAX MINHOOK_ARCH_X64 _CRT_SECURE_NO_WARNINGS)
# The browser and its pipes, outside the game.
add_executable(web_test web_test.cpp)
target_compile_definitions(web_test PRIVATE WIN32_LEAN_AND_MEAN NOMINMAX)
