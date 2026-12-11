import SwiftUI

/// Cửa sổ Cài đặt: cảnh báo, dán, cập nhật. Cảnh báo tính theo lần bật loop hiện tại.
struct SettingsView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var updater: Updater

    var body: some View {
        Form {
            Section {
                Toggle("Cảnh báo theo số lần dán", isOn: $store.alertPastesOn)
                NumberRow(label: "Cứ mỗi", value: $store.alertPastesEvery, unit: "lần dán thì cảnh báo",
                          range: 1...100_000).disabled(!store.alertPastesOn)

                Toggle("Cảnh báo theo số vòng loop", isOn: $store.alertLoopsOn)
                NumberRow(label: "Cứ mỗi", value: $store.alertLoopsEvery, unit: "vòng (dán hết danh sách) thì cảnh báo",
                          range: 1...10_000).disabled(!store.alertLoopsOn)
                Toggle("Tự tắt loop khi đạt số vòng cảnh báo", isOn: $store.alertLoopsStop)
                    .disabled(!store.alertLoopsOn)

                Toggle("Phát âm thanh khi cảnh báo", isOn: $store.alertSound)
                HStack {
                    Text("Cảnh báo hiện thành bảng nổi phía trên màn hình, tự ẩn sau 4 giây.")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Thử cảnh báo") { store.testAlert() }
                }
            } header: {
                Text("Cảnh báo")
            } footer: {
                Text("Đếm theo lần bật loop hiện tại: mỗi lần bật lại sẽ đếm từ 0. Một vòng = dán đến dòng cuối danh sách.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Khi dán") {
                Toggle("Phát tiếng “tink” mỗi lần dán", isOn: $store.sound)
                HStack {
                    Text("Độ trễ nạp nội dung kế")
                    Slider(value: $store.publishDelay, in: 0.1...1.5, step: 0.05)
                    Text(String(format: "%.2f giây", store.publishDelay)).monospacedDigit().frame(width: 74, alignment: .trailing)
                }
                Text("Tăng lên nếu app đích đôi khi dán nhầm nội dung kế tiếp (app chậm đọc clipboard).")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("Cập nhật") {
                Toggle("Tự kiểm tra cập nhật", isOn: $store.autoCheckUpdates)
                Toggle("Tự cài bản mới (khi loop đang tắt)", isOn: $store.autoInstallUpdates)
                HStack {
                    Text("Phiên bản \(updater.currentVersion)").foregroundStyle(.secondary)
                    Spacer()
                    Button("Kiểm tra ngay") { updater.check() }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct NumberRow: View {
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
