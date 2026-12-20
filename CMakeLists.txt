cmake_minimum_required(VERSION 3.20)
project(WarcraftBuddy LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()

find_package(OpenSSL REQUIRED)
find_package(ZLIB REQUIRED)
find_package(Threads REQUIRED)

add_library(wbcore STATIC
  src/base/log.cpp
  src/base/loop.cpp
  src/crypto/crypto.cpp
  src/net/tcp.cpp
  src/net/auth.cpp
  src/net/world_socket.cpp
  src/net/warden.cpp
  src/bus/bus.cpp
  src/game/config.cpp
  src/game/character.cpp
  src/game/world.cpp
)
target_include_directories(wbcore PUBLIC src)
target_link_libraries(wbcore PUBLIC OpenSSL::Crypto ZLIB::ZLIB Threads::Threads)
target_compile_options(wbcore PUBLIC -Wall -Wextra -Wshadow -Wconversion -Wno-sign-conversion
  -fno-exceptions -fno-rtti)

add_executable(wb src/main.cpp)
target_link_libraries(wb PRIVATE wbcore)

add_executable(wb_selftest src/selftest.cpp)
target_link_libraries(wb_selftest PRIVATE wbcore)
enable_testing()
add_test(NAME selftest COMMAND wb_selftest)
