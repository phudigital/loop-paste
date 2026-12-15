# Loop Paste — ghi chú dự án

App macOS (SwiftUI, universal arm64+x86_64, tối thiểu macOS 13) + bản Windows 8+ (C# WinForms, .NET Framework 4.5, thư mục `windows/`): mỗi lần bấm ⌘V/Ctrl+V dán một nội dung khác trong danh sách có sẵn, đếm số lần dán từng dòng. Mỗi nội dung = 1 dòng. Có nhiều kịch bản LOOP (mỗi kịch bản một file JSON), đếm theo từng lần bật, tự cập nhật qua GitHub Releases.

## Cấu trúc
- `Sources/Model.swift` — `Item` (count tổng + sessionCount lần bật này), `Session`, `Scenario`, `PasteMonitor` (CGEventTap listenOnly bắt ⌘V), `Store` (các kịch bản, kịch bản đang chọn, con trỏ, bật/tắt, lưu JSON, chuyển dữ liệu bản 1.0).
- `Sources/Views.swift` — NavigationSplitView: thanh bên kịch bản, chi tiết (header + ô đếm lần bật, banner quyền/cập nhật, danh sách), sheet nhập nhiều dòng, sheet lịch sử, menu thanh menu.
- `Sources/Updater.swift` — kiểm tra `releases/latest` của repo `LPUpdateRepo` (Info.plist), tải `*-macOS.zip`, giải nén bằng ditto, script sh chờ app thoát → thay thế → mở lại. Tự kiểm tra mỗi 6 giờ (timer 1 giờ); tuỳ chọn `autoInstallUpdates` (mặc định bật) tự cài khi loop tắt, đang bật thì chờ `store.$enabled` về false. Windows làm tương tự trong `MainForm` (AutoCheck/TryAutoInstall).
- `Sources/App.swift` — `@main`, WindowGroup + Window "settings" (⌘,) + MenuBarExtra, đóng cửa sổ vẫn chạy.
- `Sources/SettingsView.swift` — cửa sổ Cài đặt chia thẻ Chung / Cảnh báo / Sao lưu / Cập nhật (`SettingsTab`, lưu thẻ ở UserDefaults `settingsTab`; mở đúng thẻ bằng `openSettingsWindow(_:tab:)` trong Views.swift).
- `Sources/BackupActions.swift` — hộp thoại sao lưu/khôi phục (NSSavePanel/NSOpenPanel, NSAlert Thêm vào / Thay thế tất cả). Logic ở `Store`: `writeBackup`, `inspectBackup`, `restoreBackup(mode:)`, `autoBackupIfDue` (mỗi ~20 giờ, giữ 14 bản, thư mục `backups/`; trước khi Thay thế tự ghi `…-truoc-khi-khoi-phuc.json`). File sao lưu `{app:"LoopPaste", format:1, created, platform, settings, scenarios}` dùng chung macOS ↔ Windows (Windows: `Store.WriteBackup/ReadBackup/RestoreBackup/AutoBackupIfDue`).
- Cửa sổ chính: thanh công cụ (Nhập ▾, Xuất / Sao lưu ▾, Trộn, Lịch sử, Cài đặt) + `OptionsBar` (Hết danh sách: Quay lại đầu/Dừng, Tự trộn mỗi vòng, tóm tắt cảnh báo). Windows tương tự: `BuildToolbar`, `BuildOptionsBar`, `ShowSettings(tab)` dạng TabControl. `Sources/AlertHUD.swift` — bảng cảnh báo nổi NSPanel nonactivating, tự ẩn 4 s.
- `build.sh` — build bằng `swiftc` (không cần Xcode), ghép lipo, ghi phiên bản từ `VERSION` vào Info.plist, ký ad-hoc → `Loop Paste.app`.
- `windows/` — `Model.cs` (Store tương đương), `Program.cs` (Main, single-instance, hook WH_KEYBOARD_LL bắt Ctrl+V, Updater: tải `*-Windows.exe` → chạy `--apply-update` chép đè rồi mở lại), `MainForm.cs` (giao diện + khay hệ thống), `build.sh` (dotnet build net45; tải SDK tạm nếu thiếu; sinh `BuildInfo.cs` từ VERSION + LP_REPO) → `windows/dist/LoopPaste.exe`.
- `VERSION` — số phiên bản chung; `release.sh` — build 2 bản rồi `gh release create v<VERSION>`.
- `tools/make_icon.swift` — sinh icon (`swift tools/make_icon.swift <thư-mục-tạm>` rồi `iconutil -c icns`) → `Resources/AppIcon.icns`.
- Dữ liệu người dùng: `~/Library/Application Support/LoopPaste/settings.json` + `scenarios/<UUID>.json` + `backups/` (Windows: `%APPDATA%\LoopPaste\…`, cùng cấu trúc).

## Cơ chế chính
- Bật loop = mở phiên mới (`Session`), `sessionCount` mọi dòng về 0; tắt = đóng phiên (phiên 0 lần dán thì bỏ). Đổi kịch bản khi đang bật → tự tắt.
- Bấm ⌘V → nếu clipboard vẫn đúng nội dung hiện tại thì đếm +1 (count + sessionCount + session.pastes), chuyển con trỏ sang dòng kế, sau 0,25 s (`publishDelay`) nạp nội dung mới vào clipboard.
- Cảnh báo (cài đặt chung trong settings.json): mỗi `alertPastesEvery` lần dán / mỗi `alertLoopsEvery` vòng của phiên hiện tại; một vòng = dán dòng cuối (`Session.loops`); `alertLoopsStop` tự tắt loop (chỉ khi quay vòng). Windows: `Store.Alert` → `AlertPopup` (WS_EX_NOACTIVATE), hộp `ShowSettings()`.
- RANDOM: `Store.shuffle()` trộn danh sách, con trỏ về đầu; `Scenario.shuffleEachLoop` → khi quay vòng thì `reshuffle(avoidingFirst:)` (tránh dán trùng dòng vừa dán). Xuất: `exportText(withCounts:)` (Windows: `ExportText`, UTF-8 có BOM, CRLF). Sao chép toàn bộ: `copyAllToClipboard()` (Windows: `CopyAllToClipboard`) — đang bật loop thì tự tắt trước để không bị coi là clipboard đổi từ ngoài.
- Nếu clipboard bị đổi từ ngoài: không đếm, không ghi đè, hiện cảnh báo; bấm nút tròn ở dòng để nạp lại.
- Bỏ qua ⌘V khi Loop Paste đang là app trước mặt.
- Cần quyền **Giám sát đầu vào** (Input Monitoring); `Store.checkPermission()` thử lại mỗi 2 s.

## Lưu ý khi sửa
- Build: `./build.sh`. Compile với `-swift-version 5`. Chỉ dùng API macOS 13 (`onChange` một tham số).
- Ký ad-hoc kèm designated requirement cố định (`identifier "vn.pdl.looppaste"`) để build lại/cập nhật không mất quyền Giám sát đầu vào. Đừng bỏ `--requirements` trong build.sh.
- Giao diện toàn tiếng Việt.
- Windows: chỉ dùng API có trong .NET Framework 4.5 / C# 7.3 (không ValueTuple, không Array.Empty) để chạy được trên Windows 8.
- Phát hành: tăng `VERSION` → `./release.sh "ghi chú"`; tên file đính kèm phải kết thúc `-macOS.zip` / `-Windows.exe`.
- Không có venv/cache cần giữ; file tạm đặt trong scratchpad và dọn sau khi xong.

- Ảnh chụp README ở `docs/screenshots/` (chụp bằng app giả lập trong scratchpad với dữ liệu mẫu và HOME giả, `CGWindowListCreateImage`).

## Ý tưởng chưa làm
- Kéo-thả sắp xếp dòng trên Windows.
