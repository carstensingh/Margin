#!/bin/bash
# Margin milestone gate. Run from anywhere: Scripts/gate.sh (no arguments).
# Regenerates the project, runs the audit, both unit test targets and the UI suite
# split across four simulators, retries each failed UI test once, and prints one table.
# The UI tests are built once and the same build runs on every simulator.
# GATE_SIM_A to GATE_SIM_D override the simulators (default Margin-qa, -qa2, -qa3, -qa4).
# GATE_OUT overrides the folder for logs and result bundles.
# Exits non-zero if any row is FAIL.

set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SIM_A="${GATE_SIM_A:-Margin-qa}"
SIM_B="${GATE_SIM_B:-Margin-qa2}"
SIM_C="${GATE_SIM_C:-Margin-qa3}"
SIM_D="${GATE_SIM_D:-Margin-qa4}"
DD_A="/private/tmp/margin-dd/qa"
DD_B="/private/tmp/margin-dd/qa2"
DD_C="/private/tmp/margin-dd/qa3"
DD_D="/private/tmp/margin-dd/qa4"
OUT="${GATE_OUT:-$(mktemp -d "${TMPDIR:-/tmp}/margin-gate.XXXXXX")}"
SCREENS="MarginUITests/ReaderScreensUITests"
POPUPS="MarginUITests/ReaderPopupsUITests"
LIBRARY="MarginUITests/LibraryScreensUITests"
SWITCHES=(testSwitchKeepsPositionFixture01 testSwitchKeepsPositionFixture02 testSwitchKeepsPositionFixture03
  testSwitchKeepsPositionFixture04 testSwitchKeepsPositionFixture05 testSwitchFromLowerInAColumn)
XCTESTRUN=""
ROWS="$OUT/rows.txt"

mkdir -p "$OUT"
: > "$ROWS"
cd "$ROOT" || exit 2

row() {
  printf '%s\t%s\n' "$1" "$2" >> "$ROWS"
}

step() {
  local name="$1" log="$2"
  shift 2
  if "$@" > "$log" 2>&1; then
    row "$name" "PASS"
    return 0
  fi
  row "$name" "FAIL"
  return 1
}

unit() {
  local name="$1" sim="$2" dd="$3"
  shift 3
  local log="$OUT/unit-$name.log"
  if xcodebuild test -project Margin.xcodeproj "$@" \
      -destination "platform=iOS Simulator,name=$sim" -derivedDataPath "$dd" > "$log" 2>&1; then
    local count
    count="$(grep -E 'Test run with [0-9]+ tests' "$log" | tail -1 | sed -E 's/.*Test run with ([0-9]+ tests in [0-9]+ suites).*/\1/')"
    printf '%s\t%s\n' "unit: $name (${count:-no count})" "PASS" > "$OUT/unit-$name.row"
  else
    printf '%s\t%s\n' "unit: $name" "FAIL" > "$OUT/unit-$name.row"
  fi
}

results() {
  grep -E "^Test Case '-\[MarginUITests\.[A-Za-z0-9_]+ [A-Za-z0-9_]+\]' (passed|failed)" "$1" \
    | sed -E "s/^Test Case '-\[MarginUITests\.([A-Za-z0-9_]+) ([A-Za-z0-9_]+)\]' (passed|failed).*/\1\/\2 \3/"
}

