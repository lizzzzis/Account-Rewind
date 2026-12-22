#!/bin/zsh
# Run from a checkout with Xcode 27.2 and the iOS 27.2 Simulator runtime.
set -euo pipefail
cd "$(dirname "$0")/.."
mode="${1:-both}"
side="${REWIND_SIDE:-1440}"
[[ "$side" == 1440 || "$side" == 3840 ]] || { echo "REWIND_SIDE must be 1440 or 3840"; exit 1; }
[[ "$mode" == both || "$mode" == light || "$mode" == dark ]] || { echo "Use light, dark or both"; exit 1; }
out="${2:-$HOME/Movies/Account-Rewind-$(date +%Y%m%d-%H%M%S)}"
mkdir -p "$(dirname "$out")"
mkdir "$out"
out="$(cd "$out" && pwd)"
dd="$(mktemp -d "$TMPDIR/AccountRewind.XXXXXXXX")"
device="$(xcrun simctl create "Account Rewind Capture" com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro com.apple.CoreSimulator.SimRuntime.iOS-27-2)"
dispose() {
    xcrun simctl shutdown "$device" >/dev/null 2>&1 || true
    xcrun simctl delete "$device"
}
trap dispose EXIT
xcrun simctl bootstatus "$device" -b > "$dd/boot.log"
xcodebuild -project AccountRewind.xcodeproj -scheme AccountRewind -configuration Debug -destination "platform=iOS Simulator,id=$device" -derivedDataPath "$dd" ONLY_ACTIVE_ARCH=YES build > "$out/build.log"
xcrun swiftc -O -suppress-warnings Presentation/Camera.swift -o "$dd/camera"
for theme in light dark; do
    if [[ "$mode" != both && "$theme" != "$mode" ]]; then continue; fi
    zsh Presentation/Capture.command "$device" design.local.AccountRewind "$dd/Build/Products/Debug-iphonesimulator/AccountRewind.app" "$out/$theme" 24 "$theme"
    "$dd/camera" "$out/$theme" "$out/Account-Rewind-$theme.mp4" "$side" 24 "--$theme"
done
printf 'Recordings saved to %s\n' "$out"
