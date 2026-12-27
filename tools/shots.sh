#!/bin/bash
# Chụp màn hình bằng UI test trên một BẢN SAO trong thư mục cache, với nhịp tim trực tiếp giả.
# Dùng: tools/shots.sh SriShots   -> ảnh ở ~/Library/Caches/HelioHubDev/ui/shots
# KHÔNG chép ngược LiveHeartMonitor.fake.swift vào Data.
cd "$(dirname "$0")/.."; C=~/Library/Caches/HelioHubDev; mkdir -p "$C/ui/shots" "$C/ios"
. tools/env.sh; sim
rsync -a --delete App Core Data Models ViewModels Views Widgets Resources Tests "$C/ui/"
rsync -a --delete tools/ui/UITests "$C/ui/"
cp Signing.xcconfig "$C/ui/"; cp Local.xcconfig "$C/ui/" 2>/dev/null; cp tools/ui/project.yml "$C/ui/project.yml"; cp tools/ui/LiveHeartMonitor.fake.swift "$C/ui/Data/LiveHeartMonitor.swift"
cd "$C/ui" && xcodegen generate -q
xcodebuild test -scheme HelioHub -destination "id=$SIM" -derivedDataPath "$C/ios/dev" -only-testing:"UITests/${1:?tên lớp test}" -allowProvisioningUpdates >/tmp/helio-shots.log 2>&1
r=$?; grep error: /tmp/helio-shots.log | cut -c1-250 | head; ls -t shots | head -5; echo "shots exit $r"; exit $r
