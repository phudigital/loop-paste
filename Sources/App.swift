import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    // Đóng cửa sổ vẫn giữ app chạy (icon trên thanh menu) để Loop tiếp tục hoạt động.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

@main
struct LoopPasteApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var store: Store
    @StateObject private var updater: Updater

    init() {
        let s = Store()
        _store = StateObject(wrappedValue: s)
        _updater = StateObject(wrappedValue: Updater(store: s))   // tự kiểm tra/tự cài kể cả khi cửa sổ đang đóng
    }

    var body: some Scene {
        WindowGroup("Loop Paste", id: "main") {
            ContentView().environmentObject(store).environmentObject(updater)
        }
        .commands { AppCommands(store: store, updater: updater) }

        Window("Cài đặt Loop Paste", id: "settings") {
            SettingsView().environmentObject(store).environmentObject(updater)
        }
        .windowResizability(.contentSize)

        MenuBarExtra {
            MenuContent().environmentObject(store).environmentObject(updater)
        } label: {
            Image(systemName: store.enabled ? "doc.on.clipboard.fill" : "doc.on.clipboard")
        }
        .menuBarExtraStyle(.menu)
    }
}

struct AppCommands: Commands {
    let store: Store
    let updater: Updater
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Kịch bản mới") { store.addScenario() }.keyboardShortcut("n")
        }
        CommandGroup(replacing: .importExport) {
            Button("Sao chép toàn bộ nội dung") { store.copyAllToClipboard() }
                .keyboardShortcut("c", modifiers: [.command, .shift])
            Divider()
            Button("Sao lưu tất cả kịch bản…") { BackupActions.exportAll(store) }.keyboardShortcut("s", modifiers: [.command, .shift])
            Button("Khôi phục từ bản sao lưu…") { BackupActions.restorePicking(store) }
        }
        CommandGroup(after: .appInfo) {
            Button("Kiểm tra cập nhật…") { updater.check() }
        }
        CommandGroup(replacing: .appSettings) {
            Button("Cài đặt…") { openSettingsWindow(openWindow) }.keyboardShortcut(",")
        }
    }
}
