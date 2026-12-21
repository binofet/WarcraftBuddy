#!/usr/bin/env bash
# From repository root, after the default CMake build.
set -eu
build=${1:?supply the CMake build directory}
c++ -std=c++20 -DDT_POLYREF64=1 -Isrc -Ithird_party/recastnavigation/Detour/Include \
  examples/brains/world/check.cpp "$build"/{libwbcore,libdetour,liblua51}.a \
  -lcrypto -lz -pthread -o "$build/world_check"
"$build/world_check"
