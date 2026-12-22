#!/bin/zsh
set -euo pipefail
device="$1"
bundle="$2"
product="$3"
out="$4"
duration="$5"
appearance="${6:-light}"
[[ "$appearance" == light || "$appearance" == dark ]] || exit 35
[[ ! -e "$out" ]] || exit 36
mkdir -p "$out"
xcrun simctl bootstatus "$device" -b > "$out/status.log"
trap 'xcrun simctl status_bar "$device" clear >/dev/null 2>&1 || true' EXIT
xcrun simctl status_bar "$device" override --time 09:41 --dataNetwork wifi --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100
xcrun simctl ui "$device" appearance "$appearance"
xcrun simctl install "$device" "$product"
xcrun simctl launch --terminate-running-process "$device" "$bundle" -film -appearance "$appearance" -AppleLanguages '(en)' -AppleLocale en_US
dir="$(xcrun simctl get_app_container "$device" "$bundle" data)"
# Allow the system launch screen to finish fading on a cold install.
sleep 4
xcrun simctl io "$device" recordVideo --codec=h264 "$out/Simulator.mp4" > "$out/capture.log" 2>&1 &
rec=$!
for i in {1..120}; do
  if grep -q 'Recording started' "$out/capture.log";then break;fi
  sleep 0.1
done
if ! grep -q 'Recording started' "$out/capture.log";then cat "$out/capture.log";kill -INT "$rec" || true;exit 1;fi
sleep 0.36
touch "$dir/tmp/rewind-go"
sleep "$duration"
kill -INT "$rec"
wait "$rec"
cat "$out/capture.log" |tail -3
ls -lh "$out/Simulator.mp4"
