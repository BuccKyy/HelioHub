# Dùng chung cho các script. Chọn máy bằng SIM=<udid> hoặc DEVICE=<id>; không ghi thì lấy iPhone đầu tiên tìm thấy.
sim() {
  SIM="${SIM:-$(xcrun simctl list devices available | sed -nE 's/^ +iPhone.*\(([0-9A-F-]{36})\).*/\1/p' | tail -1)}"
  [ -n "$SIM" ] || { echo "Chưa có iPhone ảo nào. Cài iOS Simulator trong Xcode, Settings, Components."; exit 1; }
}
device() {
  D="${DEVICE:-$(xcrun devicectl list devices 2>/dev/null | grep iPhone | grep -oE '[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}' | head -1)}"
  [ -n "$D" ] || { echo "Không thấy iPhone. Cắm cáp, mở khóa và chọn Tin cậy."; exit 1; }
}
signing() {
  local f; f="$(dirname "${BASH_SOURCE[0]}")/../Local.xcconfig"
  BUNDLE=$(sed -nE 's/^APP_BUNDLE_ID *= *([A-Za-z0-9.-]+).*/\1/p' "$f" 2>/dev/null)
  [ -n "$BUNDLE" ] || { echo "Chưa có Local.xcconfig. Chép từ Local.xcconfig.example rồi điền hai dòng."; exit 1; }
}
