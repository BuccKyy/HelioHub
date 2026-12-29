<p align="center"><img src="docs/images/banner.svg" alt="Helio Hub, app iPhone mã nguồn mở cho vòng Amazfit Helio Strap"></p>

<p align="center">
<a href="https://github.com/BuccKyy/HelioHub/actions/workflows/test.yml"><img src="https://github.com/BuccKyy/HelioHub/actions/workflows/test.yml/badge.svg" alt="Trạng thái test"></a>
<img src="https://img.shields.io/badge/iOS-17%2B-14110E" alt="iOS 17 trở lên">
<img src="https://img.shields.io/badge/license-MIT-3C8FD6" alt="Giấy phép MIT">
<a href="https://ko-fi.com/bucckyy"><img src="https://img.shields.io/badge/Ko--fi-M%E1%BB%9Di%20m%E1%BB%99t%20ly%20c%C3%A0%20ph%C3%AA-FF5E5B?logo=ko-fi&logoColor=white" alt="Ủng hộ trên Ko-fi"></a>
</p>

<p align="center"><a href="README.md">English</a> · Tiếng Việt · <a href="https://bucckyy.github.io/HelioHub/">Công cụ web miễn phí</a></p>

**App sức khỏe nào cũng cho bạn biểu đồ. App này cho bạn một con rồng.**

