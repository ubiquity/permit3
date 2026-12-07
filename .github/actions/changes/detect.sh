#!/usr/bin/env bash
set -euo pipefail

paths=$(mktemp)
trap 'rm -f "$paths"' EXIT

diff_options=(--name-only -z --no-renames --ignore-submodules=none)
if [[ "$GITHUB_EVENT_NAME" == pull_request ]]; then
  diff_options+=(--merge-base)
fi

gas=false
lint=false
tests=false
if git diff "${diff_options[@]}" "$BASE_SHA" "$HEAD_SHA" -- > "$paths"; then
  while IFS= read -r -d '' path; do
    case "$path" in
      README.md|LICENSE|audits/*.pdf|ci-optimization-report.md) ;;
      .gas-snapshot) gas=true ;;
      .forge-snapshots/*.snap)
        gas=true
        tests=true
        ;;
      *)
        gas=true
        lint=true
        tests=true
        break
        ;;
    esac
  done < "$paths"
else
  printf '::warning::Could not compare commits. Running all Foundry checks.\n'
  gas=true
  lint=true
  tests=true
fi

printf 'gas=%s\nlint=%s\ntests=%s\n' "$gas" "$lint" "$tests" >> "$GITHUB_OUTPUT"
