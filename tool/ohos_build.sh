#!/usr/bin/env bash
# Zero-conflict HarmonyOS (OHOS) build helper for PiliPlus on Linux & macOS.
#
# Mirrors tool/ohos_build.ps1 without modifying upstream pubspec.yaml or lib/:
#   1. Generates ephemeral OHOS workspace (.ohos_ephemeral) via tool/ohos_pubspec.dart.
#   2. Creates ephemeral lib/ overlay (win32 v5 compat in font_utils.dart +
#      TargetPlatform.ohos exhaustiveness patches).
#   3. Copies ohos/ into .ohos_ephemeral/ohos so Hvigor never pollutes tracked ohos/.
#   4. Runs flutter pub get and rewrites .flutter-plugins-dependencies symlinks.
#   5. Applies idempotent Flutter SDK, material_ui, and cupertino_ui patches.
#   6. Builds an unsigned arm64-v8a HAP via `flutter build hap --no-codesign`,
#      verifies ELF arm64-v8a .so entries inside the HAP, and copies it to --output.
#
# Usage:
#   bash tool/ohos_build.sh [--mode release|debug|profile] [--output <path>] [--ephemeral-dir <dir>] [--dart-define-file <path>]

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

BUILD_MODE="release"
EPHEMERAL_DIR=".ohos_ephemeral"
OUTPUT_HAP=""
DART_DEFINE_FILE=""
EPHEMERAL_SDK=">=3.14.0"
EPHEMERAL_FLUTTER=">=3.50.0"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --mode)
      BUILD_MODE="${2:?missing value for --mode}"
      shift 2
      ;;
    --ephemeral-dir)
      EPHEMERAL_DIR="${2:?missing value for --ephemeral-dir}"
      shift 2
      ;;
    --output)
      OUTPUT_HAP="${2:?missing value for --output}"
      shift 2
      ;;
    --dart-define-file)
      DART_DEFINE_FILE="${2:?missing value for --dart-define-file}"
      shift 2
      ;;
    *)
      echo "[ohos_build] Unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

case "$BUILD_MODE" in
  debug|profile|release) ;;
  *)
    echo "[ohos_build] Invalid --mode '$BUILD_MODE' (expected debug|profile|release)." >&2
    exit 2
    ;;
esac

# Auto-detect Flutter OHOS SDK if not already on PATH.
if [[ -n "${FLUTTER_OHOS_HOME:-}" && -x "$FLUTTER_OHOS_HOME/bin/flutter" ]]; then
  export PATH="$FLUTTER_OHOS_HOME/bin:$PATH"
elif ! command -v flutter >/dev/null 2>&1; then
  for candidate in "$HOME/.local/flutter-sdk/flutter_ohos_350" "$HOME/flutter_ohos"; do
    if [[ -x "$candidate/bin/flutter" ]]; then
      export FLUTTER_OHOS_HOME="$candidate"
      export PATH="$candidate/bin:$PATH"
      break
    fi
  done
fi

FLUTTER_BIN="$(command -v flutter || true)"
DART_BIN="$(command -v dart || true)"
if [[ -z "$FLUTTER_BIN" ]]; then
  echo "[ohos_build] flutter (OHOS SDK) not found. Set FLUTTER_OHOS_HOME or PATH." >&2
  exit 1
fi
FLUTTER_ROOT="$(cd "$(dirname "$FLUTTER_BIN")/.." && pwd)"
if [[ -z "$DART_BIN" ]]; then
  DART_BIN="$FLUTTER_ROOT/bin/dart"
fi

# Auto-detect HarmonyOS SDK / DevEco CLI environment on macOS and Linux.
if [[ -n "${HOS_SDK_HOME:-}" && -z "${DEVECO_SDK_HOME:-}" ]]; then
  export DEVECO_SDK_HOME="$HOS_SDK_HOME"
elif [[ -n "${DEVECO_SDK_HOME:-}" && -z "${HOS_SDK_HOME:-}" ]]; then
  export HOS_SDK_HOME="$DEVECO_SDK_HOME"
elif [[ -z "${HOS_SDK_HOME:-}" && -d "/Applications/DevEco-Studio.app/Contents/sdk" ]]; then
  export DEVECO_SDK_HOME="/Applications/DevEco-Studio.app/Contents/sdk"
  export HOS_SDK_HOME="$DEVECO_SDK_HOME"
  export JAVA_HOME="${JAVA_HOME:-/Applications/DevEco-Studio.app/Contents/jbr/Contents/Home}"
  export NODE_HOME="${NODE_HOME:-/Applications/DevEco-Studio.app/Contents/tools/node}"
  export PATH="/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin:/Applications/DevEco-Studio.app/Contents/tools/ohpm/bin:/Applications/DevEco-Studio.app/Contents/tools/node/bin:$JAVA_HOME/bin:$PATH"
