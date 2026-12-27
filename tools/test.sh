#!/bin/bash
# Chạy test iOS trên máy ảo. Đổi máy: SIM=<udid> tools/test.sh
cd "$(dirname "$0")/.."; C=~/Library/Caches/HelioHubDev; mkdir -p "$C/ios"
. tools/env.sh; sim
xcodebuild test -project HelioHub.xcodeproj -scheme HelioHub -destination "id=$SIM" -derivedDataPath "$C/ios/sim" CODE_SIGNING_ALLOWED=NO >/tmp/helio-test.log 2>&1
r=$?; grep -E "error:|Executed" /tmp/helio-test.log | sort -u | cut -c1-280 | tail -8; echo "test exit $r"; exit $r
