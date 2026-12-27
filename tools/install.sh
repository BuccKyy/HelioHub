#!/bin/bash
# Build có ký, bản Release (bản Debug vẽ chậm hơn nhiều nên tốn pin), cài đè và mở app trên iPhone thật. Giữ nguyên dữ liệu trong app.
cd "$(dirname "$0")/.."; C=~/Library/Caches/HelioHubDev; mkdir -p "$C/ios"
. tools/env.sh; device; signing
APP="$C/ios/signed/Build/Products/Release-iphoneos/HelioHub.app"
rm -rf "$C/ios/signed/Build/Intermediates.noindex/XCBuildData"  # nhớ đường dẫn hồ sơ ký cũ, mà renew.sh thì thay hồ sơ
xcodebuild build -project HelioHub.xcodeproj -scheme HelioHub -configuration Release -destination 'generic/platform=iOS' -derivedDataPath "$C/ios/signed" -allowProvisioningUpdates >/tmp/helio-signed.log 2>&1 \
  || { grep error: /tmp/helio-signed.log | head; echo "build hỏng"; exit 1; }
ok=; for _ in 1 2 3; do xcrun devicectl device install app --device "$D" "$APP" >/tmp/helio-install.log 2>&1 && { ok=1; break; }; sleep 4; done
[ -n "$ok" ] || { tail -5 /tmp/helio-install.log; echo "cài hỏng"; exit 1; }
bash tools/renew.sh --snapshot "$APP"  # mã nguồn cho lịch tự gia hạn
xcrun devicectl device process launch --terminate-existing --device "$D" "$BUNDLE" 2>&1 | tail -1
sleep 12; echo "đang chạy: $(xcrun devicectl device info processes --device "$D" 2>/dev/null | grep -c 'HelioHub.app/HelioHub')"
security cms -D -i "$APP/embedded.mobileprovision" 2>/dev/null | grep -A1 ExpirationDate | tail -1
