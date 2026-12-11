import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    // Đóng cửa sổ vẫn giữ app chạy (icon trên thanh menu) để Loop tiếp tục hoạt động.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

@main
struct LoopPasteApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var store = Store()
    @StateObject private var updater = Updater()

    var body: some Scene {
        WindowGroup("Loop Paste", id: "main") {
            ContentView().environmentObject(store).environmentObject(updater)
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Kịch bản mới") { store.addScenario() }.keyboardShortcut("n")
            }
            CommandGroup(after: .appInfo) {
                Button("Kiểm tra cập nhật…") { updater.check() }
            }
        }

        MenuBarExtra {
            MenuContent().environmentObject(store).environmentObject(updater)
        } label: {
            Image(systemName: store.enabled ? "doc.on.clipboard.fill" : "doc.on.clipboard")
        }
        .menuBarExtraStyle(.menu)
    }
}