ui() {
  local tag="$1" sim="$2" dd="$3"
  shift 3
  local log="$OUT/ui-$tag.log" rows="$OUT/ui-$tag.rows"
  : > "$rows"
  "$ROOT/Scripts/prepare-ui-sim.sh" "$sim" > "$OUT/ui-$tag-prepare.log" 2>&1 || true
  xcodebuild test-without-building -xctestrun "$XCTESTRUN" "$@" \
    -destination "platform=iOS Simulator,name=$sim" -derivedDataPath "$dd" \
    -resultBundlePath "$OUT/ui-$tag.xcresult" > "$log" 2>&1
  results "$log" > "$OUT/ui-$tag.first"
  if [ ! -s "$OUT/ui-$tag.first" ]; then
    printf '%s\t%s\n' "ui run on $sim (no tests ran)" "FAIL" > "$rows"
    return
  fi
  local retry=()
  while read -r name outcome; do
    [ "$outcome" = "failed" ] && retry+=("-only-testing:MarginUITests/$name")
  done < "$OUT/ui-$tag.first"
  : > "$OUT/ui-$tag.second"
  if [ "${#retry[@]}" -gt 0 ]; then
    xcodebuild test-without-building -xctestrun "$XCTESTRUN" "${retry[@]}" \
      -destination "platform=iOS Simulator,name=$sim" -derivedDataPath "$dd" \
      -resultBundlePath "$OUT/ui-$tag-rerun.xcresult" > "$OUT/ui-$tag-rerun.log" 2>&1
    results "$OUT/ui-$tag-rerun.log" > "$OUT/ui-$tag.second"
  fi
  while read -r name outcome; do
    if [ "$outcome" = "passed" ]; then
      printf '%s\t%s\n' "ui: $name ($sim)" "PASS" >> "$rows"
    elif grep -q "^$name passed$" "$OUT/ui-$tag.second"; then
      printf '%s\t%s\n' "ui: $name ($sim)" "PASS on rerun" >> "$rows"
    else
      printf '%s\t%s\n' "ui: $name ($sim)" "FAIL" >> "$rows"
    fi
  done < "$OUT/ui-$tag.first"
}

echo "gate: logs in $OUT"

if ! step "xcodegen generate" "$OUT/xcodegen.log" xcodegen generate; then
  echo "gate: project generation failed, stopping"
fi
step "audit" "$OUT/audit.log" "$ROOT/Scripts/audit.sh"

if grep -q "^xcodegen generate	PASS$" "$ROWS"; then
  unit "MarginTests" "$SIM_A" "$DD_A" -scheme Margin -only-testing:MarginTests &
  unit "ReaderLab" "$SIM_B" "$DD_B" -scheme ReaderLab &
  wait
  cat "$OUT/unit-MarginTests.row" "$OUT/unit-ReaderLab.row" >> "$ROWS"

  if xcodebuild build-for-testing -project Margin.xcodeproj -scheme Margin \
      -destination "platform=iOS Simulator,name=$SIM_A" -derivedDataPath "$DD_A" > "$OUT/ui-build.log" 2>&1; then
    XCTESTRUN="$(ls -t "$DD_A"/Build/Products/Margin_*.xctestrun 2>/dev/null | head -1)"
  fi
  if [ -z "$XCTESTRUN" ]; then
    row "ui build" "FAIL"
  else
    only=()
    skip=()
    for name in "${SWITCHES[@]}"; do
      only+=("-only-testing:$SCREENS/$name")
      skip+=("-skip-testing:$SCREENS/$name")
    done
    ui "a" "$SIM_A" "$DD_A" "-only-testing:$SCREENS" "${skip[@]}" &
    ui "b" "$SIM_B" "$DD_B" "-only-testing:$POPUPS" &
    ui "c" "$SIM_C" "$DD_C" "-only-testing:$LIBRARY" "${only[@]}" &
    ui "d" "$SIM_D" "$DD_D" -only-testing:MarginUITests "-skip-testing:$SCREENS" "-skip-testing:$POPUPS" "-skip-testing:$LIBRARY" &
    wait
    sort "$OUT/ui-a.rows" "$OUT/ui-b.rows" "$OUT/ui-c.rows" "$OUT/ui-d.rows" >> "$ROWS"
  fi
fi

echo
printf '%-78s %s\n' "CHECK" "RESULT"
printf '%-78s %s\n' "-----" "------"
while IFS=$'\t' read -r name outcome; do
  printf '%-78s %s\n' "$name" "$outcome"
done < "$ROWS"

total="$(wc -l < "$ROWS" | tr -d ' ')"
failed="$(grep -c "	FAIL$" "$ROWS" || true)"
rerun="$(grep -c "	PASS on rerun$" "$ROWS" || true)"
echo
if [ "$failed" -eq 0 ]; then
  echo "GATE PASS: $total checks, $rerun passed on rerun"
  exit 0
fi
echo "GATE FAIL: $failed of $total checks failed, $rerun passed on rerun"
exit 1
