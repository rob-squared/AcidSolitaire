# AcidSolitaire for 68k Macintosh (System 7 - Mac OS 8.1), built with Retro68.
#   python3 tools/make_assets.py          (only when the shared art, sounds, facts or help change)
#   mkdir build && cd build
#   cmake .. -DCMAKE_TOOLCHAIN_FILE=<Retro68-build>/toolchain/m68k-apple-macos/cmake/retro68.toolchain.cmake
#   make
cmake_minimum_required(VERSION 3.5)
project(AcidSolitaire C)

# The pictures, sounds, facts and help text (Assets.r.in comes from tools/make_assets.py).
set(ASSET_DIR ${CMAKE_CURRENT_SOURCE_DIR})
configure_file(Assets.r.in ${CMAKE_CURRENT_BINARY_DIR}/Assets.r @ONLY)

add_application(AcidSolitaire
    TYPE "APPL"
    CREATOR "ACDS"
    src/main.c
    src/game.c
    src/gfx.c
    src/engine.c
    src/layout.c
    src/sound.c
    src/prefs.c
    src/help.c
    src/backup.c
    AcidSolitaire.r
    ${CMAKE_CURRENT_BINARY_DIR}/Assets.r
)
set_target_properties(AcidSolitaire PROPERTIES COMPILE_OPTIONS "-O2;-ffunction-sections;-Wall")
set_target_properties(AcidSolitaire PROPERTIES LINK_FLAGS "-Wl,-gc-sections")
