#!/usr/bin/env bash
set -euo pipefail

# Runs on an Android emulator after installation. ADB radio toggles simulate
# device connectivity; they do not substitute for testing on a physical carrier.
package=com.applebot.app
message='Internet connection required. Please connect to the internet to use APPLE BOT.'

fail() {
  echo "::error title=Connectivity test::$*"
  adb shell dumpsys connectivity | tail -80 || true
  exit 1
}
wait_for_state() {
  local expected="$1" dump
  for ((i=0; i<30; i++)); do
    adb shell uiautomator dump /sdcard/applebot-window.xml >/dev/null 2>&1 || true
    dump=$(adb shell cat /sdcard/applebot-window.xml 2>/dev/null | tr -d '\r' || true)
    if [[ "$expected" == offline && "$dump" == *"$message"* && "$dump" == *'text="Retry"'* ]]; then
      echo "Observed offline screen and Retry button"
      return 0
    fi
    if [[ "$expected" == online && "$dump" == *'android.webkit.WebView'* && "$dump" != *"$message"* ]]; then
      echo "Observed application WebView"
      return 0
    fi
    sleep 2
  done
  fail "Timed out waiting for $expected; last UI: $dump"
}

adb shell svc wifi disable
adb shell svc data disable
adb shell am force-stop "$package"
adb shell monkey -p "$package" 1 >/dev/null
wait_for_state offline
# Tap Retry while offline: the gate must stay closed.
adb shell input tap 540 1380 || true
wait_for_state offline

adb shell svc wifi enable
wait_for_state online
adb shell svc wifi disable
wait_for_state offline
adb shell svc wifi enable
wait_for_state online

echo '::notice title=Connectivity test::Offline startup, Wi-Fi recovery, interruption and automatic recovery passed on emulator.'
