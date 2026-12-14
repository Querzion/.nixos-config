#!/usr/bin/env bash
# install-android-studio.sh
# Downloads the latest stable Android Studio Linux archive from Google's
# official download page, installs it under ~/IDEs/Google/AndroidStudio,
# and creates a command launcher and KDE application-menu entry.
#
# Usage:
#   ./install-android-studio.sh
#   ./install-android-studio.sh --uninstall
#
# Android SDK, platforms, build-tools and emulator images are managed separately
# by Android Studio's SDK Manager.

set -euo pipefail

need=(curl python3 tar gzip)
missing=0
for t in "${need[@]}"; do
  command -v "$t" >/dev/null 2>&1 || missing=1
done

if [[ $missing -eq 1 && -z "${_ANDROID_STUDIO_IN_NIX_SHELL:-}" ]] && command -v nix-shell >/dev/null 2>&1; then
  export _ANDROID_STUDIO_IN_NIX_SHELL=1
  exec nix-shell -p curl python3 gnutar gzip coreutils --run "$(printf '%q ' "$0" "$@")"
fi

for t in "${need[@]}"; do
  command -v "$t" >/dev/null 2>&1 || {
    printf 'Missing required command: %s\n' "$t" >&2
    exit 1
  }
done

DOWNLOAD_DIR="${DOWNLOAD_DIR:-$HOME/Downloads}"
INSTALL_ROOT="${INSTALL_ROOT:-$HOME/IDEs/Google}"
INSTALL_DIR="$INSTALL_ROOT/AndroidStudio"
BIN_DIR="${BIN_DIR:-$HOME/.local/bin}"
APP_DIR="${APP_DIR:-$HOME/.local/share/applications}"
LAUNCHER="$BIN_DIR/android-studio"
DESKTOP_FILE="$APP_DIR/android-studio.desktop"
DOWNLOAD_PAGE="https://developer.android.com/studio"

log() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
err() { printf '\033[1;31m!!\033[0m %s\n' "$*" >&2; }

UNINSTALL=0
for arg in "$@"; do
  case "$arg" in
    --uninstall) UNINSTALL=1 ;;
    -h|--help)
      sed -n '2,13p' "$0"
      exit 0
      ;;
    *)
      err "Unknown argument: $arg"
      exit 2
      ;;
  esac
done

if [[ $UNINSTALL -eq 1 ]]; then
  log "Removing Android Studio installation and launchers"
  rm -rf -- "${INSTALL_DIR:?}" "$LAUNCHER" "$DESKTOP_FILE"
  command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$APP_DIR" || true
  for k in kbuildsycoca6 kbuildsycoca5; do
    if command -v "$k" >/dev/null 2>&1; then
      "$k" --noincremental >/dev/null 2>&1 || true
      break
    fi
  done
  log "Android Studio removed. Android SDK data under ~/.android and ~/Android was left untouched."
  exit 0
fi

case "$(uname -m)" in
  x86_64) ;;
  *)
    err "This script currently supports x86_64 Linux only. Detected: $(uname -m)"
    exit 1
    ;;
esac

mkdir -p "$DOWNLOAD_DIR" "$INSTALL_ROOT" "$BIN_DIR" "$APP_DIR"

log "Finding the latest stable Linux download on Google's Android Studio page"

# Extract the Linux tar.gz URL directly from Google's current download page.
DOWNLOAD_URL="$(
  python3 - "$DOWNLOAD_PAGE" <<'PY'
import re
import sys
import urllib.request
from html.parser import HTMLParser

page = urllib.request.urlopen(sys.argv[1], timeout=30).read().decode("utf-8", "replace")

class DownloadLinks(HTMLParser):
    def __init__(self):
        super().__init__()
        self.links = []
    def handle_starttag(self, tag, attrs):
        if tag != "a":
            return
        attrs = dict(attrs)
        href = attrs.get("href", "")
        if "android-studio" in href and "linux" in href and href.endswith(".tar.gz"):
            self.links.append(href)

parser = DownloadLinks()
parser.feed(page)

# The first matching Linux archive in the official download table is the
# current stable release. Ignore archive-page links and duplicates.
for url in parser.links:
    if "ide-zips" in url or "edgedl" in url:
        print(url)
        break
else:
    raise SystemExit("Could not find the stable Linux tar.gz link on Google's download page.")
PY
)" || {
  err "Could not retrieve the Android Studio download URL."
  exit 1
}

[[ -n "$DOWNLOAD_URL" ]] || {
  err "Google's download page did not return a Linux archive URL."
  exit 1
}

ARCHIVE="$DOWNLOAD_DIR/$(basename "${DOWNLOAD_URL%%\?*}")"
TEMP_DIR="$(mktemp -d "$INSTALL_ROOT/.android-studio-install.XXXXXX")"
BACKUP_DIR="$INSTALL_ROOT/.AndroidStudio.previous.$$"

