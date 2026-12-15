# Loop Paste — tự động dán luân phiên nhiều nội dung bằng ⌘V / Ctrl+V (macOS + Windows)

**Loop Paste** là ứng dụng miễn phí cho **macOS** và **Windows**. Mỗi lần bạn bấm **⌘V** (Windows: **Ctrl+V**), app dán **một nội dung khác** trong danh sách có sẵn, lần lượt hoặc **ngẫu nhiên (RANDOM)**, và đếm số lần dán của từng dòng.
Dùng khi cần **dán nhiều câu luân phiên** mà không phải copy lại từng câu: trả lời **bình luận Fanpage**, nhắn tin chăm sóc khách hàng, gửi **mã giảm giá**, điền **hashtag TikTok**, nhập dữ liệu hàng loạt…

Phát triển bởi **[PDL Digital — pdl.vn](https://pdl.vn)**. Mã nguồn mở, cập nhật tự động qua GitHub.

[![Tải bản mới nhất](https://img.shields.io/github/v/release/phudigital/loop-paste?label=T%E1%BA%A3i%20b%E1%BA%A3n%20m%E1%BB%9Bi%20nh%E1%BA%A5t)](https://github.com/phudigital/loop-paste/releases/latest)
![macOS 13+](https://img.shields.io/badge/macOS-13%2B-black) ![Windows 8+](https://img.shields.io/badge/Windows-8%2B-0078d4)

![Loop Paste trên macOS: danh sách nội dung dán luân phiên, bộ đếm lần dán, thanh tuỳ chọn](docs/screenshots/macos-main.png)

## Tải về
Vào trang **[Releases mới nhất](https://github.com/phudigital/loop-paste/releases/latest)**:
- **macOS 13 trở lên** (Apple Silicon và Intel): tải `LoopPaste-<phiên bản>-macOS.zip`, giải nén, kéo *Loop Paste* vào thư mục **Ứng dụng**.
- **Windows 8 / 10 / 11**: tải `LoopPaste-<phiên bản>-Windows.exe`, chép vào Desktop hoặc Documents rồi chạy. Không cần cài đặt.

Sau lần cài đầu, app **tự tải và cài bản mới** (chỉ khi loop đang tắt), dữ liệu của bạn được giữ nguyên.

## Cách dùng
1. Tạo một **kịch bản LOOP** rồi thêm nội dung, mỗi dòng một câu. Có thể dán cả khối nhiều dòng hoặc nhập từ file `.txt`.
2. Bật **Loop**: nội dung đang chọn được nạp vào clipboard.
3. Sang app bất kỳ (trình duyệt, Facebook, Zalo, Messenger, Excel…) và bấm ⌘V / Ctrl+V. Mỗi lần dán xong, app tự nạp câu kế tiếp.
4. Hết danh sách thì **quay lại đầu** hoặc **dừng**. Bật *Tự trộn mỗi vòng* để mỗi vòng có thứ tự ngẫu nhiên mới.

## Tính năng
- **Nhiều kịch bản**: mỗi kịch bản có danh sách, con trỏ, bộ đếm và lịch sử riêng. Đổi qua lại ở thanh bên.
- **Đếm số lần dán**: đếm riêng cho lần bật hiện tại (về 0 mỗi lần bật) và tổng cộng dồn. Có lịch sử từng lần bật (giờ, thời lượng, số lần dán).
- **RANDOM**: trộn ngẫu nhiên thứ tự, hoặc tự trộn lại sau mỗi vòng mà không lặp lại câu vừa dán.
- **Cảnh báo**: cứ mỗi N lần dán hoặc N vòng thì hiện bảng nhắc nổi (không cướp focus app đang dán), có âm thanh. Có thể tự tắt loop khi đủ số vòng, tiện để giới hạn số bình luận mỗi đợt.
- **Sao lưu và khôi phục toàn bộ**: xuất tất cả kịch bản, bộ đếm, lịch sử và cài đặt ra **một file `.json`**. File mở được trên cả macOS và Windows, nên dùng để chuyển máy luôn được.
  - App **tự sao lưu mỗi ngày** và giữ 14 bản gần nhất.
  - Khôi phục theo hai cách: *Thêm vào* (giữ dữ liệu hiện có) hoặc *Thay thế tất cả* (dữ liệu cũ được tự sao lưu trước khi thay).
- **Sao chép toàn bộ nội dung** vào clipboard, mỗi nội dung một dòng (macOS: ⇧⌘C), để dán sang Excel, Google Sheets, Zalo…
- **Xuất `.txt`**: chỉ danh sách (nhập lại được) hoặc kèm bộ đếm.
- **An toàn với clipboard**: nếu bạn tự copy thứ khác, app không ghi đè, không đếm nhầm mà báo để bạn nạp lại. App bỏ qua ⌘V khi chính nó đang ở trước mặt.
- **Giao diện tiếng Việt**: thanh công cụ Nhập / Xuất–Sao lưu / Trộn / Lịch sử, thanh tuỳ chọn nhanh ngay trên cửa sổ chính, cửa sổ Cài đặt chia thẻ *Chung · Cảnh báo · Sao lưu · Cập nhật*.

| Cài đặt cảnh báo | Sao lưu & khôi phục |
|---|---|
| ![Cài đặt cảnh báo theo số lần dán và số vòng loop](docs/screenshots/macos-settings-alerts.png) | ![Sao lưu toàn bộ kịch bản, tự sao lưu mỗi ngày](docs/screenshots/macos-settings-backup.png) |

| Cài đặt chung | Bảng cảnh báo nổi |
|---|---|
| ![Cài đặt chung: tiếng dán, độ trễ nạp clipboard, tuỳ chọn kịch bản](docs/screenshots/macos-settings-general.png) | ![Bảng cảnh báo hiện khi đủ số lần dán](docs/screenshots/macos-alert.png) |

## Câu hỏi thường gặp
**macOS bắt cấp quyền gì?** Quyền *Giám sát đầu vào* (Cài đặt hệ thống → Quyền riêng tư & Bảo mật). App chỉ nghe tổ hợp ⌘V để biết lúc bạn dán, không ghi lại phím gõ. Lần mở đầu nếu macOS chặn thì chuột phải vào app → *Mở*.

**Windows SmartScreen cảnh báo?** File chưa ký số nên lần đầu có thể bị cảnh báo. Bấm *Thêm thông tin* → *Vẫn chạy*. Đừng đặt file trong *Program Files* để app tự cập nhật được.

**Dữ liệu lưu ở đâu, có gửi lên mạng không?** Mọi thứ lưu trên máy: macOS ở `~/Library/Application Support/LoopPaste/`, Windows ở `%APPDATA%\LoopPaste\`. App chỉ kết nối GitHub để kiểm tra bản mới.

**Chuyển dữ liệu sang máy khác?** Bấm *Xuất / Sao lưu → Sao lưu tất cả kịch bản…*, sang máy mới chọn *Nhập → Khôi phục từ bản sao lưu…*. Mac ↔ Windows đều được.

**App đích đôi khi dán nhầm câu kế tiếp?** Tăng *Độ trễ nạp nội dung kế* trong Cài đặt → Chung (mặc định 0,25 giây).

## Dành cho nhà phát triển
- **macOS**: SwiftUI, build bằng `./build.sh` (swiftc, không cần Xcode; universal arm64 + x86_64; ký ad-hoc với danh tính cố định để giữ quyền khi cập nhật).
- **Windows**: C# WinForms, .NET Framework 4.5. Build trên Mac bằng `./windows/build.sh` → `windows/dist/LoopPaste.exe` (tự tải .NET SDK tạm nếu chưa có).
- **Phát hành**: tăng `VERSION` → `./release.sh "ghi chú"` để build cả hai bản và tạo GitHub Release. App tự cập nhật từ release mới nhất của repo trong `LPUpdateRepo` (Info.plist) / `LP_REPO`.
- Dữ liệu: `settings.json` + `scenarios/<id>.json` + `backups/`, cùng định dạng trên hai hệ điều hành.

---
© [PDL Digital](https://pdl.vn): giải pháp số, công cụ tự động hoá và marketing cho doanh nghiệp. Xem thêm tại **[pdl.vn](https://pdl.vn)**.
