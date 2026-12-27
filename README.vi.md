<img src="docs/images/logo.png" width="112" alt="Logo Helio Hub: rồng điểm ảnh cuộn thành vòng quanh mặt trời có trái tim">

# Helio Hub

[English](README.md)

App iPhone cho vòng Amazfit Helio Strap. App đọc số liệu sức khỏe mà Zepp ghi vào Apple Health, chấm điểm ngay trên máy, và giao mỗi điểm cho một linh thú điểm ảnh, bạn sống tốt thì nó tiến hóa.

Không tài khoản, không máy chủ, không theo dõi người dùng. Giao diện có tiếng Việt và tiếng Anh, theo ngôn ngữ của iPhone.

<p>
<img src="docs/images/vi/home.jpg" width="24%" alt="Trang Home với phần tóm tắt trong ngày">
<img src="docs/images/vi/scores.jpg" width="24%" alt="Thẻ Recovery và Strain ở chế độ tối">
<img src="docs/images/vi/basketball.jpg" width="24%" alt="Cảnh bóng rổ 3D chiếu lại buổi tập">
<img src="docs/images/vi/calisthenics.jpg" width="24%" alt="Cảnh calisthenics 3D chiếu lại buổi tập">
</p>

*Ảnh chụp dùng dữ liệu mẫu và bộ áo app mặc trong tháng 12.*

## App làm được gì

- **Bốn điểm:** Recovery, Strain, Sleep và Energy. Chạm vào thẻ để xem từng bước tính. Thiếu dữ liệu thì app nói là thiếu, không hiện số 0 giả.
- **Xem lại buổi tập:** mỗi buổi là một cảnh 3D theo môn. Vòng cột là nhịp tim thật của bạn, động tác của vận động viên chỉ để minh họa.
- **Nhịp tim trực tiếp** qua Bluetooth chuẩn khi app đang mở.
- **Đọc thẳng từ vòng (tùy chọn):** giấc ngủ, HRV, nhịp thở và nhiệt độ da, bằng khóa vòng của chính bạn.
- **Xu hướng, nhật ký, kế hoạch ngày,** widget ở màn hình chính và màn hình khóa, và sao lưu ra tệp JSON.

## Cài đặt

Bạn cần máy Mac có Xcode, iPhone chạy iOS 17 trở lên và một tài khoản Apple miễn phí.

1. Clone repo này về.
2. `cp Local.xcconfig.example Local.xcconfig`, rồi điền một bundle ID không trùng ai và Team ID của bạn.
3. Mở `HelioHub.xcodeproj`, chọn iPhone rồi bấm Run. Trên iPhone, bật Chế độ nhà phát triển và tin cậy chứng chỉ của bạn ở Cài đặt > Cài đặt chung > VPN & Quản lý thiết bị.
4. Trong Zepp, bật chia sẻ với Apple Health.

Muốn xem thử trước thì chạy trên máy ảo và chọn Dữ liệu mẫu trong Cài đặt.

### Giới hạn 7 ngày

App ký bằng tài khoản miễn phí sẽ không mở được sau 7 ngày. Để tự gia hạn qua Wi-Fi:

```bash
tools/install.sh
tools/renew.sh --install
```

Từ đó Mac kiểm tra mỗi giờ, và khi còn dưới 3 ngày thì build và cài lại. iPhone phải chung Wi-Fi. Nếu lỡ hết hạn, hãy cài đè lên; xóa app là mất dữ liệu.

Không nên dùng SideStore: các lập trình viên cho biết nó làm mất quyền Apple Health.

## Riêng tư

Dữ liệu nằm trên iPhone của bạn. App chỉ đọc Apple Health, không ghi. Khóa vòng nằm trong Keychain, không bị ghi nhật ký hay xuất ra. Hãy giữ khóa như mật khẩu và đừng bao giờ đăng nó trong issue. Tệp sao lưu là JSON không mã hóa, nên cũng cần giữ kín.

## Giới hạn

- Mới thử với một vòng Helio Strap và một iPhone 12 Pro Max.
- Widget chuyển động nhờ một hiệu ứng nội bộ của WidgetKit, nên bản này chưa đưa lên App Store được. Nếu iOS sau này bỏ hiệu ứng đó thì linh thú đứng yên.
- **Đây không phải thiết bị y tế.** Đừng dùng để chẩn đoán hay điều trị.

## Đóng góp

`tools/test.sh` chạy test trên máy ảo. File dự án được sinh tự động: sửa `project.yml` rồi chạy `xcodegen generate` (`brew install xcodegen`). Cách mọi phần hoạt động nằm ở [docs/DEVELOPMENT.vi.md](docs/DEVELOPMENT.vi.md).

## Giấy phép

[MIT](LICENSE). Phần giao thức của vòng dựa trên công trình của người khác, xem [THIRD_PARTY.md](THIRD_PARTY.md). Phát hành lại thì giữ file đó.

Dự án không liên kết và không được bảo trợ bởi Amazfit, Zepp Health hay Apple.
