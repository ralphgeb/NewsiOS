#!/bin/zsh
# App Store screenshots on this Mac's simulator (the same pages as the GitHub workflow).
#   tools/appstore/shots-mac.sh [en|ar] [simulator id]
# Build first (Debug, simulator, -DDEMO_UNLOCKED) into build/. Arabic: the app in Arabic, Gregorian
# dates, the weather in Riyadh, no metro card (Scout has none there); saved in tools/appstore/shots-ar.
set -u
cd "$(dirname "$0")/../.."
LANG_CODE=${1:-ar}
UDID=${2:-B59C1888-4D45-493F-A71C-A4EB69A533E6}
APP=build/Build/Products/Debug-iphonesimulator/Scout.app
if [ "$LANG_CODE" = "ar" ]; then
  OUT=tools/appstore/shots-ar; LAT=24.7136; LON=46.6753
  LANG_ARGS=(-scoutLanguage ar -AppleLanguages "(ar)" -AppleLocale "ar_SA@calendar=gregorian;numbers=latn" -today.hidden tube)
else
  OUT=tools/appstore/shots; LAT=51.5072; LON=-0.1276
  LANG_ARGS=(-scoutLanguage en -AppleLanguages "(en)" -AppleLocale en_GB)
fi
mkdir -p "$OUT"
STORY=$(curl -s https://raw.githubusercontent.com/ralphgeb/ScoutAI/main/data/briefing.json | python3 -c "
import json,sys
b=json.load(sys.stdin)
t=(b.get('editions') or [{}])[0].get('top_stories') or []
print(t[0]['story_id'] if t else '')")
xcrun simctl boot "$UDID" 2>/dev/null
xcrun simctl status_bar "$UDID" override --time "9:41" --batteryLevel 100 --batteryState charged --cellularBars 4 --wifiBars 3 --operatorName ""
xcrun simctl install "$UDID" "$APP"
xcrun simctl privacy "$UDID" grant location com.ralphgeb.scout
xcrun simctl location "$UDID" set $LAT,$LON
launch() { xcrun simctl launch --terminate-running-process "$UDID" com.ralphgeb.scout -onboarded YES "${LANG_ARGS[@]}" "$@" >/dev/null; sleep 12; }
shot() { xcrun simctl io "$UDID" screenshot "$OUT/$1.png" >/dev/null 2>&1; echo "$1"; }
launch -scoutTab 0
for MODE in light dark; do
  xcrun simctl ui "$UDID" appearance $MODE; sleep 3
  launch -scoutTab 0; shot "today-$MODE"
  launch -scoutTab 1; shot "briefings-$MODE"
  launch -scoutStartURL "scout://news?section=World"; sleep 3; shot "world-$MODE"
  launch -scoutStartURL "scout://news?section=Finance"; sleep 3; shot "finance-$MODE"
  launch -scoutStartURL "scout://news?section=Fashion"; sleep 3; shot "fashion-$MODE"
  launch -scoutTab 2; shot "stocks-$MODE"
  launch -scoutStartURL "scout://stocks/GOOGL"; sleep 5; shot "stock-$MODE"
  [ -n "$STORY" ] && { launch -scoutStartURL "scout://story/$STORY"; sleep 4; shot "story-$MODE"; }
done
xcrun simctl ui "$UDID" appearance light
for LOOK in ocean blush forest; do launch -scoutTab 0 -scoutPreset $LOOK; sleep 2; shot "look-$LOOK"; done
xcrun simctl status_bar "$UDID" clear
