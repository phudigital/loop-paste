import AppKit
import UniformTypeIdentifiers

/// Thao tác sao lưu / khôi phục có hộp thoại, dùng chung cho cửa sổ chính, Cài đặt và menu.
enum BackupActions {
    static let dateFormat: Date.FormatStyle = .dateTime.day().month().year().hour().minute()

    /// Sao lưu tất cả kịch bản + cài đặt ra một file .json do người dùng chọn.
    static func exportAll(_ store: Store) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = Store.backupFileName
        panel.title = "Sao lưu tất cả kịch bản"
        panel.message = "Lưu toàn bộ \(store.scenarios.count) kịch bản (nội dung, bộ đếm, lịch sử) và cài đặt vào một file."
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try store.writeBackup(to: url)
            info("Đã sao lưu \(store.scenarios.count) kịch bản",
                 "File: \(url.path)\n\nDùng “Khôi phục từ bản sao lưu…” trên máy Mac hoặc Windows để lấy lại.")
        } catch {
            info("Không ghi được file sao lưu", error.localizedDescription, style: .warning)
        }
    }

    /// Chọn file sao lưu rồi khôi phục.
    static func restorePicking(_ store: Store) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.title = "Chọn file sao lưu Loop Paste"
        if FileManager.default.fileExists(atPath: store.backupDir.path) { panel.directoryURL = store.backupDir }
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        restore(store, from: url)
    }

    /// Hỏi cách khôi phục (thêm vào / thay thế) rồi thực hiện.
    static func restore(_ store: Store, from url: URL) {
        let b: BackupInfo
        do { b = try store.inspectBackup(at: url) } catch {
            info("Không mở được bản sao lưu", error.localizedDescription, style: .warning)
            return
        }
        let names = b.names.prefix(8).joined(separator: ", ") + (b.names.count > 8 ? ", …" : "")
        let alert = NSAlert()
        alert.messageText = "Khôi phục \(b.scenarioCount) kịch bản?"
        alert.informativeText = """
        Bản sao lưu lúc \(b.created.formatted(dateFormat)) (\(b.platform)): \(b.scenarioCount) kịch bản, \(b.itemCount) nội dung.
        \(names)

        • Thêm vào: giữ nguyên các kịch bản đang có, thêm các kịch bản trong file (trùng tên thì đánh số).
        • Thay thế tất cả: dùng các kịch bản và cài đặt trong file thay cho dữ liệu hiện tại. Dữ liệu hiện tại được tự sao lưu trước vào thư mục sao lưu.
        """
        alert.addButton(withTitle: "Thêm vào")
        alert.addButton(withTitle: "Thay thế tất cả")
        alert.addButton(withTitle: "Huỷ")
        NSApp.activate(ignoringOtherApps: true)
        let mode: RestoreMode
        switch alert.runModal() {
        case .alertFirstButtonReturn: mode = .merge
        case .alertSecondButtonReturn: mode = .replace
        default: return
        }
        do {
            let n = try store.restoreBackup(from: url, mode: mode)
            info("Đã khôi phục \(n) kịch bản", mode == .merge ? "Các kịch bản đã được thêm vào cuối danh sách bên trái."
                                                              : "Dữ liệu cũ đã được lưu trong thư mục sao lưu.")
        } catch {
            info("Không khôi phục được", error.localizedDescription, style: .warning)
        }
    }

    static func openBackupFolder(_ store: Store) {
        try? FileManager.default.createDirectory(at: store.backupDir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(store.backupDir)
    }

    private static func info(_ title: String, _ text: String, style: NSAlert.Style = .informational) {
        let a = NSAlert()
        a.alertStyle = style
        a.messageText = title
        a.informativeText = text
        a.runModal()
    }
}
