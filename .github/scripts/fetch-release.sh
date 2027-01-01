#!/usr/bin/env bash
# Copies finished releases, file for file, from Isle's code repository to this one, where the website and installed copies look.
#   fetch-release.sh          every release newer than the newest one here
#   fetch-release.sh v2.0.8   that one
# It needs no key: the code repository is public, and GitHub lets a workflow write to its own repository.
# Safe to run again. Nothing is visible here until every file has arrived.
set -euo pipefail
FROM="${FROM:-Proxyy587/isle-app}"; TO="${TO:-wannabeOSS/isle}"
tags() { gh release list -R "$1" --exclude-drafts --exclude-pre-releases --limit 100 --json tagName --jq '.[].tagName' | sort -V; }
newer() { [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -1)" = "$1" ]; }

HERE="$(tags "$TO")"; NEWEST="$(echo "$HERE" | tail -1)"; NEWEST="${NEWEST:-v0.0.0}"
if [ -n "${1:-}" ]; then TODO="$1"; else TODO=""; for t in $(tags "$FROM"); do if newer "$t" "$NEWEST"; then TODO="$TODO $t"; fi; done; fi
[ -n "$TODO" ] || { echo "nothing new: $NEWEST is the newest in both"; exit 0; }

for TAG in $TODO; do
  [[ "$TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "not a version: $TAG"; exit 1; }
  if echo "$HERE" | grep -qx "$TAG"; then echo "$TAG is already here"; continue; fi
  DIR="$(mktemp -d)"; NOTES="$(mktemp)"
  gh release download "$TAG" -R "$FROM" -D "$DIR"
  gh release view "$TAG" -R "$FROM" --json body --jq .body > "$NOTES"
  # The list that installed copies read must name the files here. The signatures are of the files themselves, so they stay true.
  jq --arg base "https://github.com/$TO/releases/download/$TAG/" '.platforms |= map_values(.url |= $base + (split("/") | last))' "$DIR/latest.json" > "$NOTES.json" && mv "$NOTES.json" "$DIR/latest.json"
  jq -e '.platforms | has("darwin-aarch64") and has("darwin-x86_64") and has("windows-x86_64") and has("linux-x86_64")' "$DIR/latest.json" > /dev/null
  for f in $(jq -r '.platforms[].url | split("/") | last' "$DIR/latest.json" | sort -u); do [ -s "$DIR/$f" ] || { echo "latest.json names $f, which is not in the release"; exit 1; }; done
  gh release view "$TAG" -R "$TO" > /dev/null 2>&1 || gh release create "$TAG" -R "$TO" --draft --title "Isle $TAG" --notes-file "$NOTES"
  gh release upload "$TAG" -R "$TO" --clobber "$DIR"/*
  # An older release that is copied later never takes "Latest" from a newer one.
  LATEST=false; if newer "$TAG" "$NEWEST"; then LATEST=true; NEWEST="$TAG"; fi
  gh release edit "$TAG" -R "$TO" --draft=false --latest="$LATEST"
  [ -z "${GITHUB_OUTPUT:-}" ] || echo "copied=$TAG" >> "$GITHUB_OUTPUT"
  rm -rf "$DIR" "$NOTES"; echo "$TAG is here now"
done
