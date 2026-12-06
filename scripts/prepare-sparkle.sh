#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=2.10.1
digest=1a856d2a9edb8e628de88121d7be04cf0e2167f8641650b78fca00b14244cf27
mkdir -p .dependencies
cd .dependencies
archive="Sparkle-$version.tar.xz"
if [[ ! -f "$archive" ]]; then
  curl -fL --retry 3 "https://github.com/sparkle-project/Sparkle/releases/download/$version/$archive" -o "$archive.part"
  mv "$archive.part" "$archive"
fi
echo "$digest  $archive" | shasum -a 256 -c -
mkdir -p "Sparkle-$version"
tar xf "$archive" -C "Sparkle-$version" ./Sparkle.framework ./bin ./LICENSE
ln -sfn "Sparkle-$version" sparkle