fi

# GitCode OHOS plugin mirrors include example LFS binaries requiring auth; skip LFS smudge.
export GIT_LFS_SKIP_SMUDGE=1

apply_patch_idempotent() {
  local target_dir="$1"
  local patch_path="$2"
  local label="$3"
  local tmp_patch
  tmp_patch="$(mktemp)"
  tr -d '\r' < "$patch_path" > "$tmp_patch"

  if git -C "$target_dir" apply --check -R "$tmp_patch" >/dev/null 2>&1; then
    echo "  [patch] already applied: $label"
  else
    if ! git -C "$target_dir" apply "$tmp_patch"; then
      rm -f "$tmp_patch"
      echo "[ohos_build] Failed to apply patch '$label' in '$target_dir'" >&2
      exit 1
    fi
    echo "  [patch] applied: $label"
  fi
  rm -f "$tmp_patch"
}

apply_framework_patches() {
  echo "[ohos_build] Applying PiliPlus Flutter SDK patches to $FLUTTER_ROOT ..."
  local patches=(
    modal_barrier.patch
    text_selection.patch
    mouse_cursor.patch
    image_anim.patch
    layout_builder.patch
    navigation_drawer.patch
    popup_menu.patch
    fab.patch
    null_safety_for_selectable_region.patch
    selectable_region.patch
    editable_text.patch
    text_field.patch
    scroll_position.patch
    scrollable.patch
    scrollable_gesture.patch
    draggable_scrollable_sheet.patch
    scaffold.patch
    text.patch
    text_painter.patch
    sliver.patch
    double_tap_gesture.patch
    media_query.patch
    hero.patch
    sliver_list.patch
    sliver_persistent_header.patch
    bottom_sheet_android.patch
    scroll_view.patch
    navigator.patch
  )
  for name in "${patches[@]}"; do
    if [[ -f "$REPO_ROOT/tool/ohos_patches/$name" ]]; then
      apply_patch_idempotent "$FLUTTER_ROOT" "$REPO_ROOT/tool/ohos_patches/$name" "ohos_patches/$name"
    elif [[ -f "$REPO_ROOT/lib/scripts/$name" ]]; then
      apply_patch_idempotent "$FLUTTER_ROOT" "$REPO_ROOT/lib/scripts/$name" "lib/scripts/$name"
    else
      echo "[ohos_build] Missing patch file: $name" >&2
      exit 1
    fi
  done
}

find_pub_pkg_dir() {
  local pkg_name="$1"
  python3 - ".dart_tool/package_config.json" "$pkg_name" <<'PY'
import json, os, sys
from urllib.parse import unquote, urlparse

cfg_path, pkg_name = sys.argv[1], sys.argv[2]
data = json.load(open(cfg_path, 'r', encoding='utf-8'))
for pkg in data.get('packages', []):
    if pkg.get('name') == pkg_name:
        uri = pkg.get('rootUri', '')
        if uri.startswith('file://'):
            path = unquote(urlparse(uri).path)
        else:
            path = os.path.normpath(os.path.join(os.path.dirname(cfg_path), uri))
        if os.path.isdir(path):
            print(path)
            sys.exit(0)
sys.exit(1)
PY
}

apply_pub_cache_patches() {
  local material_dir cupertino_dir
  material_dir="$(find_pub_pkg_dir material_ui)"
  echo "[ohos_build] Applying material_ui patches to $material_dir ..."
  local material_patches=(
    modal_barrier_material.patch
    navigation_drawer.patch
    popup_menu.patch
    fab.patch
    text_field.patch
    scaffold.patch
    tabs.patch
    hero_controller.patch
    app_bar.patch
    flexible_space_bar.patch
    bottom_sheet_android.patch
  )
  for name in "${material_patches[@]}"; do
    local chosen="$REPO_ROOT/lib/scripts/material/$name"
    if [[ -f "$REPO_ROOT/tool/ohos_patches/material/$name" ]]; then
      chosen="$REPO_ROOT/tool/ohos_patches/material/$name"
    fi
    apply_patch_idempotent "$material_dir" "$chosen" "material/$name"
  done

  cupertino_dir="$(find_pub_pkg_dir cupertino_ui)"
  echo "[ohos_build] Applying cupertino_ui patches to $cupertino_dir ..."
  local cupertino_chosen="$REPO_ROOT/lib/scripts/cupertino/nav_bar.patch"
  if [[ -f "$REPO_ROOT/tool/ohos_patches/cupertino/nav_bar.patch" ]]; then
    cupertino_chosen="$REPO_ROOT/tool/ohos_patches/cupertino/nav_bar.patch"
  fi
  apply_patch_idempotent "$cupertino_dir" "$cupertino_chosen" "cupertino/nav_bar.patch"

  if [[ -f "$REPO_ROOT/tool/ohos_patch_target_platform.dart" ]]; then
    "$DART_BIN" "$REPO_ROOT/tool/ohos_patch_target_platform.dart" "$material_dir/lib" "$cupertino_dir/lib"
  fi

  local inappwebview_dir inappwebview_root
  inappwebview_dir="$(find_pub_pkg_dir flutter_inappwebview_ohos)"
  inappwebview_root="$(dirname "${inappwebview_dir%/}")"
  echo "[ohos_build] Applying flutter_inappwebview_ohos patches to $inappwebview_root ..."
  apply_patch_idempotent "$inappwebview_root" "$REPO_ROOT/tool/ohos_patches/inappwebview/lazy_controller.patch" "inappwebview/lazy_controller.patch"
}