cleanup() {
  rm -rf -- "$TEMP_DIR"
}
trap cleanup EXIT

if [[ ! -s "$ARCHIVE" ]]; then
  log "Downloading $(basename "$ARCHIVE")"
  curl -fL --retry 3 --progress-bar -o "$ARCHIVE.part" "$DOWNLOAD_URL"
  mv "$ARCHIVE.part" "$ARCHIVE"
else
  log "Using existing archive: $ARCHIVE"
fi

log "Checking archive integrity"
gzip -t "$ARCHIVE"

log "Extracting Android Studio"
mkdir -p "$TEMP_DIR/extracted"
tar -xzf "$ARCHIVE" -C "$TEMP_DIR/extracted"

SOURCE_DIR="$TEMP_DIR/extracted/android-studio"
if [[ ! -x "$SOURCE_DIR/bin/studio.sh" ]]; then
  SOURCE_DIR="$(find "$TEMP_DIR/extracted" -mindepth 1 -maxdepth 2 -type f -name studio.sh -printf '%h\n' | head -n 1)"
  SOURCE_DIR="$(dirname "$SOURCE_DIR")"
fi

if [[ -z "$SOURCE_DIR" || ! -x "$SOURCE_DIR/bin/studio.sh" ]]; then
  err "The downloaded archive does not contain the expected bin/studio.sh."
  exit 1
fi

# Keep the existing installation until the new archive has been extracted
# and validated. Preserve it as a temporary rollback directory during swap.
if [[ -d "$INSTALL_DIR" ]]; then
  mv "$INSTALL_DIR" "$BACKUP_DIR"
fi

if ! mv "$SOURCE_DIR" "$INSTALL_DIR"; then
  [[ -d "$BACKUP_DIR" ]] && mv "$BACKUP_DIR" "$INSTALL_DIR"
  err "Could not place the new Android Studio installation."
  exit 1
fi

if [[ -d "$BACKUP_DIR" ]]; then
  rm -rf -- "$BACKUP_DIR"
fi

# Generate a launcher following the same NixOS strategy as the JetBrains
# launchers: prefer steam-run, otherwise use nix-ld, otherwise invoke steam-run.
cat > "$LAUNCHER" <<EOF
#!/usr/bin/env bash
STUDIO_SCRIPT="$INSTALL_DIR/bin/studio.sh"

if command -v steam-run >/dev/null 2>&1; then
  exec steam-run "\$STUDIO_SCRIPT" "\$@"
elif [[ -e /lib64/ld-linux-x86-64.so.2 ]]; then
  exec "\$STUDIO_SCRIPT" "\$@"
else
  exec nix run nixpkgs#steam-run -- "\$STUDIO_SCRIPT" "\$@"
fi
EOF
chmod +x "$LAUNCHER"

ICON="$INSTALL_DIR/bin/studio.svg"
if [[ ! -f "$ICON" ]]; then
  ICON="com.google.AndroidStudio"
fi

cat > "$DESKTOP_FILE" <<EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=Android Studio
Comment=Android application development IDE
Exec=$LAUNCHER %f
Icon=$ICON
Terminal=false
Categories=Development;IDE;
StartupNotify=true
StartupWMClass=jetbrains-studio
EOF

command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$APP_DIR" || true
for k in kbuildsycoca6 kbuildsycoca5; do
  if command -v "$k" >/dev/null 2>&1; then
    "$k" --noincremental >/dev/null 2>&1 || true
    break
  fi
done

# Add ~/.local/bin to common shell PATH files, without duplicating entries.
MARK="# added by install-android-studio.sh"
add_path_line() {
  local rc="$1" line="$2"
  [[ -e "$rc" ]] || return 0
  if [[ -L "$rc" ]]; then
    log "$rc is a symlink; add this PATH entry to the configuration managing it: $line"
    return 0
  fi
  grep -qF "$MARK" "$rc" 2>/dev/null && return 0
  printf '\n%s\n%s\n' "$MARK" "$line" >> "$rc"
  log "Added ~/.local/bin to PATH in $rc"
}

[[ -e "$HOME/.bashrc" ]] || touch "$HOME/.bashrc"
add_path_line "$HOME/.bashrc" 'export PATH="$HOME/.local/bin:$PATH"'
add_path_line "$HOME/.zshrc" 'export PATH="$HOME/.local/bin:$PATH"'
add_path_line "$HOME/.config/fish/config.fish" 'fish_add_path "$HOME/.local/bin"'

log "Android Studio installed in: $INSTALL_DIR"
log "Launch with: android-studio"
log "SDK components can be installed and updated through Android Studio's SDK Manager."
