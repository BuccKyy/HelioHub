# Tài liệu cho người sửa mã

App SwiftUI đọc Apple Health (nguồn Zepp / Helio Strap) và chấm điểm ngay trên iPhone. Không có server.

## Cài lên iPhone

Xem README.

Với Apple ID miễn phí, app hết hạn sau 7 ngày. `tools/renew.sh --install` bật lịch tự gia hạn qua Wi-Fi: mỗi giờ kiểm tra, khi còn dưới 3 ngày thì xin hồ sơ mới, build và cài đè. Lịch dùng bản chép mã nguồn của lần `install.sh` gần nhất, ở `~/Library/Application Support/<bundle ID>` (nhật ký: `renew.log`). Tắt: `tools/renew.sh --uninstall`.

## Nhịp tim trực tiếp

Zepp → Thiết bị → Helio Strap → Theo dõi sức khỏe → bật **Heart Rate Broadcast** (bản cũ: Heart Rate Push), app tự nối mỗi khi được mở. App dùng dịch vụ Bluetooth chuẩn `0x180D` và chỉ chạy khi đang mở. Trung bình từng phút được giữ hai ngày để lấp những phút Apple Health chưa có, nên có tính vào Strain và Energy (`Data/Shared.swift`).

## Đọc thẳng từ vòng

App đọc giấc ngủ, HRV (SDNN và RMSSD), nhịp nghỉ, nhịp cao nhất, nhịp thở, nhiệt độ da và nhịp tim từng giây từ Helio Strap qua Bluetooth, không qua Zepp. Vào Cài đặt → Đọc thẳng từ vòng, dán khóa 32 ký tự của vòng rồi bấm **Lưu khóa và kết nối**.

- Khóa nằm trong tài khoản Zepp của bạn. Cách lấy: mở <https://gadgetbridge.org/basics/pairing/huami-xiaomi-server/>. Giữ khóa kín như mật khẩu, và đừng hủy ghép vòng trong Zepp vì khóa sẽ mất hiệu lực.
- Nếu báo không thấy vòng hoặc vòng ngừng trả lời: Cài đặt iPhone → Zepp → tắt Bluetooth, thử lại, xong thì bật lại.
- App luôn báo vòng giữ lại dữ liệu (`03 09`), nên Zepp vẫn đồng bộ được phần đó.
- Zepp và Helio Hub dùng chung một kết nối nên nhận cả câu trả lời của nhau. App bỏ câu trả lời cũ trước mỗi lượt, kiểm tra cỡ và giờ của bản ghi (`StrapCheck`), thử lại tối đa 4 lần. Không tách được loại 58, 61 và 73 vì chúng cùng cỡ.
- Nhịp tim từng giây: vòng giữ loại 87 khoảng 52 giờ. Lâu hơn thì app lấy phần thiếu từ loại 85, tối đa 5 ngày.
- Có khóa rồi thì app tự đọc phần mới mỗi khi được mở (cách nhau ít nhất 10 phút) và ghép với Apple Health.

Giao thức viết theo tài liệu của dự án unstrap, xem `THIRD_PARTY.md`.

## Phòng đo

Bấm **Mở to** ở thẻ nhịp tim hoặc trang chi tiết để mở `Views/LabView.swift`: vẽ từng mẫu gốc, tự xoay ngang, chụm để phóng, kéo để đọc từng điểm. Bảng số bên trên tính trên đúng khoảng đang nhìn. Chạm thẻ Recovery, Strain hoặc Energy để xem bảng tính từng bước.

**Toàn đêm** xếp giai đoạn ngủ, nhịp tim, nhịp thở, SpO₂ và HRV trên một trục giờ; bấm ▶ để chiếu lại cả đêm trong 24 giây.

## Cách tính

