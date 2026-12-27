#!/bin/bash
# Tự gia hạn chữ ký 7 ngày của tài khoản Apple miễn phí, qua Wi-Fi, không cần cắm cáp.
#   renew.sh --install    bật lịch (mỗi giờ kiểm tra một lần, chỉ làm khi hạn còn dưới 3 ngày)
#   renew.sh --uninstall  tắt lịch
#   renew.sh --force      gia hạn ngay (hoặc tạo file trống `force` cạnh file `expiry`, lịch sẽ làm ở lượt tới)
# Lịch chạy trên bản chép mã nguồn của lần install.sh gần nhất: launchd không được đọc thư mục Desktop,
# và như vậy cũng không đưa mã đang sửa dở lên máy.
. "$(dirname "$0")/env.sh"; signing; device
S=~/Library/"Application Support/$BUNDLE"; LABEL="$BUNDLE.renew"; PLIST=~/Library/LaunchAgents/$LABEL.plist
P=~/Library/Developer/Xcode/UserData/"Provisioning Profiles"
DD=~/Library/Caches/"$BUNDLE.renew"; APP="$DD/Build/Products/Release-iphoneos/HelioHub.app"

field() { security cms -D -i "$1" 2>/dev/null | plutil -extract "$2" raw - 2>/dev/null; }
expiry() { local d; d=$(field "$1" ExpirationDate) && date -juf %Y-%m-%dT%H:%M:%SZ "$d" +%s 2>/dev/null || echo 0; }
say() { echo "$(date '+%d/%m %H:%M') $*"; }
warn() {  # mỗi ngày nhắc nhiều nhất một lần
  say "$1"; [ "$(cat "$S/warned" 2>/dev/null)" = "$(date +%F)" ] && return
  date +%F > "$S/warned"; osascript -e "display notification \"$1\" with title \"Helio Hub\"" >/dev/null 2>&1
}

case "$1" in
--snapshot)  # install.sh gọi sau khi cài xong: $2 là bản .app vừa cài
  mkdir -p "$S"; rsync -a --delete --exclude .DS_Store --exclude .git "$(cd "$(dirname "$0")/.." && pwd)/" "$S/ios/" && expiry "$2/embedded.mobileprovision" > "$S/expiry"; exit ;;
--install)
  [ -d "$S/ios" ] || { echo "Chạy tools/install.sh trước đã."; exit 1; }
  cat > "$PLIST" <<X
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>$LABEL</string>
<key>ProgramArguments</key><array><string>/bin/bash</string><string>$S/ios/tools/renew.sh</string></array>
<key>EnvironmentVariables</key><dict><key>DEVICE</key><string>$D</string></dict>
<key>StartInterval</key><integer>3600</integer>
<key>RunAtLoad</key><true/>
<key>StandardOutPath</key><string>$S/renew.log</string>
<key>StandardErrorPath</key><string>$S/renew.log</string>
</dict></plist>
X
  launchctl bootout "gui/$UID/$LABEL" 2>/dev/null; sleep 1; launchctl bootstrap "gui/$UID" "$PLIST" && echo "đã bật"; exit ;;
--uninstall) launchctl bootout "gui/$UID/$LABEL"; rm -f "$PLIST"; echo "đã tắt"; exit ;;
esac

old=$(cat "$S/expiry" 2>/dev/null || echo 0); left=$(( (old - $(date +%s)) / 3600 ))
[ "$1" = --force ] || [ -e "$S/force" ] || [ $left -lt 72 ] || exit 0
exec 9>"$S/lock"; /usr/bin/lockf -s -t 0 9 || exit 0

if ! xcrun devicectl device info processes --device "$D" --timeout 30 >/dev/null 2>&1; then
  if [ $left -lt 36 ]; then warn "Còn $left giờ là hết hạn. Mở khóa iPhone và để chung Wi-Fi với Mac."; else say "chưa thấy iPhone, còn $left giờ"; fi
  exit 0
fi

# `built` chỉ có khi build trọn vẹn: bản dở dang (Mac tắt giữa chừng) cũng đã mang hồ sơ mới.
if [ ! -e "$S/built" ] || [ "$(expiry "$APP/embedded.mobileprovision")" -le "$old" ]; then
  rm -f "$S/built"
  # Cài lại không thôi thì hạn giữ nguyên: phải cất hồ sơ cũ để Apple cấp hồ sơ mới.
  mkdir -p "$S/old"
  for f in "$P"/*.mobileprovision; do case "$(field "$f" Name)" in *": $BUNDLE"|*": $BUNDLE.Widgets") mv "$f" "$S/old/" ;; esac; done
  # Hai lượt: khi xin hồ sơ cho app và widget, Xcode có thể thay hồ sơ ngay giữa lượt đầu rồi báo thiếu file.
  before=" $(pgrep -x ibtoold | tr '\n' ' ')"
  ok=; for _ in 1 2; do
    rm -rf "$DD/Build/Intermediates.noindex/XCBuildData"  # nhớ đường dẫn hồ sơ cũ
    xcodebuild build -project "$S/ios/HelioHub.xcodeproj" -scheme HelioHub -configuration Release -destination 'generic/platform=iOS' \
      -derivedDataPath "$DD" -allowProvisioningUpdates > "$S/build.log" 2>&1 && { ok=1; break; }
  done
  # ibtoold do lịch mở vẫn sống và được dùng lại, mà nó không có quyền đọc Desktop, làm hỏng các lần build sau.
  for i in $(pgrep -x ibtoold); do case "$before" in *" $i "*) ;; *) kill "$i" ;; esac; done
  if [ -z "$ok" ] || [ "$(expiry "$APP/embedded.mobileprovision")" -le "$old" ]; then
    grep -qa "$BUNDLE" "$P"/*.mobileprovision 2>/dev/null || mv -n "$S/old/"* "$P/" 2>/dev/null
    grep error: "$S/build.log" | head -3; warn "Chưa gia hạn được, còn $left giờ. Mở Xcode, vào Settings, Accounts xem có cần đăng nhập lại không."; exit 1
  fi
  touch "$S/built"
fi
for _ in 1 2 3; do
  if xcrun devicectl device install app --device "$D" "$APP" > "$S/install.log" 2>&1; then
    expiry "$APP/embedded.mobileprovision" > "$S/expiry"; rm -f "$S/force" "$S/warned" "$S/built" "$S/old/"*
    say "đã gia hạn tới $(date -r "$(cat "$S/expiry")" '+%H:%M %d/%m/%Y')"; exit 0
  fi
  sleep 5
done
if [ $left -lt 36 ]; then warn "Còn $left giờ là hết hạn mà chưa cài được. Mở khóa iPhone nhé."; else say "cài hỏng, giờ sau thử lại"; fi
exit 1
