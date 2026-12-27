# Sourced by play.sh. Use a private staging directory so interrupted downloads
# never become runnable. Hashes are the release's reviewed SHA512-SUMS.txt subset.
version=4.8-stable
arch=$(uname -m)
case "$arch" in
  arm64|aarch64) arch=arm64 ;;
  x86_64|amd64) arch=x86_64 ;;
  *) echo "Unsupported architecture: $arch. Set GODOT_BIN." >&2; exit 1 ;;
esac
case "$(uname -s)" in
  Darwin) build=macos.$arch ;;
  Linux) build=linux.$arch ;;
  MINGW*|MSYS*)
    build=win64.exe
    if [[ $arch == arm64 ]]; then build=windows_arm64.exe; fi ;;
  *) echo "Unsupported OS. Set GODOT_BIN." >&2; exit 1 ;;
esac

name=Godot_v${version}_$build
cache=${XDG_CACHE_HOME:-$HOME/.cache}/plastic-dojo
GODOT_BIN=$cache/$name/$name
if [[ $build == *.exe ]]; then
  GODOT_BIN=$cache/$name/${name%.exe}_console.exe
fi
if [[ $build == macos.* ]]; then
  GODOT_BIN=$cache/$name/Godot.app/Contents/MacOS/Godot
fi

if [[ ! -x "$GODOT_BIN" ]]; then
  (
    umask 077
    mkdir -p "$cache"
    stage=$(mktemp -d "$cache/download.XXXXXXXX")
    trap 'rm -rf "$stage"' EXIT
    zip=$stage/engine.zip
    echo "Downloading $name.zip" >&2
    url=https://github.com/godotengine/godot-builds/releases/download/$version/$name.zip
    if command -v curl >/dev/null; then
      curl -q --fail --location --proto '=https' --retry 2 --silent --show-error "$url" -o "$zip"
    elif command -v wget >/dev/null; then
      wget --no-config --https-only --tries=3 -nv -O "$zip" "$url"
    else
      echo "Need curl or wget to fetch Godot, or set GODOT_BIN." >&2
      exit 1
    fi
    if command -v sha512sum >/dev/null; then
      digest=$(sha512sum < "$zip")
    else
      digest=$(shasum -a 512 < "$zip")
    fi
    if ! grep -Fxq "${digest%% *}  $name.zip" tools/godot.sha512; then
      echo "SHA-512 mismatch for $name.zip. Refusing to extract." >&2
      exit 1
    fi
    echo "Verified SHA-512. Extracting to $cache" >&2
    mkdir "$stage/$name"
    case "$build" in
      macos.*) ditto -x -k "$zip" "$stage/$name" ;;
      *.exe) "$(cygpath -S)/tar.exe" -xf "$zip" -C "$stage/$name" ;;
      # Each pinned Linux archive contains one deflated executable.
      linux.*)
        gzip -dc "$zip" > "$stage/$name/$name"
        chmod +x "$stage/$name/$name" ;;
    esac
    if [[ ! -x "$stage/${GODOT_BIN#"$cache/"}" ]]; then
      echo "Missing executable in $name.zip" >&2
      exit 1
    fi
    mv "$stage/$name" "$cache/"
  )
fi
