#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"
cache="$root/.dependencies/openvpn"
revision=cff0fa4205c2d88dcb59c695f41c89fea2f254c7
asio=asio-1-38-2
fmt=12.2.1
mkdir -p "$cache" Vendor/Native/lib
fetch() {
  local name="$1" url="$2" digest="$3"
  if [[ ! -f "$cache/$name.tar.gz" ]]; then
    curl --fail --location --retry 3 "$url" -o "$cache/$name.tar.gz"
  fi
  echo "$digest  $cache/$name.tar.gz" | shasum -a 256 -c -
  tar -xzf "$cache/$name.tar.gz" -C "$cache"
}
fetch "core-$revision" "https://codeload.github.com/OpenVPN/openvpn3/tar.gz/$revision" 3c0657610b614aa4da0827145c5f6bad4993a6c6681f8ec1073ce887d4c9f43c
fetch "$asio" "https://codeload.github.com/chriskohlhoff/asio/tar.gz/refs/tags/$asio" 9f2648fa483e58a6bf848d970ee0ea650ca19ed7769dfa520ed4f7b8d27af1db
fetch "fmt-$fmt" "https://codeload.github.com/fmtlib/fmt/tar.gz/refs/tags/$fmt" 449374d74f31b67796dece454d59b93e6f1538efcce0e9ac78000c98142c139e
core="$cache/openvpn3-$revision"
flags=(-std=c++20 -O2 -arch arm64 -mmacosx-version-min=27.0 -DFMT_HEADER_ONLY -I"$cache/fmt-$fmt/include" -DUSE_ASIO -DASIO_STANDALONE -DUSE_OPENSSL -DUSE_TUN_BUILDER -I"$core" -I"$cache/asio-$asio/asio/include" -I"$root/Vendor/Native/include")
xcrun clang++ "${flags[@]}" -c "$core/client/ovpncli.cpp" -o "$cache/core.o"
xcrun clang++ "${flags[@]}" -c "$core/openvpn/crypto/data_epoch.cpp" -o "$cache/epoch.o"
xcrun clang++ "${flags[@]}" -c Networking/OpenVPN/bridge.cpp -o "$cache/bridge.o"
xcrun ar rcs Vendor/Native/lib/libfarcast-openvpn.a "$cache/core.o" "$cache/epoch.o" "$cache/bridge.o"