- HRV, SpO₂, nhịp thở và nhiệt độ lấy trung bình trong giấc ngủ chính, không theo ngày lịch (`Core/NightVitals.swift`).
- Giấc chính là cụm ngủ dài nhất; các đoạn cách nhau không quá 2 giờ được gộp một cụm.
- Trung bình nhịp tim mỗi giờ tính theo thời gian, vì lúc tập vòng đo dày hơn lúc nghỉ.
- `Core/SignalMetrics.swift` chứa các chỉ số chỉ để đọc (nửa giờ thấp nhất, hồi nhịp sau tập, sai số Recovery), và SRI có góp vào Sleep Score.
- Sleep Score: 65% thời lượng, 35% chất lượng. Chất lượng là trung bình của độ liền giấc (thức 30 phút trở xuống là trọn điểm) và độ đều 7 đêm (SRI 87 trở lên là trọn điểm).
- Recovery dùng RMSSD khi đêm đó và ít nhất 7 trong 14 đêm trước có RMSSD, còn lại dùng SDNN; hai loại không trộn trong một nền.
- Apple Health chỉ có một ô HRV tên SDNN. App so ô đó với SDNN và RMSSD của vòng; đủ 3 đêm khớp RMSSD thì mọi đêm chuyển sang RMSSD (`HealthHRV`). Kết luận hiện ở Cài đặt → Đọc thẳng từ vòng.
- Readiness do vòng tự tính chỉ hiện để so trong trang Recovery, không vào công thức.
- "Đo HRV ngay bây giờ" (`Core/PulseWave.swift`): đọc cảm biến quang 60 giây, lấy điểm giữa sườn lên làm mốc nhịp, loại khoảng lệch quá 20%. Chỉ ra số khi ít nhất 85% khoảng nhịp sạch. Không lưu, chưa so với ECG.
- Thẻ "Lệch khỏi mức quen" (`Core/BodySignals.swift`) so với 28 đêm, bỏ 5 đêm gần nhất, và cần ít nhất 14 đêm.
- Nhịp tim từng giây được gộp thành trung bình từng phút và chỉ lấp phút Apple Health chưa có.
- Strain chỉ xét độ phủ nhịp tim trên phần ngày đã trôi qua.

## Widget

- Màn hình chính: **Tứ linh** (vừa, lớn) và **Một linh thú** (nhỏ). Màn hình khóa: Tứ linh (chữ nhật), Một linh thú (tròn hoặc một dòng).
- App ghi `widget.json` vào App Group `group.<bundle ID>`. Widget tự đọc Apple Health khoảng nửa giờ một lần, do iOS quyết định; máy khóa thì hiện bản đã lưu. Qua ngày mới, số hôm qua bị bỏ.
- Widget không có số trực tiếp và không chạy hoạt ảnh liên tục, đây là giới hạn của iOS. Linh thú đổi chỗ hai phút một lần và nhảy khi được chạm.

## Giao diện

Màu, khung hai nét và câu mở đầu nằm trong `Views/Theme.swift`. Mọi mục dùng `StatCard`; khối đen (`isSlab`) chỉ dành cho một mục trên màn hình. Góc luôn vuông, không bóng, không chuyển màu. Đổi Sáng, Tối hoặc Theo máy trong Cài đặt.

Bốn linh thú (`Views/Beasts.swift`) giữ bốn điểm: Phụng là Recovery, Rồng là Strain, Lân là Energy, Quy là Sleep. Một bộ điểm ảnh vẽ cả bản 2D trên thẻ lẫn bản khối trên sân 3D (`Views/BeastStage.swift`). Sân chạy theo nhịp tim đang hiện. Chỉ nhịp tim qua Bluetooth là trực tiếp; các chỉ số khác tải lại mỗi phút. Ẩn linh thú trong Cài đặt.

### Tiến hóa

Mỗi ngày tốt cộng một điểm cho linh thú giữ chỉ số đó; đủ 3, 10, 21 ngày thì lên dạng và không bị tụt lại. Ba ngày tốt liền nhau thì có hào quang. Ngưỡng nằm trong `Data/Growth.swift`, bốn bộ điểm ảnh trong `Views/BeastForms.swift`. Dữ liệu mẫu nuôi một đàn riêng.

### Chia sẻ, kỷ lục và trận 3D

- `Views/ShareCard.swift` vẽ ảnh 1080 × 1920 ngay trên máy; chỉ gửi đi khi bạn chọn nơi nhận.
- `Core/Records.swift` giữ kỷ lục qua mọi ngày app đã đọc. Có đủ 4 ngày số liệu mới báo phá kỷ lục.
- `Views/Sky.swift` đổi trời và đèn theo giờ; mặt trời mọc 6:00, lặn 18:00 vì app không hỏi vị trí. Strain từ 60 thì sân có tàn lửa.
- `Views/CourtView.swift` chiếu lại buổi tập trong 45 giây. Nhịp tim là thật, cú ném chỉ minh họa.

## Xu hướng, nhật ký, kế hoạch và nhắc nhở

