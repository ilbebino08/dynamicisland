#!/usr/bin/env bash
# Runs the on-device checks by itself: System UI frames while the shade moves (before, during and after music), the
# music pill and player. Needs an unlocked phone (1080x2340) and a paused song in Spotify.
# Usage: scripts/device-tests.sh [volume to put back, default: the current one]     Screenshots go to $SHOTS.
set -uo pipefail
cd "$(dirname "$0")/.."
A="${ANDROID_HOME:-$HOME/Android/Sdk}/platform-tools/adb"; UI=com.android.systemui; SP=com.spotify.music
SHOTS="${SHOTS:-${TMPDIR:-/tmp}/dynamicisland-shots}"; mkdir -p "$SHOTS"
FAILED=0
check() { if eval "$2"; then echo "OK    $1"; else echo "FAIL  $1"; FAILED=1; fi; }
log() { "$A" logcat -d -s DynamicIsland; }
shot() { "$A" exec-out screencap -p > "$SHOTS/$1.png"; }
playing() { "$A" shell dumpsys media_session | grep -A14 " $SP/" | grep -q 'state=PLAYING'; }
volume() { "$A" shell cmd media_session volume --stream 3 "$@" 2>/dev/null; }
frames() { # name, what the phone does meanwhile
  "$A" shell "dumpsys gfxinfo $UI reset >/dev/null; $2; dumpsys gfxinfo $UI" | awk -v n="$1" '/Total frames/&&!f{f=$NF}
    /^Janky frames:/&&!j{j=$3" "$4}/^99th percentile/&&!p{p=$3} END{printf "      %-24s frames %s, late %s, p99 %s\n",n,f,j,p}'; }
SHADE='for i in 1 2 3 4; do cmd statusbar expand-notifications; sleep 1.2; cmd statusbar collapse; sleep 1.2; done'

[ "$(scripts/device.sh locked)" = no ] || { echo "The phone is locked: unlock it first."; exit 1; }
OLD="${1:-$(volume --get | grep -oE 'is [0-9]+' | grep -oE '[0-9]+')}"
restore() {
  "$A" shell cmd statusbar collapse
  if playing; then "$A" shell cmd media_session dispatch pause; fi
  [ -z "$OLD" ] || volume --set "$OLD" >/dev/null
  "$A" shell input keyevent KEYCODE_HOME
}
trap restore EXIT
PID=$("$A" shell pidof $UI)
"$A" logcat -c; "$A" logcat -b crash -c; volume --set 2 >/dev/null

"$A" shell input keyevent KEYCODE_HOME; sleep 2
frames "shade, no music" "$SHADE"

"$A" shell monkey -p $SP -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1; sleep 5
playing || "$A" shell input tap 980 2062   # the mini player's button
sleep 3
check "Spotify plays" playing
"$A" shell input keyevent KEYCODE_HOME; sleep 3
check "music is on the island" "log | grep -q 'item .*media:$SP'"
shot music-pill
frames "pill with music, 5 s" "sleep 5"
"$A" shell "cmd statusbar expand-notifications"; sleep 2; shot music-shade; "$A" shell "cmd statusbar collapse"; sleep 1
frames "shade, music 1" "$SHADE"; frames "shade, music 2" "$SHADE"

"$A" shell cmd media_session dispatch pause; sleep 2
check "Spotify pauses" "! playing"
frames "pill, music paused, 5 s" "sleep 5"
frames "shade, after music" "$SHADE"

# A message cannot be tried here: notifications posted over adb are never rated high enough for a banner.

check "System UI did not restart" "[ \"$("$A" shell pidof $UI)\" = \"$PID\" ]"
check "no crash" "! \"$A\" logcat -d -b crash | grep -qE '$UI|dynamicisland'"
check "no contained exception" "! log | grep -qiE 'exception|failed'"
log | grep -iE 'exception|failed|banner of|item (added|removed)' | cut -c34-170 | tail -12
exit $FAILED
