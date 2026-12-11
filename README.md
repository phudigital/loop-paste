# Loop Paste (macOS + Windows)
Mỗi lần bấm ⌘V (Windows: Ctrl+V) dán một nội dung khác trong danh sách có sẵn; đếm số lần dán từng dòng.

## Tính năng
- **Nhiều kịch bản LOOP**: thanh bên trái liệt kê các kịch bản; mỗi kịch bản có danh sách, con trỏ, tuỳ chọn quay vòng,
  bộ đếm và lịch sử riêng, lưu thành **một file JSON riêng**. Đổi kịch bản khi đang bật sẽ tự tắt loop trước.
- **Đếm theo từng lần bật**: mỗi lần bật loop là một phiên mới — cột/ô “lần bật này” đếm lại từ 0, cột “tổng” vẫn cộng dồn.
  Menu ⋯ → *Lịch sử các lần bật* xem từng phiên (giờ bắt đầu, thời lượng, số lần dán).
- **Cập nhật qua GitHub**: tự kiểm tra mỗi ngày (tắt được trong menu ⋯) hoặc bấm *Kiểm tra cập nhật…*;
  có bản mới thì bấm *Cập nhật & mở lại* — app tự tải, thay thế và mở lại.
- **Bản Windows 8 trở lên**: một file `LoopPaste.exe` (.NET Framework 4.5 có sẵn trong Windows 8+), không cần cài đặt.

## macOS
- Mở: `Loop Paste.app` (lần đầu: chuột phải → Mở; cấp quyền *Giám sát đầu vào*).
- Build: `./build.sh` (swiftc, universal arm64+x86_64). Icon: `swift tools/make_icon.swift <thư-mục-tạm>` rồi `iconutil`.
- Dữ liệu: `~/Library/Application Support/LoopPaste/settings.json` + `scenarios/<id>.json`
  (bản 1.0 dùng `data.json` → tự chuyển thành “Kịch bản 1”, file cũ đổi tên `data.json.bak`).
- Sau khi tự cập nhật, macOS có thể yêu cầu cấp lại quyền *Giám sát đầu vào* (app ký ad-hoc).

## Windows
- Chép `LoopPaste.exe` vào thư mục có quyền ghi (Desktop, Documents…; **không** để trong Program Files để tự cập nhật được), chạy là dùng.
- Đóng cửa sổ → app ẩn xuống khay hệ thống, loop vẫn chạy; chuột phải icon ở khay để thoát / đổi kịch bản.
- Lần đầu Windows SmartScreen có thể cảnh báo (file chưa ký) → *Thêm thông tin* → *Vẫn chạy*.
- Ctrl+V trong cửa sổ chạy quyền Administrator sẽ không được bắt nếu Loop Paste chạy quyền thường.
- Dữ liệu: `%APPDATA%\LoopPaste\settings.json` + `scenarios\<id>.json`.
- Build trên Mac: `./windows/build.sh` → `windows/dist/LoopPaste.exe` (tự tải .NET SDK tạm nếu chưa có, build xong xoá).

## Phát hành bản mới (để app tự cập nhật)
1. Tăng số trong `VERSION` (vd. `2.1.0`).
2. `./release.sh "Ghi chú thay đổi"` → build cả hai bản, tạo release `v2.1.0` trên GitHub với
   `LoopPaste-2.1.0-macOS.zip` và `LoopPaste-2.1.0-Windows.exe`.
- Repo mặc định `phudigital/loop-paste` (đổi bằng biến `LP_REPO`, và khoá `LPUpdateRepo` trong `Info.plist`). Repo phải public.

Không có venv/cache cần giữ.