- `Core/History.swift` giữ mỗi ngày một dòng tóm tắt. App đọc bù 90 ngày theo từng đợt 14 ngày, mỗi ngày một lần. Strain của hôm nay không vào trung bình vì ngày chưa trọn.
- Nợ ngủ: cộng phần dưới 7 giờ 30 của 14 đêm, ngủ dài hơn thì trừ bớt, không âm. Cần 7 đêm. Tải tập: Strain trung bình 7 ngày so với 28 ngày.
- `Core/Journal.swift`: tối ngày D so với số đo sáng ngày D + 1. Mỗi bên cần 5 đêm. "Khác rõ" khi chênh lệch từ 3 lần sai số chuẩn trở lên. Ngày chưa ghi không được coi là "không có".
- `Core/DayPlan.swift`: Strain 55–75, 35–55 hoặc 10–30 theo Recovery (mốc 67 và 34), giảm 10 khi nợ ngủ từ 5 giờ hoặc tuần này nặng hơn thường lệ 30%. Đây là quy tắc của app, không phải lời khuyên y tế.
- `App/Reminders.swift`: thông báo hẹn ngay trên máy, mặc định tắt. Hạn của bản cài đọc từ `embedded.mobileprovision`. Nhắc sao lưu vào 20:00 Chủ nhật, bỏ qua nếu đã sao lưu trong 6 ngày trước đó.
- `Data/LocalBackup.swift`: xuất và khôi phục một tệp JSON không mã hóa, gồm cả `strap.json`, không có khóa vòng. Khôi phục thì gộp dữ liệu vòng, số đang có trên máy được ưu tiên.

## Widget chuyển động

- iOS tự quay các lớp vẽ liên tục như kim đồng hồ (`Widgets/Spin.swift`), không cần lịch dày. `Core/Flight.swift` cộng vài vòng quay thành đường bay; `Widgets/Sky.swift` và `Scenery.swift` dùng nó cho linh thú, mây, sóng, tuyết, xe trượt. Bước chân và quay đầu là các dáng vẽ sẵn, lần lượt hiện qua tấm che quay.
- `Spin` dùng hiệu ứng nội bộ `_clockHandRotationEffect` của WidgetKit, tìm lúc chạy. iOS nào bỏ nó thì linh thú đứng yên chứ widget không hỏng. Không đưa được lên App Store.
- Đừng quay lại kiểu xếp mỗi 2 giây một nấc: ngày 25 và 26/12/2026 iOS ghi 8 báo cáo `HelioWidgets.cpu_resource` (16 giây CPU cho một lịch 5 phút), hết lượt làm mới là linh thú đứng. Lịch giờ có 24 mốc cách nhau 20 phút, xin mới mỗi 30 phút, ban đêm 2 giờ.
- `Widgets/Scenery.swift` vẽ môi trường (biển mây, đại dương, đồng cỏ, bãi biển), `Core/Daylight.swift` chọn một trong 6 buổi theo giờ thật (5, 7, 11, 14, 17, 19 giờ). Màu chữ theo buổi chứ không theo chế độ tối của máy. Dãy núi ở chân trời là nhịp tim từng giờ.
- iOS từ chối lịch quá nặng (7 MB còn nhận, 11 MB thì không) và widget sẽ trống; hiện dưới 1 MB. Sửa xong phải quay màn hình rồi xem từng khung, ảnh tĩnh không thấy lỗi.

## Pin

- Cài bằng `tools/install.sh` (bản Release).
- Hình lặp mãi ở trang Home (tuyết, xe trượt, khói, linh thú đi trên thẻ, viền nhịp tim) là lớp Core Animation qua `CoreLoop` và `BeastSprite`, đi theo một đồng hồ chung 30 khung/giây; để Core Animation tự chạy ở 60 thì `backboardd` tốn khoảng 40% CPU. Đừng dùng `TimelineView` hay `repeatForever` của SwiftUI cho chúng: mỗi khung SwiftUI phải duyệt lại cả trang.
- `onVisible` báo khuất cả khi cuộn qua lẫn khi sang tab khác. Sân 3D khuất thì `StageScene.rest` chặn vòng tự vẽ của SceneKit.
- Đọc lại Apple Health mỗi 3 phút khi app đang mở. Rời app mới dựng lại widget.
- Đo lại: `xcrun xctrace record --template 'Activity Monitor'` trên iPhone, so tổng CPU của `HelioHub` ở hai thời điểm. Mốc 26/12/2026 lúc đứng yên ở Home: 92% trước khi sửa.

