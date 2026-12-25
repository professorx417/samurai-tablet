cmake_minimum_required(VERSION 3.21)
project(SamuraiBrowser LANGUAGES CXX)
# The web page of SamuraiOS's NET app as a stream of pictures (main.cpp). CEF (Chromium Embedded
# Framework) in a program of its own. With the sandbox on, our code is a DLL that CEF's own
# launcher (bootstrap.exe, renamed SamuraiBrowser.exe) loads: include\cef_sandbox_win.h.
set(CEF_ROOT "" CACHE PATH "The unpacked CEF binary distribution (156.0.35, windows64, minimal)")
list(APPEND CMAKE_MODULE_PATH "${CEF_ROOT}/cmake")
set(CMAKE_CONFIGURATION_TYPES Release CACHE STRING "" FORCE)   # the minimal distribution has no Debug
find_package(CEF REQUIRED)
add_subdirectory(${CEF_LIBCEF_DLL_WRAPPER_PATH} libcef_dll_wrapper)
ADD_LOGICAL_TARGET("libcef_lib" "${CEF_LIB_RELEASE}" "${CEF_LIB_RELEASE}")
add_library(SamuraiBrowser SHARED main.cpp)
SET_LIBRARY_TARGET_PROPERTIES(SamuraiBrowser)
target_link_libraries(SamuraiBrowser libcef_lib libcef_dll_wrapper ${CEF_STANDARD_LIBS})
