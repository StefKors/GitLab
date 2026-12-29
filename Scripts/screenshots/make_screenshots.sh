#!/bin/bash
# Build a Debug copy of Merger, capture every screenshot state and compose the results.
# See README.md next to this script.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
OUT="${SCREENSHOT_OUT:-$ROOT/Screenshots}"
DERIVED="${SCREENSHOT_DERIVED:-${TMPDIR:-/tmp}/merger-screenshots}"
MAC_APP="$DERIVED/Build/Products/Debug/Merger.app"
# A bundle id of its own keeps these runs away from the settings and data of an installed copy.
MAC_BUNDLE="com.stefkors.GitLab.screenshots"
ICON="$ROOT/merger-request-logo-iOS-Default-1024@1x.png"

# state name, then file name
STATES="list:01-list reviews:02-reviews repository:03-repository accounts:04-accounts settings:05-settings empty:06-empty"
APPEARANCES="light dark"

BUILD=1
FRAMES=1
SELECTED=()
MAC_PID=""

log()  { printf '\033[1m▸ %s\033[0m\n' "$*"; }
warn() { printf '\033[33mwarning:\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[31merror:\033[0m %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<'EOF'
Usage: Scripts/screenshots/make_screenshots.sh [options]

Builds a Debug copy of Merger and captures its window in every state, light and
dark, with its shadow and a transparent background.

Options:
  --state NAME     Limit to one state; repeatable. Names:
                   list, reviews, repository, accounts, settings, empty
  --skip-frames    Skip the versions composed on a backdrop.
  --no-build       Reuse the app already in $SCREENSHOT_DERIVED.
  -h, --help       Show this help.

Environment:
  SCREENSHOT_OUT       Output root (default: ./Screenshots)
  SCREENSHOT_DERIVED   DerivedData path (default: $TMPDIR/merger-screenshots)
EOF
}

cleanup() {
  if [[ -n "$MAC_PID" ]]; then kill "$MAC_PID" 2>/dev/null || true; fi
}
trap cleanup EXIT

# --- Mac ---------------------------------------------------------------------

quit_mac_app() {
  # Matched by its full path, so an installed copy of the app is never touched.
  [[ -n "$MAC_PID" ]] || MAC_PID="$(pgrep -f "^$MAC_APP/Contents/MacOS/" | head -1 || true)"
  [[ -n "$MAC_PID" ]] || return 0
  kill "$MAC_PID" 2>/dev/null || true
  while kill -0 "$MAC_PID" 2>/dev/null; do sleep 0.1; done
  MAC_PID=""
}

capture_mac() {
  local appearance="$1" state="$2" target="$3" file="$4" shot previous output window="" attempt settled=0
  shot="$DERIVED/shots/mac-$appearance-$state.png"
  previous="$shot.previous"
  output="$DERIVED/shots/mac-$appearance-$state.log"
  rm -f "$shot" "$previous"
  : >"$output"
  # In the background: the app must not take the keyboard away from whoever is using the Mac.
  open -g -n --stdout "$output" --stderr "$output" --env MERGER_SCREENSHOT_STATE="$state" \
    --env SCREENSHOT_APPEARANCE="$appearance" "$MAC_APP" --args -AppleAccentColor 4 \
    -ApplePersistenceIgnoreState YES -AppleLanguages "(en)" -AppleLocale en_US || die "Could not open $MAC_APP"
  # The app prints the number of its window and its own process once the state is on screen.
  local word=""
  for attempt in $(seq 1 300); do
    read -r word window MAC_PID < <(grep '^SCREENSHOT_WINDOW ' "$output" | tail -1) || true
    [[ -z "$word" ]] || break
    sleep 0.2
  done
  [[ -n "$word" ]] || { tail -20 "$output" >&2; quit_mac_app; die "$state never showed its window; see $output"; }
  # Only this window, with its shadow, once it has stopped moving.
  for attempt in $(seq 1 20); do
    screencapture -x -l"$window" "$shot" 2>/dev/null && [[ -s "$shot" ]] \
      || die "Could not capture the window. Allow Screen Recording for your terminal in System Settings."
    if [[ -f "$previous" ]] && same_pixels "$shot" "$previous"; then settled=1; break; fi
    mv "$shot" "$previous"
    sleep 0.5
  done
  [[ "$settled" -eq 1 ]] || die "mac $appearance $state never stopped moving"
  # The glass shows what is behind the window, so capture it together with its backdrop too.
  local scene="$DERIVED/shots/scene-$appearance-$file.png" behind place attempt
  behind="$(sed -n 's/^SCREENSHOT_BACKDROP //p' "$output")"
  for attempt in 1 2 3 4; do
    [[ "$attempt" -lt 4 ]] || die "Could not capture $state on its backdrop"
    place="$("$DERIVED/capture_scene" "$behind" "$window" "$scene")" || die "Could not capture the backdrop"
    case "$state" in
      *) python3 "$SCRIPT_DIR/glass.py" "$shot" "$scene" $place "$shot" && break ;;
      *) break ;;
    esac
    sleep 1
  done
  quit_mac_app
  finish_png "$shot" "$target" "" || die "Bad capture for $state"
}

# screencapture stores the time in the file, so compare the pictures themselves.
same_pixels() {
  python3 -c '
import sys
from PIL import Image
a, b = (Image.open(p).convert("RGBA") for p in sys.argv[1:])
sys.exit(a.size != b.size or a.tobytes() != b.tobytes())' "$1" "$2"
}

