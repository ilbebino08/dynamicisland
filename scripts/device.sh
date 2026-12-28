#!/usr/bin/env bash
# The steps repeated on every on-device test, as one command each. Usage: scripts/device.sh <command> [args]
#   install            build the debug APK, run the unit tests, install it on the connected phone
#   restart-ui         restart System UI so it loads the new module code (this locks the phone)
#   locked             print whether the phone is locked (yes/no)
#   launch <package>   force-stop the app, clear the log, start it (an injected app must restart to load the hooks)
#   shot [name]        screenshot into $SHOTS (default: the system temp dir), prints the file path
#   burst <n> [secs]   n screenshots, secs apart (default 0.5), prints their paths
#   log [pattern]      the module's log (tag DynamicIsland), only lines matching the pattern
#   focus              the window that has the focus
#   claude-code        in the Claude app, from a chat screen: open the first Code session (taps for a 1080x2340 screen)
#   claude-chat        in the Claude app: open the menu and start a new chat
#   say <text>         type text in the focused field and press the send button of the Claude chat
set -euo pipefail
cd "$(dirname "$0")/.."
export JAVA_HOME="${JAVA_HOME:-/usr/lib/jvm/java-17-openjdk}"
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Android/Sdk}"
ADB="$ANDROID_HOME/platform-tools/adb"
SHOTS="${SHOTS:-${TMPDIR:-/tmp}/dynamicisland-shots}"
mkdir -p "$SHOTS"

tap() { "$ADB" shell input tap "$1" "$2"; }
cmd="${1:-}"; shift || true
case "$cmd" in
  install)
    ./gradlew -q installDebug testDebugUnitTest 2>&1 | grep -v '^Note' || true ;;
  restart-ui)
    "$ADB" shell pkill -f com.android.systemui; sleep 4
    "$0" locked ;;
  locked)
    if "$ADB" shell dumpsys window | grep -m1 -q 'showing=true'; then echo yes; else echo no; fi ;;
  launch)
    pkg="${1:?package name}"
    "$ADB" shell am force-stop "$pkg"; sleep 1; "$ADB" logcat -c
    "$ADB" shell monkey -p "$pkg" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1; sleep 8 ;;
  shot)
    out="$SHOTS/${1:-shot}.png"; "$ADB" exec-out screencap -p > "$out"; echo "$out" ;;
  burst)
    n="${1:?count}"; gap="${2:-0.5}"
    for i in $(seq 1 "$n"); do "$0" shot "burst$i"; sleep "$gap"; done ;;
  log)
    "$ADB" logcat -d -s DynamicIsland:V | grep -E "${1:-.}" | cut -c40-260 ;;
  focus)
    "$ADB" shell dumpsys window | grep -m1 mCurrentFocus | cut -c1-120 ;;
  claude-code)
    tap 68 184; sleep 2; tap 220 705; sleep 3; tap 450 800; sleep 3 ;;
  claude-chat)
    tap 68 184; sleep 2; tap 700 2190; sleep 2 ;;
  say)
    text="${1:?text}"; tap 400 2180; sleep 1
    "$ADB" shell input text "${text// /%s}"; sleep 1; tap 961 1287 ;;
  *)
    sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
