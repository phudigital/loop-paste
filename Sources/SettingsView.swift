import SwiftUI
import AppKit

/// Thẻ đang mở trong cửa sổ Cài đặt (để nút ở cửa sổ chính mở thẳng đúng thẻ).
enum SettingsTab: String {
    case general, alerts, backup, updates
    static let storageKey = "settingsTab"
}

/// Cửa sổ Cài đặt chia thẻ: Chung · Cảnh báo · Sao lưu · Cập nhật.
struct SettingsView: View {
    @AppStorage(SettingsTab.storageKey) private var tab = SettingsTab.general.rawValue

    var body: some View {
        TabView(selection: $tab) {
            GeneralSettings()
                .tabItem { Label("Chung", systemImage: "gearshape") }.tag(SettingsTab.general.rawValue)
            AlertSettings()
                .tabItem { Label("Cảnh báo", systemImage: "bell") }.tag(SettingsTab.alerts.rawValue)
            BackupSettings()
                .tabItem { Label("Sao lưu", systemImage: "externaldrive") }.tag(SettingsTab.backup.rawValue)
            UpdateSettings()
                .tabItem { Label("Cập nhật", systemImage: "arrow.down.circle") }.tag(SettingsTab.updates.rawValue)
        }
        .frame(width: 560)
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Chung

private struct GeneralSettings: View {
    @EnvironmentObject var store: Store

    var body: some View {
        Form {
            Section {
                Toggle("Phát tiếng “tink” mỗi lần dán", isOn: $store.sound)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Độ trễ nạp nội dung kế")
                        Slider(value: $store.publishDelay, in: 0.1...1.5, step: 0.05)
                        Text(String(format: "%.2f giây", store.publishDelay)).monospacedDigit()
                            .frame(width: 74, alignment: .trailing)
                    }
                    Text("Tăng lên nếu app đích đôi khi dán nhầm nội dung kế tiếp (app đó đọc clipboard chậm).")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } header: { Text("Khi dán") }

            Section {
                if store.active != nil {
                    Picker("Khi dán hết danh sách", selection: $store.wrap) {
                        Text("Quay lại dòng đầu").tag(true)
                        Text("Dừng lại").tag(false)
                    }
                    Toggle("RANDOM: tự trộn ngẫu nhiên lại sau mỗi vòng", isOn: $store.shuffleEachLoop)
                        .disabled(!store.wrap)
                }
            } header: {
                Text("Kịch bản đang chọn: \(store.active?.name ?? "—")")
            } footer: {
                Text("Mỗi kịch bản có tuỳ chọn riêng. Có thể chỉnh nhanh ngay trên thanh tuỳ chọn ở cửa sổ chính.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Cảnh báo

private struct AlertSettings: View {
    @EnvironmentObject var store: Store

    var body: some View {
        Form {
            Section {
                Toggle("Cảnh báo theo số lần dán", isOn: $store.alertPastesOn)
                NumberRow(label: "Cứ mỗi", value: $store.alertPastesEvery, unit: "lần dán thì cảnh báo",
                          range: 1...100_000).disabled(!store.alertPastesOn)
            } header: { Text("Theo số lần dán") }

            Section {
                Toggle("Cảnh báo theo số vòng loop", isOn: $store.alertLoopsOn)
                NumberRow(label: "Cứ mỗi", value: $store.alertLoopsEvery, unit: "vòng (dán hết danh sách) thì cảnh báo",
                          range: 1...10_000).disabled(!store.alertLoopsOn)
                Toggle("Tự tắt loop khi đạt số vòng cảnh báo", isOn: $store.alertLoopsStop)
                    .disabled(!store.alertLoopsOn)
            } header: { Text("Theo số vòng") }

            Section {
                Toggle("Phát âm thanh khi cảnh báo", isOn: $store.alertSound)
                HStack {
                    Text("Bảng cảnh báo nổi phía trên màn hình, tự ẩn sau 4 giây.")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Thử cảnh báo") { store.testAlert() }
                }
            } footer: {
                Text("Đếm theo lần bật loop hiện tại: mỗi lần bật lại sẽ đếm từ 0. Một vòng = dán đến dòng cuối danh sách.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Sao lưu

private struct BackupSettings: View {
    @EnvironmentObject var store: Store
    @State private var recent: [URL] = []

    var body: some View {
        Form {
            Section {
                HStack(spacing: 10) {
                    Button { BackupActions.exportAll(store); reload() } label: {
                        Label("Sao lưu tất cả kịch bản…", systemImage: "square.and.arrow.up")
                    }
                    Button { BackupActions.restorePicking(store); reload() } label: {
                        Label("Khôi phục từ file…", systemImage: "square.and.arrow.down")
                    }
                }
                Text("Một file .json chứa \(store.scenarios.count) kịch bản (nội dung, bộ đếm, lịch sử các lần bật) và cài đặt cảnh báo. Mở được trên cả macOS và Windows — dùng để chuyển máy hoặc cất giữ.")
                    .font(.caption).foregroundStyle(.secondary)
            } header: { Text("Sao lưu thủ công") }

            Section {
                Toggle("Tự sao lưu mỗi ngày (giữ 14 bản gần nhất)", isOn: $store.autoBackup)
                HStack {
                    Text(store.lastAutoBackup.map { "Lần gần nhất: \($0.formatted(BackupActions.dateFormat))" }
                         ?? "Chưa có bản tự sao lưu nào.")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Sao lưu ngay") { store.autoBackupIfDue(force: true); reload() }
                    Button("Mở thư mục") { BackupActions.openBackupFolder(store) }
                }
                if !recent.isEmpty {
                    ForEach(recent.prefix(5), id: \.self) { url in
                        HStack {
                            Image(systemName: "doc.text").foregroundStyle(.secondary)
                            Text(url.deletingPathExtension().lastPathComponent).font(.callout.monospaced())
                            Spacer()
                            Button("Khôi phục…") { BackupActions.restore(store, from: url); reload() }
                        }
                    }
                }
            } header: { Text("Tự động") }
        }
        .formStyle(.grouped)
        .onAppear(perform: reload)
    }

    private func reload() { recent = store.autoBackups }
}

// MARK: - Cập nhật

private struct UpdateSettings: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var updater: Updater

    var body: some View {
        Form {
            Section {
                Toggle("Tự kiểm tra cập nhật (6 giờ một lần)", isOn: $store.autoCheckUpdates)
                Toggle("Tự tải và cài bản mới (khi loop đang tắt)", isOn: $store.autoInstallUpdates)
                HStack {
                    Text("Phiên bản đang dùng: \(updater.currentVersion)").foregroundStyle(.secondary)
                    Spacer()
                    Button("Trang phát hành") { updater.openReleasePage() }
                    Button("Kiểm tra ngay") { updater.check() }
                }
            } footer: {
                Text("Khi có bản mới, app tự tải từ GitHub, thay thế và mở lại — dữ liệu kịch bản được giữ nguyên.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

struct NumberRow: View {
    let label: String
    @Binding var value: Int
    let unit: String
    let range: ClosedRange<Int>

    var body: some View {
        HStack(spacing: 8) {
            Text(label)
            TextField("", value: Binding(get: { value }, set: { value = min(range.upperBound, max(range.lowerBound, $0)) }),
                      format: .number)
                .textFieldStyle(.roundedBorder).frame(width: 80).multilineTextAlignment(.trailing)
            Stepper("", value: $value, in: range).labelsHidden()
            Text(unit).foregroundStyle(.secondary)
            Spacer()
        }
    }
}
