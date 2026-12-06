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
adb pull /sdcard/applebot-window.xml "$RUNNER_TEMP/applebot-window.xml" >/dev/null
read -r x y < <(python3 - "$RUNNER_TEMP/applebot-window.xml" <<'PYCODE'
import re, sys, xml.etree.ElementTree as ET
for node in ET.parse(sys.argv[1]).iter():
    if node.get('text') == 'Retry':
        x1, y1, x2, y2 = map(int, re.findall(r'\d+', node.get('bounds')))
        print((x1 + x2) // 2, (y1 + y2) // 2)
        break
else:
    sys.exit('Retry button not found')
PYCODE
)
adb shell input tap "$x" "$y"
wait_for_state offline

adb shell svc wifi enable
wait_for_state online
adb shell svc wifi disable
wait_for_state offline
adb shell svc wifi enable
wait_for_state online

# Emulator cellular data is simulated, not a physical mobile carrier.
adb shell svc wifi disable
adb shell svc data enable
wait_for_state online
adb shell svc data disable
wait_for_state offline
adb shell svc data enable
wait_for_state online

echo '::notice title=Connectivity test::Offline startup, Retry, simulated Wi-Fi and mobile data, interruption and automatic recovery passed on emulator.'
