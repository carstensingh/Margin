#!/bin/bash
# Prepares a simulator for the Margin UI tests: boots it and puts qa-import-sample.pdf
# into the Files app's On My iPhone storage, where testImportFromFiles looks for it.
# Usage: Scripts/prepare-ui-sim.sh <simulator name>

set -euo pipefail

if [ $# -ne 1 ]; then
  echo "usage: $0 <simulator name>" >&2
  exit 2
fi

NAME="$1"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SOURCE="$ROOT/Fixtures/PDFs/05-scanned-medicine.pdf"
SAMPLE="qa-import-sample.pdf"

if [ ! -f "$SOURCE" ]; then
  echo "missing fixture: $SOURCE (see Fixtures/SOURCES.md)" >&2
  exit 1
fi

UDID="$(xcrun simctl list devices available | grep -F "$NAME (" | head -1 | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')"
if [ -z "$UDID" ]; then
  echo "no available simulator named '$NAME'" >&2
  exit 1
fi

xcrun simctl bootstatus "$UDID" -b >/dev/null

GROUP="$(xcrun simctl get_app_container "$UDID" com.apple.DocumentsApp groups \
  | awk '$1 == "group.com.apple.FileProvider.LocalStorage" { $1 = ""; sub(/^[ \t]+/, ""); print }')"
if [ -z "$GROUP" ] || [ ! -d "$GROUP" ]; then
  echo "Files app local storage not found on '$NAME'" >&2
  exit 1
fi

STORAGE="$GROUP/File Provider Storage"
mkdir -p "$STORAGE"
cp "$SOURCE" "$STORAGE/$SAMPLE"
# One extra trailing byte keeps the sample from being a byte-identical duplicate of the
# seeded fixture, so its first import shows the Import sheet instead of the duplicate alert.
printf '\n' >> "$STORAGE/$SAMPLE"

echo "$NAME ($UDID): $STORAGE/$SAMPLE"
