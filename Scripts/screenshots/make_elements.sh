#!/bin/bash
# Export single parts of Merger, such as a badge or a word row, on a transparent background.
# The app draws them itself. See README.md next to this script.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
OUT="${SCREENSHOT_OUT:-$ROOT/Screenshots}/elements"
DERIVED="${SCREENSHOT_DERIVED:-${TMPDIR:-/tmp}/merger-screenshots}"
APP="$DERIVED/Build/Products/Debug/Merger.app"
BUNDLE="com.stefkors.GitLab.screenshots"
BUILD=1

log() { printf '\033[1m▸ %s\033[0m\n' "$*"; }
die() { printf '\033[31merror:\033[0m %s\n' "$*" >&2; exit 1; }
# Matched by its full path, so an installed copy of the app is never touched.
trap 'pkill -f "^$APP/Contents/MacOS/" || true' EXIT

usage() {
  cat <<'EOF'
Usage: Scripts/screenshots/make_elements.sh [options]

Exports single parts of Merger as transparent PNGs to Screenshots/elements, and
flat shapes as PDF too. Parts that differ in dark mode are in light/ and dark/.

Options:
  --no-build    Reuse the app already in $SCREENSHOT_DERIVED.
  -h, --help    Show this help.

Environment:
  SCREENSHOT_OUT       Output root (default: ./Screenshots)
  SCREENSHOT_DERIVED   DerivedData path (default: $TMPDIR/merger-screenshots)
EOF
}

case "${1:-}" in
  "") ;;
  --no-build) BUILD=0 ;;
  -h | --help) usage; exit 0 ;;
  *) die "Unknown option '$1' (try --help)" ;;
esac
python3 -c 'import PIL' 2>/dev/null || die "Pillow is required (python3 -m pip install --user Pillow)"

if [[ "$BUILD" -eq 1 ]]; then
  mkdir -p "$DERIVED"
  log "Building Merger (log: $DERIVED/build.log)"
  rm -rf "$APP"
  if ! xcodebuild -workspace "$ROOT/GitLab.xcworkspace" -scheme Merger -configuration Debug -derivedDataPath "$DERIVED" \
      -skipMacroValidation -skipPackagePluginValidation -destination "platform=macOS,arch=$(uname -m)" -disableAutomaticPackageResolution \
      PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE"'$(PART_$(TARGET_NAME:c99extidentifier))' PART_DesktopWidgetToolExtension=.widgets PART_NotificationContent=.notification \
      CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= PROVISIONING_PROFILE_SPECIFIER= CODE_SIGN_ENTITLEMENTS= build >"$DERIVED/build.log" 2>&1; then
    grep -E "error:" "$DERIVED/build.log" >&2 || tail -40 "$DERIVED/build.log" >&2
    die "Build failed; see $DERIVED/build.log"
  fi
  # The widgets and the notification view are not needed, and macOS must not register them.
  rm -rf "$APP/Contents/PlugIns"
  codesign --force --sign - "$APP" 2>/dev/null || die "Could not sign $APP"
fi
[[ -d "$APP" ]] || die "No app at $APP; run without --no-build"

xcrun swiftc -parse-as-library -O "$SCRIPT_DIR/capture_scene.swift" -o "$DERIVED/capture_scene" || die "Could not build capture_scene.swift"

log "Drawing the elements"
DRAWN="$DERIVED/elements"
OUTPUT="$DERIVED/elements.log"
rm -rf "$DRAWN"
mkdir -p "$DRAWN"
: >"$OUTPUT"
open -g -n --stdout "$OUTPUT" --stderr "$OUTPUT" --env MERGER_SCREENSHOT_STATE=list --env MERGER_ELEMENTS="$DRAWN" "$APP" --args \
  -AppleAccentColor 4 -ApplePersistenceIgnoreState YES -AppleLanguages "(en)" -AppleLocale en_US || die "Could not open $APP"
# Materials can only be drawn by a real window. The app names each of those windows and waits for its picture.
for _ in $(seq 1 1200); do
  [[ ! -e "$DRAWN/done" ]] || break
  while read -r _ window backdrop target; do
    [[ ! -e "$target" ]] || continue
    # Alone for the transparency, and on its backdrop for the look of the glass.
    screencapture -x -o -l"$window" "$target.alone.png" \
      || die "Could not capture the window. Allow Screen Recording for your terminal in System Settings."
    for attempt in 1 2 3 4; do
      [[ "$attempt" -lt 4 ]] || die "Could not capture $(basename "$target") on its backdrop"
      place="$("$DERIVED/capture_scene" "$backdrop" "$window" "$target.scene.png")" || die "Could not capture the backdrop"
      python3 "$SCRIPT_DIR/glass.py" "$target.alone.png" "$target.scene.png" $place "$target.new.png" && break
      sleep 1
    done
    rm "$target.alone.png" "$target.scene.png"
    mv "$target.new.png" "$target"
  done < <(grep '^SCREENSHOT_ELEMENT ' "$OUTPUT" || true)
  sleep 0.2
done
[[ -e "$DRAWN/done" ]] || { tail -20 "$OUTPUT" >&2; die "The app did not finish drawing"; }

log "Trimming"
rm -rf "$OUT"
mkdir -p "$OUT"
python3 - "$DRAWN" "$OUT" <<'PY'
import io, shutil, sys
from pathlib import Path
from PIL import Image, ImageChops, ImageCms

drawn, out = map(Path, sys.argv[1:])

def trimmed(path):
    image = Image.open(path)
    profile = image.info.get("icc_profile")
    image = image.convert("RGBA")
    if profile:
        # Window captures are in the display's own colours. Every file is plain sRGB.
        alpha = image.getchannel("A")
        image = ImageCms.profileToProfile(image.convert("RGB"), ImageCms.ImageCmsProfile(io.BytesIO(profile)),
                                          ImageCms.createProfile("sRGB"))
        image.putalpha(alpha)
    box = image.getchannel("A").getbbox()
    if not box:
        sys.exit(f"{path.name} is empty")
    if box[0] == 0 or box[1] == 0 or box[2] == image.width or box[3] == image.height:
        sys.exit(f"{path.name} is cut off at the edge")
    image = image.crop(box)
    # A new image has none of the metadata of the drawn one.
    return Image.frombytes("RGBA", image.size, image.tobytes())

count = 0
for path in sorted((drawn / "light").glob("*.png")):
    light, dark = trimmed(path), trimmed(drawn / "dark" / path.name)
    # Two drawings of the same thing can differ by a rounding step.
    same = light.size == dark.size and max(high for _, high in ImageChops.difference(light, dark).getextrema()) <= 3
    for image, folder in [(light, "")] if same else [(light, "light"), (dark, "dark")]:
        (out / folder).mkdir(exist_ok=True)
        image.save(out / folder / path.name, optimize=True)
        pdf = drawn / (folder or "light") / f"{path.stem}.pdf"
        if pdf.exists():
            shutil.copyfile(pdf, out / folder / pdf.name)
        count += 1
print(f"{count} elements")
PY
log "Done. Elements: $OUT"