composed_path() {
  local relative="${1#"$OUT"/}"
  echo "$OUT/composed/${relative%.png}.jpg"
}

# The window on its backdrop, just as it was captured.
compose_mac() {
  local appearance="$1" source; shift
  for source in "$@"; do
    finish_png "$DERIVED/shots/scene-$appearance-$(basename "$source")" "$(composed_path "$source")" "" || die "Bad picture of $source"
  done
}

# --- Shared ------------------------------------------------------------------

# Check a capture is not blank and has the expected size, then save it as a small PNG.
finish_png() {
  mkdir -p "$(dirname "$2")"
  python3 - "$1" "$2" "$3" <<'PY'
import io, sys
from PIL import Image, ImageCms
source, target, size = sys.argv[1:]
image = Image.open(source)
# Captures are in the display's own colours. Every file is plain sRGB, so colours match everywhere.
profile = image.info.get("icc_profile")
if profile:
    alpha = image.convert("RGBA").getchannel("A")
    image = ImageCms.profileToProfile(image.convert("RGB"), ImageCms.ImageCmsProfile(io.BytesIO(profile)),
                                      ImageCms.createProfile("sRGB"))
    image.putalpha(alpha)
if size:
    image = image.convert("RGB")
    if "%dx%d" % image.size != size:
        sys.exit("%s is %dx%d, expected %s" % (target, *image.size, size))
    # Leave out the status bar: a launch screen is one flat colour below it.
    body = image.crop((0, 200, image.width, image.height - 100))
else:
    image = image.convert("RGBA")
    solid = image.getchannel("A").point(lambda a: 255 if a == 255 else 0).getbbox()
    if not solid:
        sys.exit("%s is transparent" % target)
    if solid[2] - solid[0] < 400:
        sys.exit("%s is only %d pixels wide; is the window on a Retina display?" % (target, solid[2] - solid[0]))
    body = image.crop(solid).convert("RGB")
body = body.resize((400, 400))
common = max(count for count, _ in body.getcolors(160000)) / 160000
if common > 0.985:
    sys.exit("%s looks blank (%.1f%% one colour)" % (target, common * 100))
# A new image has none of the capture's metadata, such as the time and the display profile.
if target.endswith(".jpg"):
    image = image.convert("RGB")
clean = Image.frombytes(image.mode, image.size, image.tobytes())
clean.save(target, optimize=True, quality=92, subsampling=0)
PY
}

run_xcodebuild() {
  local name="$1"; shift
  log "Building for $name (log: $DERIVED/build-$name.log)"
  if ! xcodebuild -workspace "$ROOT/GitLab.xcworkspace" -scheme Merger -configuration Debug -derivedDataPath "$DERIVED" \
      -skipMacroValidation -skipPackagePluginValidation "$@" build >"$DERIVED/build-$name.log" 2>&1; then
    grep -E "error:" "$DERIVED/build-$name.log" >&2 || tail -40 "$DERIVED/build-$name.log" >&2
    die "Build failed; see $DERIVED/build-$name.log"
  fi
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --state)
      [[ $# -ge 2 && " $(echo $STATES) " == *" $2:"* ]] || die "Unknown state '${2:-}' (try --help)"
      SELECTED+=("$2"); shift 2 ;;
    --skip-frames) FRAMES=0; shift ;;
    --no-build) BUILD=0; shift ;;
    -h | --help) usage; exit 0 ;;
    *) die "Unknown option '$1' (try --help)" ;;
  esac
done

python3 -c 'import PIL' 2>/dev/null || die "Pillow is required (python3 -m pip install --user Pillow)"
mkdir -p "$DERIVED/shots" "$OUT"

if [[ "$BUILD" -eq 1 ]]; then
  rm -rf "$MAC_APP"
  run_xcodebuild mac -destination "platform=macOS,arch=$(uname -m)" -disableAutomaticPackageResolution \
    PRODUCT_BUNDLE_IDENTIFIER="$MAC_BUNDLE"'$(PART_$(TARGET_NAME:c99extidentifier))' PART_DesktopWidgetToolExtension=.widgets PART_NotificationContent=.notification \
    CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= PROVISIONING_PROFILE_SPECIFIER= CODE_SIGN_ENTITLEMENTS=
  # The widgets and the notification view are not needed, and macOS must not register them.
  rm -rf "$MAC_APP/Contents/PlugIns"
  codesign --force --sign - "$MAC_APP" 2>/dev/null || die "Could not sign $MAC_APP"
fi
[[ -d "$MAC_APP" ]] || die "No app at $MAC_APP; run without --no-build"
xcrun swiftc -parse-as-library -O "$SCRIPT_DIR/capture_scene.swift" -o "$DERIVED/capture_scene" || die "Could not build capture_scene.swift"

cp "$ICON" "$DERIVED/shots/icon.png"
finish_png "$DERIVED/shots/icon.png" "$OUT/app-icon-1024.png" "" || die "Could not copy the app icon"

for appearance in $APPEARANCES; do
  CAPTURED=()
  for entry in $STATES; do
    state="${entry%%:*}" file="${entry#*:}"
    if [[ ${#SELECTED[@]} -gt 0 && " ${SELECTED[*]} " != *" $state "* ]]; then continue; fi
    log "$appearance: $state"
    target="$OUT/mac/$appearance/$file.png"
    capture_mac "$appearance" "$state" "$target" "$file"
    CAPTURED+=("$target")
  done
  [[ "$FRAMES" -eq 0 ]] || compose_mac "$appearance" "${CAPTURED[@]}"
done

log "Done. Images: $OUT"