mount_overlay_level() {
  local src_dir="$1"
  local dst_dir="$2"
  local skip_name="$3"
  mkdir -p "$dst_dir"
  local entry base
  shopt -s dotglob nullglob
  for entry in "$src_dir"/*; do
    base="$(basename "$entry")"
    if [[ "$base" == "$skip_name" ]]; then
      continue
    fi
    if [[ -d "$entry" ]]; then
      ln -s "$entry" "$dst_dir/$base"
    else
      cp -f "$entry" "$dst_dir/$base"
    fi
  done
  shopt -u dotglob nullglob
}

if [[ "$EPHEMERAL_DIR" == /* ]]; then
  WORK_DIR="$EPHEMERAL_DIR"
else
  WORK_DIR="$REPO_ROOT/$EPHEMERAL_DIR"
fi
echo "[ohos_build] Preparing ephemeral OHOS workspace at $WORK_DIR ..."
rm -rf "$WORK_DIR"

"$DART_BIN" "$REPO_ROOT/tool/ohos_pubspec.dart" \
  --ephemeral-dir "$WORK_DIR" \
  --sdk "$EPHEMERAL_SDK" \
  --flutter "$EPHEMERAL_FLUTTER"

ln -s "$REPO_ROOT/assets" "$WORK_DIR/assets"
ln -s "$REPO_ROOT/ohos_plugins" "$WORK_DIR/ohos_plugins"
ln -s "$REPO_ROOT/tool" "$WORK_DIR/tool"

for f in analysis_options.yaml .metadata; do
  if [[ -f "$REPO_ROOT/$f" ]]; then
    cp -f "$REPO_ROOT/$f" "$WORK_DIR/$f"
  fi
done

# Ephemeral lib/ overlay so upstream lib/ stays untouched.
mount_overlay_level "$REPO_ROOT/lib" "$WORK_DIR/lib" "common"
mount_overlay_level "$REPO_ROOT/lib/common" "$WORK_DIR/lib/common" "widgets"
mount_overlay_level "$REPO_ROOT/lib/common/widgets" "$WORK_DIR/lib/common/widgets" "flutter"

rm -rf "$WORK_DIR/lib/utils"
mount_overlay_level "$REPO_ROOT/lib/utils" "$WORK_DIR/lib/utils" "font_utils.dart"
python3 - "$REPO_ROOT/lib/utils/font_utils.dart" "$WORK_DIR/lib/utils/font_utils.dart" <<'PY'
import sys
src, dst = sys.argv[1], sys.argv[2]
raw = open(src, 'r', encoding='utf-8').read()
patched = (
    raw.replace('GetDC(null)', 'GetDC(0)')
       .replace('const LPARAM(0)', '0')
       .replace('ReleaseDC(null, hdc)', 'ReleaseDC(0, hdc)')
)
open(dst, 'w', encoding='utf-8').write(patched)
PY

cp -R "$REPO_ROOT/lib/common/widgets/flutter" "$WORK_DIR/lib/common/widgets/flutter"
"$DART_BIN" "$REPO_ROOT/tool/ohos_patch_target_platform.dart" "$WORK_DIR/lib/common/widgets/flutter"

# Materialize ohos/ copy (excluding stale build caches) so repo ohos/ remains clean.
mkdir -p "$WORK_DIR/ohos"
python3 - "$REPO_ROOT/ohos" "$WORK_DIR/ohos" <<'PY'
import os, shutil, sys
src, dst = sys.argv[1], sys.argv[2]
skip = {'oh_modules', 'node_modules', '.hvigor', 'build', '.cxx', 'har', 'local.properties'}
def copy_tree(s, d):
    os.makedirs(d, exist_ok=True)
    for name in os.listdir(s):
        if name in skip:
            continue
        sp = os.path.join(s, name)
        dp = os.path.join(d, name)
        if os.path.isdir(sp):
            copy_tree(sp, dp)
        else:
            shutil.copy2(sp, dp)
copy_tree(src, dst)
PY

pushd "$WORK_DIR" >/dev/null

echo "[ohos_build] Running flutter pub get in $WORK_DIR ..."
"$FLUTTER_BIN" pub get

# Hvigor rejects symlinked paths in modules[].srcPath; rewrite ephemeral ohos_plugins path to real repo path.
if [[ -f ".flutter-plugins-dependencies" ]]; then
  python3 - "$WORK_DIR" "$REPO_ROOT" <<'PY'
import os, sys
work_norm = os.path.normpath(sys.argv[1]).rstrip('/')
work_real = os.path.realpath(sys.argv[1]).rstrip('/')
repo_norm = os.path.normpath(sys.argv[2]).rstrip('/')
p = '.flutter-plugins-dependencies'
raw = open(p, 'r', encoding='utf-8').read()
fixed = raw.replace(f'{work_norm}/ohos_plugins/', f'{repo_norm}/ohos_plugins/')
if work_real != work_norm:
    fixed = fixed.replace(f'{work_real}/ohos_plugins/', f'{repo_norm}/ohos_plugins/')
open(p, 'w', encoding='utf-8').write(fixed)
PY
fi

apply_framework_patches
apply_pub_cache_patches

BUILD_ARGS=(
  build hap
  "--$BUILD_MODE"
  --no-pub
  --target-platform ohos-arm64
  --no-codesign
  --dart-define=ENABLE_FLEX_OVERFLOW=false
)

if [[ -n "$DART_DEFINE_FILE" ]]; then
  ABS_DEFINE="$DART_DEFINE_FILE"
  if [[ "$ABS_DEFINE" != /* ]]; then
    ABS_DEFINE="$REPO_ROOT/$ABS_DEFINE"
  fi
  if [[ -f "$ABS_DEFINE" ]]; then
    BUILD_ARGS+=("--dart-define-from-file=$ABS_DEFINE")
  fi
fi

echo "[ohos_build] Running flutter ${BUILD_ARGS[*]} ..."
"$FLUTTER_BIN" "${BUILD_ARGS[@]}"

HAP_PATH="$(find "$WORK_DIR/ohos/entry/build" -type f -name '*.hap' | head -n 1 || true)"
if [[ -z "$HAP_PATH" || ! -f "$HAP_PATH" ]]; then
  echo "[ohos_build] No .hap artifact produced under $WORK_DIR/ohos/entry/build" >&2
  exit 1
fi

# Verify every packaged .so inside the HAP is ELF arm64-v8a (e_machine == 0xB7).
python3 - "$HAP_PATH" <<'PY'
import struct, sys, zipfile
hap = sys.argv[1]
with zipfile.ZipFile(hap, 'r') as zf:
    sos = [n for n in zf.namelist() if n.endswith('.so')]
    if not sos:
        raise SystemExit(f"[ohos_build] HAP '{hap}' contains no native .so libraries")
    for name in sos:
        if not name.startswith('libs/arm64-v8a/'):
            raise SystemExit(f"[ohos_build] Unexpected ABI entry '{name}' in '{hap}'")
        hdr = zf.read(name)[:20]
        if len(hdr) < 20 or hdr[:4] != b'\x7fELF':
            raise SystemExit(f"[ohos_build] Invalid ELF header for '{name}'")
        e_machine = struct.unpack('<H', hdr[18:20])[0]
        if e_machine != 0xB7:
            raise SystemExit(f"[ohos_build] Expected arm64-v8a (0xB7) for '{name}', got 0x{e_machine:X}")
    print(f"[ohos_build] Verified {len(sos)} native .so entries in {hap} are ELF arm64-v8a.")
PY

popd >/dev/null

if [[ -n "$OUTPUT_HAP" ]]; then
  ABS_OUT="$OUTPUT_HAP"
  if [[ "$ABS_OUT" != /* ]]; then
    ABS_OUT="$REPO_ROOT/$ABS_OUT"
  fi
  mkdir -p "$(dirname "$ABS_OUT")"
  cp -f "$HAP_PATH" "$ABS_OUT"
  ls -lh "$ABS_OUT"
else
  ls -lh "$HAP_PATH"
fi