Bạn đang đeo [Amazfit Helio Strap](https://us.amazfit.com/products/helio-strap)? Xem độ hồi phục, mức vận động, năng lượng và giấc ngủ ngay trên iPhone. Không thuê bao, không tài khoản Helio Hub, không máy chủ.

<p align="center">
<img src="docs/images/home.jpg" width="19%" alt="Trang chính: Recovery 82 trên 100 kèm một câu tóm tắt">
<img src="docs/images/sleep.jpg" width="19%" alt="Thẻ năng lượng và giấc ngủ với biểu đồ giai đoạn ngủ">
<img src="docs/images/heart.jpg" width="19%" alt="Nhịp tim trực tiếp, linh thú chạy quanh trái tim 3D">
<img src="docs/images/workout.jpg" width="19%" alt="Buổi bóng rổ với nhịp tim, vùng tập và calo">
<img src="docs/images/trends.jpg" width="19%" alt="Xu hướng: HRV so với trung bình 28 ngày của bạn">
</p>

<p align="center"><sub>Dữ liệu mẫu. App có cả tiếng Việt.</sub></p>

## Đặt cạnh WHOOP 5.0

| | Helio Strap + Helio Hub | WHOOP 5.0 |
|---|---|---|
| Năm đầu | Vòng [99,99 USD](https://us.amazfit.com/products/helio-strap), app miễn phí | [từ 199 USD](https://www.whoop.com/us/en/membership/) |
| Mỗi năm sau | 0 USD | từ 199 USD |
| Điểm hồi phục, vận động, giấc ngủ | Có | Có |
| App mã nguồn mở, xem được từng bước tính điểm | **Có** | Không |
| App gửi gì lên mạng | Không gửi gì | Dữ liệu đồng bộ lên đám mây của WHOOP |
| Pin, theo nhà sản xuất | Tới 10 ngày | Hơn 14 ngày |
| Điện tim (ECG) | Không | Chỉ có trên WHOOP MG |
| Android | Không | Có |
| Cài đặt | Hiện phải tự build bằng Xcode | App Store |

<sub>Giá niêm yết ở Mỹ, tháng 12/2026. Vòng vẫn đồng bộ qua app Zepp, app này có tài khoản và đám mây riêng. Hai app dùng công thức khác nhau nên không so điểm với nhau được. Dự án không do WHOOP hay Amazfit làm, liên kết hay phê duyệt.</sub>

<p align="center">
  <a href="https://ko-fi.com/bucckyy"><img src="https://storage.ko-fi.com/cdn/kofi3.png?v=3" height="36" alt="Ủng hộ trên Ko-fi"></a><br>
  <sub>Miễn phí &amp; mã nguồn mở — góp một ly cà phê cho mục tiêu <strong>$99/năm Apple Developer Program</strong> (hoặc nhận bộ <a href="https://ko-fi.com/s/2d8475781c"><strong>SwiftUI 3D &amp; WidgetKit Starter Kit $15</strong></a>). Người ủng hộ được <strong>ưu tiên vào bản TestFlight đầu tiên</strong> ngay khi đủ $99.</sub>
</p>

## Xem lại buổi tập bằng cảnh 3D

<p align="center"><img src="docs/images/sports.gif" alt="Tám cảnh 3D chuyển động: bóng rổ, chạy bộ, đạp xe, bơi, cầu lông, boxing, calisthenics và bóng đá"></p>

Tập xong, buổi tập thành một sa bàn 3D theo đúng môn. **Bức tường quanh sân chính là nhịp tim của bạn,** từng cột một, và bạn tua được tới bất kỳ phút nào. Động tác của vận động viên chỉ để minh họa, vì vòng không thấy được cú ném của bạn.

## Bốn linh thú

| | Linh thú | Giữ điểm | Thế nào là ngày tốt |
|:-:|---|---|---|
| <img src="docs/images/phoenix.svg" width="64" alt=""> | **Phụng** | Recovery | Recovery từ 65 |
| <img src="docs/images/dragon.svg" width="64" alt=""> | **Rồng** | Strain | Strain từ 45, hoặc nghỉ khi Recovery thấp |
| <img src="docs/images/qilin.svg" width="64" alt=""> | **Lân** | Energy | Cuối ngày Energy còn từ 25 |
| <img src="docs/images/turtle.svg" width="64" alt=""> | **Quy** | Sleep | Sleep Score từ 75 |

Linh thú lớn lên sau **3, 10 và 21 ngày tốt**. Lỡ một ngày cũng không mất gì, và nghỉ đúng lúc cũng được tính là tiến bộ.

## Cập nhật mới (12/2026)

- **5 tab gọn theo chủ đề:** Hôm nay, Ngủ, Tim, Tập và Nhật ký — tên chỉ số dễ hiểu, gọn 1 chuẩn HRV.
- **Thẻ buổi sáng & vườn cherry:** Mỗi sáng linh thú rủ 1 việc nhỏ; có vườn cherry quanh năm (thêm làng tuyết tháng 12 & không khí Tết) và hào quang theo **3 ngày tốt trong 7 ngày gần nhất** (bỏ 1 ngày cũng không mất chuỗi).
- **Gợi ý thói quen chạy hoàn toàn trên máy:** Chạm ghi nhanh ngay trên Home và hiện cặp thói quen → chỉ số rõ nhất (ngưỡng 3 SE Welch, 100% offline). Xuất CSV nay kèm đủ cả thói quen tự tạo (có escape) và hỏi xác nhận trước khi xóa.
- **Dễ đọc & chuẩn App Store:** Contrast đạt WCAG AA, chữ tương tác & widget ≥11 pt, bổ sung VoiceOver, tách riêng dây đèn Giáng sinh khỏi nội dung, rút gọn cảnh đầu trang để thấy trọn 3 thẻ `Ngủ / Tim / Tập`, nút hành động thẳng khi thiếu quyền/dữ liệu HealthKit, thêm `PrivacyInfo.xcprivacy` và gỡ quyền HealthKit thừa ở widget.

<p align="center">
<img src="docs/images/vi/home.jpg" width="30%" alt="Trang Home mới với vườn cherry, thẻ buổi sáng và trọn vẹn 3 thẻ Ngủ/Tim/Tập">
<img src="docs/images/home-dark.jpg" width="30%" alt="Giao diện tháng 12 nền tối tiếng Anh với dây đèn tách sạch thanh tab">
<img src="docs/images/vi/journal-insight.jpg" width="30%" alt="Ghi nhanh thói quen và thẻ tương quan offline ngay trên Home">
</p>

## Bên trong app

<p align="center">
<img src="docs/images/vi/home.jpg" width="24%" alt="Trang Home với phần tóm tắt trong ngày">
<img src="docs/images/vi/scores.jpg" width="24%" alt="Thẻ Recovery và Strain ở chế độ tối">
<img src="docs/images/vi/basketball.jpg" width="24%" alt="Cảnh bóng rổ 3D chiếu lại buổi tập">
<img src="docs/images/vi/calisthenics.jpg" width="24%" alt="Cảnh calisthenics 3D chiếu lại buổi tập">
</p>

- **Một câu trước khi tới biểu đồ:** mỗi ngày mở đầu bằng lời tóm tắt dễ hiểu.
- **Nhịp tim trực tiếp** qua Bluetooth chuẩn, linh thú chạy theo nhịp tim của bạn.
- **Đọc thẳng từ vòng (thử nghiệm, tùy chọn):** giấc ngủ, HRV, nhịp thở và nhiệt độ da, bằng [khóa vòng của chính bạn](https://gadgetbridge.org/basics/pairing/huami-xiaomi-server/). Phần này mới chạy với vòng giả lập, chưa kiểm chứng trên vòng thật. Nguồn dữ liệu chính vẫn là Apple Health.
- **Phòng đo:** xoay ngang máy để soi từng mẫu số liệu gốc.
- **Xu hướng, nhật ký, giờ lên giường, kỷ lục, thẻ chia sẻ** và sao lưu ra tệp JSON.
- **Tiếng Việt và tiếng Anh,** nền sáng và tối.

<sub>Ảnh chụp dùng dữ liệu mẫu và bộ áo app mặc trong tháng 12.</sub>

### Widget biết bay nhảy

<p align="center"><img src="docs/images/widget.gif" width="620" alt="Widget động: linh thú đội mũ Noel bay nhảy trên bãi biển lúc hoàng hôn"></p>

Linh thú đi lại tự do trên màn hình chính, bầu trời đổi theo giờ trong ngày. Tháng 12 thì con nào cũng có mũ.

## Cách tính công khai

Chạm vào điểm nào cũng xem được từng bước. Thiếu dữ liệu thì app ghi **Chưa có**, không bao giờ hiện số 0 giả.

| Điểm | Cách tính | Dựa trên |
|---|---|---|
| **Recovery** | 50% HRV, 30% nhịp nghỉ, 20% giấc ngủ, so với mức nền *của chính bạn*. 70 là mức thường | Plews 2013, Munoz 2015 |
| **Strain** | Số phút ở 5 vùng nhịp tim × 1 đến 5, rồi `100 × (1 − e^(−tải / 250))` | Edwards 1993, Tanaka 2001 |
| **Sleep** | 65% thời lượng, 35% chất lượng: thời gian thức và độ đều SRI | Phillips 2017, Windred 2024 |
| **Energy** | Bắt đầu bằng Recovery, giảm dần theo thời gian thức, nhịp tim và buổi tập | Mô hình riêng của app |

Các bài báo ủng hộ việc chọn chỉ số. **Trọng số là lựa chọn của app, chưa được kiểm chứng lâm sàng.** Đừng so điểm này với điểm của app khác.

## Đã thử tới đâu

| Phần | Tình trạng |
|---|---|
| Giấc ngủ, nhịp tim, buổi tập qua Apple Health | Chạy trên một chiếc iPhone với vòng Helio Strap thật |
| Nhịp tim trực tiếp qua Bluetooth | Dùng dịch vụ nhịp tim chuẩn. Chưa có lần thử nào với vòng thật được ghi lại |
| Đọc thẳng từ vòng | Mới thử với vòng giả lập |
| Trọng số của các điểm | App tự chọn, chưa được kiểm chứng lâm sàng |
| Nhịp tim trực tiếp từ [LOOPØ](https://github.com/Het-Bhavsar/loop0), vòng mở đang phát triển | Viết theo mã firmware của họ. Chưa có chiếc vòng nào để thử |

## Chạy thử trong năm phút

Chỉ cần máy Mac có Xcode, chưa cần vòng hay iPhone:

```bash
git clone https://github.com/BuccKyy/HelioHub.git
open HelioHub/HelioHub.xcodeproj
```

Chọn một iPhone ảo, bấm Run, rồi chọn **Dữ liệu mẫu** trong Cài đặt.

<details>
<summary><b>Cài lên iPhone bằng tài khoản Apple miễn phí</b></summary>

1. `cp Local.xcconfig.example Local.xcconfig`, rồi điền một bundle ID không trùng ai và Team ID của bạn.
2. Mở `HelioHub.xcodeproj`, chọn iPhone rồi bấm Run.
3. Trên iPhone, bật Chế độ nhà phát triển và tin cậy chứng chỉ ở Cài đặt > Cài đặt chung > VPN & Quản lý thiết bị.
4. Trong Zepp, bật chia sẻ với Apple Health.

**Giới hạn 7 ngày.** App ký bằng tài khoản miễn phí sẽ không mở được sau 7 ngày. Để Mac tự gia hạn qua Wi-Fi:

```bash
tools/install.sh
tools/renew.sh --install
```

Mac kiểm tra mỗi giờ và cài lại khi còn dưới 3 ngày. Nếu lỡ hết hạn, hãy cài đè lên; xóa app là mất dữ liệu.

</details>

> **Muốn cài 1 chạm qua TestFlight / App Store thay vì gia hạn Xcode mỗi 7 ngày?** Góp một ly cà phê cho mục tiêu **$99/năm Apple Developer Program**:
>
> <a href="https://ko-fi.com/bucckyy"><img src="https://storage.ko-fi.com/cdn/kofi3.png?v=3" height="36" alt="Ủng hộ trên Ko-fi"></a>

## Riêng tư

- Dữ liệu nằm trên iPhone của bạn, và app chỉ đọc Apple Health.
- Khóa vòng nằm trong Keychain, không bị ghi nhật ký hay xuất ra. **Giữ nó như mật khẩu, đừng bao giờ đăng trong issue.**
- Tệp sao lưu là JSON không mã hóa, nên cũng cần giữ kín.

## Cần biết

- Mới thử với một vòng Helio Strap và một iPhone 12 Pro Max. Rất mong nhận phản hồi từ máy khác.
- Widget chuyển động nhờ một hiệu ứng nội bộ của WidgetKit, nên bản này chưa đưa lên App Store được.
- **Đây không phải thiết bị y tế.** Đừng dùng để chẩn đoán hay điều trị.

## Góp một tay

- **Chạy thử** trên máy khác rồi [kể lại](https://github.com/BuccKyy/HelioHub/issues), nhớ bỏ số đo sức khỏe và khóa vòng ra.
- **Thêm môn của bạn** trong [`Core/Moves.swift`](Core/Moves.swift).
- **Thêm ngôn ngữ** trong `Resources/Localizable.xcstrings`.
- **Phản biện cách tính,** kèm bài báo càng tốt.

Chạy `tools/test.sh` trước khi gửi pull request. File dự án được sinh tự động: sửa `project.yml` rồi chạy `xcodegen generate`. Cách mọi phần hoạt động nằm ở [docs/DEVELOPMENT.vi.md](docs/DEVELOPMENT.vi.md).

## Cảm ơn

Phần giao thức của vòng dựa trên [unstrap](https://github.com/sayed0am/unstrap) và [helio-strap-protocol](https://github.com/aamikus/helio-strap-protocol), xem [THIRD_PARTY.md](THIRD_PARTY.md).

## Ủng hộ

Helio Hub miễn phí, mã nguồn mở và không thu phí định kỳ. Hiện tại người dùng cần tự build qua Xcode mỗi 7 ngày vì dự án chưa có tài khoản Apple Developer trả phí.

Nếu bạn muốn giúp đưa Helio Hub lên **TestFlight và App Store** (mục tiêu **$99/năm Apple Developer Program**):

<a href="https://ko-fi.com/bucckyy"><img src="https://storage.ko-fi.com/cdn/kofi3.png?v=3" height="36" alt="Ủng hộ trên Ko-fi"></a>

Giấy phép [MIT](LICENSE). Dự án không thuộc và không được Amazfit, Zepp Health hay Apple bảo trợ.

Nếu con rồng làm bạn mỉm cười, một ⭐ sẽ giúp người đeo vòng khác tìm thấy nó.