## Áo Giáng sinh

- `Core/Season.swift` quyết định khi nào mặc (tháng 12, tắt được trong Cài đặt → Giao diện). `Theme` đổi cả bộ màu nền, mực và khung; màu của các chỉ số giữ nguyên vì mang nghĩa.
- `Views/ChristmasArt.swift` là hình vẽ dùng chung với widget (cây, nhà, xe trượt, dải len, tuyết trên khung); `Views/ChristmasScene.swift` là làng tuyết ở Home, tuyết rơi và dây đèn. Mũ của linh thú ở `Beast.hatted`, dùng chung cho bản 2D, 3D và widget.
- Chụp lại mọi trang bằng `tools/ui/UITests/XmasShots.swift`.

## Sửa đổi

- Sửa cấu hình ở `project.yml` rồi chạy `xcodegen generate`; không sửa `.xcodeproj` trực tiếp.
- Đổi công thức ở `Core/Scoring.swift` thì đổi cả `Tests/scoring.py`, chạy `python3 Tests/make_parity_fixture.py` từ gốc repo, rồi chạy test.
- Ảnh nhân vật: thả PNG vào Assets → PlayerAvatar.

## Tab Tập

- Zepp ghi mỗi buổi tập vào Apple Health kèm **nhịp tim từng giây**, calo, và quãng đường với một số môn. Không có đường GPS, số lần nâng hay chỉ số cú ném. Nhiều môn bị ghi với loại "Khác" nên mất tên: nút **Đổi môn** lưu lại lựa chọn (`SportChoice`).
- `Core/TrainingSession.swift`: `SessionStats` (vùng, tải tim, các lần bứt với hai ngưỡng 80% và 75%, bốn chặng, tim hạ sau khi dừng) và `HeartRing` (hình vòng dùng chung cho sa bàn và biểu tượng trong danh sách). Thiếu số thì nil.
- `Views/DioramaScene.swift`: sa bàn SceneKit 30 khung/giây, tháo cảnh khi khuất. Vòng cột là số thật, động tác ở giữa chỉ minh họa môn; nhịp tim càng cao thì động tác càng nhanh. Máy quay tự đổi giữa toàn cảnh và cận cảnh, hoặc chọn bằng hai nút (`SessionPlayer.isClose`, nil là tự động).
- `Core/Moves.swift`: biên đạo từng môn, là hàm thuần theo thời gian `Arena.act(t, effort)`, tay chân tính bằng khớp hai đoạn (`Pose.bend`). `Views/AthleteRig.swift` dựng người khối và đồ thi đấu. `MovesTests` kiểm tra tay tới được dụng cụ, chân không xuyên sàn, không có bước nhảy.
- Thêm môn: thêm một `Arena`, hàm động tác trong `Moves`, và phần dựng sân trong `DioramaScene`.
- `provider.sessions` đọc 90 ngày, nhịp tim chỉ lấy quanh từng buổi.
- Chụp thử: `tools/shots.sh TrainShots/testDetail`.

## Hai ngôn ngữ và biểu tượng

- Chữ trong mã là tiếng Việt và cũng là khóa; bản tiếng Anh nằm ở `Resources/Localizable.xcstrings`, câu xin quyền ở `App/InfoPlist.xcstrings` và `Widgets/InfoPlist.xcstrings`. Máy không dùng tiếng Việt thì hiện tiếng Anh. Nút đổi ngôn ngữ trong Cài đặt mở trang cài đặt app của iOS.
- Thêm chữ mới: `Text("…")` hoặc `String(localized: "…")`, rồi thêm bản tiếng Anh. `tools/test.sh` báo lỗi nếu thiếu; `LanguageTests` kiểm tra chỗ điền số. Câu ghép phải viết trọn câu, đừng ráp từng mảnh vì trật tự từ hai thứ tiếng khác nhau.
- Tên môn được lưu bằng tiếng Việt làm danh tính, chỉ dịch lúc hiện (`WorkoutKind.label`). Ngày giờ dùng `Language.locale`, luôn là giờ 24.
- `tools/shots.sh LangShots` đi hết các màn hình bằng tiếng Anh và ghi nhãn còn sót tiếng Việt.
- Biểu tượng vẽ từ lưới pixel trong `tools/icon.py`, chạy lại file này để xuất bản thường, bản tối và bản một màu.
