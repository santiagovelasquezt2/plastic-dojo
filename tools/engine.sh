# Sourced by play.sh from the checkout root.
read -r version < tools/godot.lock
if [[ -n ${GODOT_BIN:-} ]]; then
  GODOT_BIN=$(command -v "$GODOT_BIN") || { echo "Cannot execute GODOT_BIN" >&2; exit 1; }
  return
fi

case "$(uname -s)-$(uname -m)" in
  Linux-x86_64) platform=linux.x86_64 ;;
  Linux-aarch64|Linux-arm64) platform=linux.arm64 ;;
  Darwin-arm64) platform=macos.arm64 ;;
  Darwin-x86_64) platform=macos.x86_64 ;;
  *) echo "Unsupported platform. Set GODOT_BIN to Godot $version." >&2; exit 1 ;;
esac
digest=$(awk -v p="$platform" '$1 == p {print $2}' tools/godot.lock)
[[ $digest =~ ^[0-9a-f]{64}$ ]] || { echo "Missing pin for $platform" >&2; exit 1; }
name="Godot_v${version}_$platform"
dir=".engine/$name"
binary=$name
[[ $platform != macos.* ]] || binary=Godot.app/Contents/MacOS/Godot
GODOT_BIN="$dir/$binary"
if [[ ! -x $GODOT_BIN ]]; then
  mkdir -p .engine
  temp=$(mktemp -d .engine/download.XXXXXXXX)
  trap 'rm -rf "$temp"' EXIT
  url="https://github.com/godotengine/godot-builds/releases/download/$version/$name.zip"
  echo "Downloading $name (or set GODOT_BIN to use your own copy)" >&2
  if command -v curl >/dev/null; then
    curl -q -fsSL --proto '=https' --retry 2 "$url" -o "$temp/archive.zip"
  else
    wget --https-only -O "$temp/archive.zip" "$url"
  fi
  if command -v sha256sum >/dev/null; then
    actual=$(sha256sum "$temp/archive.zip")
  else
    actual=$(shasum -a 256 "$temp/archive.zip")
  fi
  [[ ${actual%% *} == "$digest" ]] || { echo "Godot SHA-256 mismatch" >&2; exit 1; }
  if [[ $platform == macos.* ]]; then
    ditto -x -k "$temp/archive.zip" "$temp/out"
  else
    unzip -q "$temp/archive.zip" -d "$temp/out"
  fi
  chmod +x "$temp/out/$binary"
  mv "$temp/out" "$dir"
  rm -rf "$temp"
  trap - EXIT
fi
