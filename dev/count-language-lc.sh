#!/usr/bin/env bash

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd -- "$script_dir/.." && pwd)"

count_lines() {
  find "$repo_root" \
    -type d -name vendor -prune -o \
    -type f "$@" -print0 |
    xargs -0 cat |
    wc -l |
    awk '{ print $1 + 0 }'
}

dart_lines="$(count_lines -name '*.dart' \
  ! -name '*.g.dart' ! -name '*.freezed.dart' ! -name '*.gr.dart' ! -name '*.gen.dart')"
go_lines="$(count_lines -name '*.go' \
  ! -name '*.pb.go' ! -name '*.pb.gw.go' ! -name '*_gen.go' ! -name '*.gen.go' \
  ! -name '*_mock.go' ! -name 'mock_*.go' ! -name '*_templ.go')"

printf 'Dart:  %s lines\n' "$dart_lines"
printf 'Go:    %s lines\n' "$go_lines"
printf 'Total: %s lines\n' "$((dart_lines + go_lines))"

