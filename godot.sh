#!/usr/bin/env bash
# Sourced from play.sh at the checkout root. Only download on a cache miss.
version=4.8-stable
arch=$(uname -m)
case "$(uname -s)" in
  Linux) platform=linux ;;
  Darwin) platform=macos ;;
  MINGW*|MSYS*)
    platform=windows
    case "${PROCESSOR_ARCHITEW6432:-${PROCESSOR_ARCHITECTURE:-}}" in
      ARM64) arch=arm64 ;;
      AMD64) arch=x86_64 ;;
    esac ;;
  *) echo "Unsupported OS: $(uname -s)" >&2; exit 1 ;;
esac
case "$arch" in
  aarch64|arm64) arch=arm64 ;;
  x86_64) ;;
  *) echo "Unsupported CPU: $arch" >&2; exit 1 ;;
esac

asset=Godot_v${version}_$platform.$arch
case "$platform" in
  linux) binary=$asset ;;
  macos) binary=Godot.app/Contents/MacOS/Godot ;;
  windows)
    asset=Godot_v${version}_win64.exe
    if [[ $arch == arm64 ]]; then asset=Godot_v${version}_windows_arm64.exe; fi
    binary=${asset%.exe}_console.exe ;;
esac

# Pins from https://github.com/godotengine/godot-builds/releases/tag/4.8-stable
fetch_engine() (
  set -eu
  umask 077
  mkdir -p "$cache"
  tmp=$(mktemp -d "$cache/download.XXXXXXXX")
  trap 'rm -rf "$tmp"' EXIT
  url="https://github.com/godotengine/godot-builds/releases/download/$version/$asset.zip"
  echo "Downloading $asset.zip ..." >&2
  if command -v curl >/dev/null; then
    (cd "$tmp" && curl -q --proto '=https' -fsSL --retry 2 -o engine.zip "$url")
  else
    wget --https-only -O "$tmp/engine.zip" "$url"
  fi
  if command -v sha512sum >/dev/null; then
    actual=$(sha512sum < "$tmp/engine.zip")
  else
    actual=$(shasum -a 512 < "$tmp/engine.zip")
  fi
  if [[ ${actual%% *} != "$digest" ]]; then
    echo "SHA-512 mismatch for $asset.zip. Refusing to extract." >&2
    exit 1
  fi
  mkdir "$tmp/engine"
  if [[ $platform == windows ]]; then
    # Git may put GNU tar ahead of Windows' ZIP-capable bsdtar.
    tar_exe=$(cygpath -u "${SYSTEMROOT:-${SystemRoot:-C:/Windows}}/System32/tar.exe")
    (cd "$tmp" && "$tar_exe" -xf engine.zip -C engine)
  elif command -v unzip >/dev/null; then
    unzip -q "$tmp/engine.zip" -d "$tmp/engine"
  else
    python3 -m zipfile -e "$tmp/engine.zip" "$tmp/engine"
  fi
  chmod +x "$tmp/engine/$binary"
  if [[ ! -x $destination/$binary ]]; then
    mv "$tmp/engine" "$destination"
  fi
)

if [[ -z ${GODOT_BIN:-} ]]; then
  digest=$(awk -v file="$asset.zip" '$2 == file {print $1}' godot.sha512)
  if [[ ! $digest =~ ^[0-9a-f]{128}$ ]]; then
    echo "Missing SHA-512 pin for $asset.zip" >&2
    exit 1
  fi
  cache=${XDG_CACHE_HOME:-$HOME/.cache}/plastic-dojo
  destination=$cache/$asset-${digest:0:16}
  GODOT_BIN=$destination/$binary
  if [[ ! -x $GODOT_BIN ]]; then fetch_engine; fi
else
  if [[ $platform == windows ]]; then GODOT_BIN=$(cygpath -u "$GODOT_BIN"); fi
  if [[ ! -x $GODOT_BIN ]] && ! command -v "$GODOT_BIN" >/dev/null; then
    echo "Cannot execute GODOT_BIN: $GODOT_BIN" >&2
    exit 1
  fi
fi

# Disable MSYS path rewriting only for Godot (res:// paths and game arguments).
if [[ $platform == windows ]]; then export MSYS2_ARG_CONV_EXCL='*'; fi
