#!/usr/bin/env bash
set -euo pipefail

dest="${TARGET_BUILD_DIR:?TARGET_BUILD_DIR is required}/${EXECUTABLE_FOLDER_PATH:?EXECUTABLE_FOLDER_PATH is required}/queravued"

if [[ -n "${QUERAVUE_CORE_BUILD:-}" ]]; then
  src="${QUERAVUE_CORE_BUILD}"
  if [[ ! -x "$src" ]]; then
    echo "error: core binary not found at $src." >&2
    exit 1
  fi
else
  repo_root="$(cd "${SRCROOT:?SRCROOT is required}/../.." && pwd)"
  core_dir="${repo_root}/core"
  src="${core_dir}/bin/queravued"

  needs_build=false
  if [[ ! -x "$src" ]]; then
    needs_build=true
  elif [[ -n "$(find "$core_dir" \
    \( -path "$core_dir/bin" -o -name '.*' \) -prune -o \
    \( -type f \( -name '*.go' -o -name '*.js' -o -name 'go.mod' -o -name 'go.sum' \) \
       -o -type d \( -path "$core_dir/cmd*" -o -path "$core_dir/internal*" \) \) \
    -newer "$src" -print -quit)" ]]; then
    needs_build=true
  fi

  if [[ "$needs_build" == true ]]; then
    # Keep existing PATH entries first so CI toolchains and version managers win.
    export PATH="${PATH}:/opt/homebrew/bin:/usr/local/go/bin:/usr/local/bin:${HOME}/go/bin"
    if ! command -v go >/dev/null 2>&1; then
      echo "error: core binary at $src is missing or stale and 'go' was not found in PATH. Run 'make core' first." >&2
      exit 1
    fi

    target="core"
    if [[ -x "$src" ]] && go version -m "$src" 2>/dev/null | grep -Eq '^[[:space:]]+build[[:space:]]+-tags=.*duckdb'; then
      target="core-duckdb"
    fi

    echo "Building queravued ($target)..."
    # Clear Xcode toolchain and make env vars so Go builds with the host toolchain.
    env -u CC -u CXX -u CFLAGS -u CXXFLAGS -u LDFLAGS -u SDKROOT -u ARCHS -u MACOSX_DEPLOYMENT_TARGET -u MAKEFLAGS -u MAKELEVEL \
      make -C "$repo_root" "$target"
  fi
fi

mkdir -p "$(dirname "$dest")"
cp -f "$src" "$dest"
codesign --force --sign "${EXPANDED_CODE_SIGN_IDENTITY:--}" --timestamp=none "$dest"
