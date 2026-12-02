#!/bin/sh
# Runs steps in a booted simulator in which the app is already running:
#
#   tool/ios_drive/drive.sh <simulator id> <folder> "<steps>"
#
# The steps are listed at the top of Drive.swift. Pictures, dumps, the
# build and the log of the last run (last.log) go into <folder>, which
# should be outside the project. Prints what the steps report and whether
# the run passed. The first run builds and takes about half a minute.
set -u
here=$(cd "$(dirname "$0")" && pwd)
udid=$1
out=$2
steps=$3
mkdir -p "$out"
out=$(cd "$out" && pwd)
TEST_RUNNER_STEPS="$steps" TEST_RUNNER_OUT="$out" \
  xcodebuild test -project "$here/Drive.xcodeproj" -scheme Drive \
  -destination "platform=iOS Simulator,id=$udid" -derivedDataPath "$out/dd" \
  > "$out/last.log" 2>&1
code=$?
grep -E "STEP-FAILED|^HAS |error:|Test Case .*(passed|failed)|\*\* TEST" "$out/last.log" | tail -20
exit $code
