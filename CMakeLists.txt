cmake_minimum_required(VERSION 3.20)
project(WarcraftBuddy LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()

find_package(OpenSSL REQUIRED)
find_package(ZLIB REQUIRED)
find_package(Threads REQUIRED)

# Detour, vendored unmodified. AzerothCore's tiles are laid out for 64-bit
# polygon references, so every user of its headers must agree on that.
file(GLOB DETOUR_SOURCES third_party/recastnavigation/Detour/Source/*.cpp)
add_library(detour STATIC ${DETOUR_SOURCES})
target_include_directories(detour SYSTEM PUBLIC third_party/recastnavigation/Detour/Include)
# The query filter is virtual so routes can be made to cost more inside areas a brain wants to avoid.
target_compile_definitions(detour PUBLIC DT_POLYREF64=1 DT_VIRTUAL_QUERYFILTER=1)
target_compile_options(detour PRIVATE -w -fno-exceptions -fno-rtti)

file(GLOB LUA_SOURCES third_party/lua/src/*.c)
list(FILTER LUA_SOURCES EXCLUDE REGEX "(linit|liolib|loslib|loadlib|ldblib)\\.c$")
add_library(lua51 STATIC ${LUA_SOURCES})
target_include_directories(lua51 SYSTEM PUBLIC third_party/lua/src)
target_compile_options(lua51 PRIVATE -w)

add_library(wbcore STATIC
  src/base/log.cpp
  src/base/loop.cpp
  src/base/disk.cpp
  src/crypto/crypto.cpp
  src/net/tcp.cpp
  src/net/way.cpp
  src/net/auth.cpp
  src/net/world_socket.cpp
  src/net/warden.cpp
  src/bus/bus.cpp
  src/bus/relay.cpp
  src/game/config.cpp
  src/game/character.cpp
  src/game/world.cpp
  src/game/mover.cpp
  src/game/caster.cpp
  src/game/party.cpp
  src/game/names.cpp
  src/game/loot.cpp
  src/game/items.cpp
  src/game/errands.cpp
  src/game/battlefield.cpp
  src/game/post.cpp
  src/data/spells.cpp
  src/data/spawns.cpp
  src/data/transports.cpp
  src/data/taxi.cpp
  src/brain/brain.cpp
  src/brain/lua_brain.cpp
  src/brain/lua_pool.cpp
  src/brain/lua_memory.cpp
  src/brain/policy_files.cpp
  src/brain/senses.cpp
  src/brain/recorder.cpp
  src/spectator/spectator.cpp
  src/nav/nav.cpp
  src/nav/terrain.cpp
  src/nav/vmap.cpp
)
target_include_directories(wbcore PUBLIC src)
target_link_libraries(wbcore PUBLIC OpenSSL::Crypto ZLIB::ZLIB Threads::Threads detour lua51)
target_compile_options(wbcore PUBLIC -Wall -Wextra -Wshadow -Wconversion -Wno-sign-conversion
  -fno-exceptions -fno-rtti)

add_executable(wb src/main.cpp)
target_link_libraries(wb PRIVATE wbcore)

add_executable(wb_selftest src/selftest.cpp)
target_link_libraries(wb_selftest PRIVATE wbcore)
target_compile_definitions(wb_selftest PRIVATE WB_SOURCE_DIR="${CMAKE_SOURCE_DIR}")
enable_testing()
add_test(NAME selftest COMMAND wb_selftest)

add_executable(wb_instance_test tests/instance.cpp)
target_link_libraries(wb_instance_test PRIVATE wbcore)
add_test(NAME instance COMMAND wb_instance_test ${CMAKE_CURRENT_SOURCE_DIR}/examples/brains/instance.lua)
