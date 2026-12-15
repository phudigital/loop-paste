import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - Cửa sổ chính

struct ContentView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var updater: Updater

    var body: some View {
        NavigationSplitView {
            ScenarioSidebar()
                .navigationSplitViewColumnWidth(min: 180, ideal: 210, max: 320)
        } detail: {
            ScenarioDetail()
        }
        .frame(minWidth: 780, minHeight: 520)
    }
}

// MARK: - Thanh bên: danh sách kịch bản

struct ScenarioSidebar: View {
    @EnvironmentObject var store: Store
    @State private var renamingID: UUID?
    @State private var renameText = ""
    @State private var confirmDelete: Scenario?

    var body: some View {
        VStack(spacing: 0) {
            List(selection: Binding(get: { store.activeID }, set: { if let id = $0 { store.selectScenario(id) } })) {
                Section("Kịch bản LOOP") {
                    ForEach(store.scenarios) { s in
                        row(s).tag(s.id)
                    }
                    .onMove { store.moveScenarios(from: $0, to: $1) }
                }
            }
            .listStyle(.sidebar)
            Divider()
            HStack(spacing: 6) {
                Button { startRename(store.addScenario()) } label: { Image(systemName: "plus") }
                    .help("Thêm kịch bản mới")
                Button { if let s = store.active { confirmDelete = s } } label: { Image(systemName: "minus") }
                    .help("Xoá kịch bản đang chọn")
                    .disabled(store.scenarios.count <= 1)
                Spacer()
                Menu {
                    if let s = store.active {
                        Button("Đổi tên…") { startRename(s.id) }
                        Button("Nhân bản kịch bản") { store.duplicateScenario(s.id) }
                    }
                } label: { Image(systemName: "ellipsis") }
                    .menuStyle(.borderlessButton).fixedSize()
            }
            .buttonStyle(.borderless)
            .padding(8)
        }
        .alert("Xoá kịch bản “\(confirmDelete?.name ?? "")”?", isPresented: Binding(
            get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } })) {
            Button("Xoá", role: .destructive) { if let s = confirmDelete { store.deleteScenario(s.id) } }
            Button("Huỷ", role: .cancel) {}
        } message: { Text("Toàn bộ nội dung, bộ đếm và lịch sử của kịch bản này sẽ bị xoá, không hoàn tác được.") }
    }

    @ViewBuilder
    private func row(_ s: Scenario) -> some View {
        if renamingID == s.id {
            TextField("Tên kịch bản", text: $renameText, onCommit: commitRename)
                .textFieldStyle(.roundedBorder)
                .onExitCommand { renamingID = nil }
        } else {
            HStack(spacing: 6) {
                Image(systemName: store.enabled && store.activeID == s.id ? "repeat.circle.fill" : "repeat")
                    .foregroundStyle(store.enabled && store.activeID == s.id ? Color.green : Color.secondary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(s.name).lineLimit(1)
                    Text("\(s.items.count) dòng · \(s.totalPastes) lần dán")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            .contextMenu {
                Button("Đổi tên…") { startRename(s.id) }
                Button("Nhân bản kịch bản") { store.duplicateScenario(s.id) }
                Divider()
                Button("Xoá kịch bản…", role: .destructive) { confirmDelete = s }
                    .disabled(store.scenarios.count <= 1)
            }
        }
    }

    private func startRename(_ id: UUID) {
        renameText = store.scenarios.first { $0.id == id }?.name ?? ""
        renamingID = id
    }

    private func commitRename() {
        if let id = renamingID { store.renameScenario(id, to: renameText) }
        renamingID = nil
    }
}

// MARK: - Nội dung kịch bản đang chọn

/// Mở cửa sổ Cài đặt ở đúng thẻ.
func openSettingsWindow(_ openWindow: OpenWindowAction, tab: SettingsTab = .general) {
    UserDefaults.standard.set(tab.rawValue, forKey: SettingsTab.storageKey)
    NSApp.activate(ignoringOtherApps: true)
    openWindow(id: "settings")
}

struct ScenarioDetail: View {
    @Environment(\.openWindow) private var openWindow
    @EnvironmentObject var store: Store
    @EnvironmentObject var updater: Updater
    @State private var newText = ""
    @State private var showImport = false
    @State private var showHistory = false
    @State private var confirmResetCounts = false
    @State private var confirmClear = false
    @State private var confirmShuffle = false

    var body: some View {
        VStack(spacing: 0) {
            HeaderView()
            OptionsBar(openSettings: { openSettingsWindow(openWindow, tab: $0) })
            if !store.hasPermission { PermissionBanner() }
            UpdateBanner()
            Divider()
            if store.items.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "text.badge.plus").font(.system(size: 36)).foregroundStyle(.secondary)
                    Text("Chưa có nội dung nào").font(.headline)
                    Text("Gõ nội dung vào ô bên dưới, hoặc nhập cả danh sách một lần.")
                        .foregroundStyle(.secondary)
                    HStack {
                        Button("Nhập nhiều dòng…") { showImport = true }
                        Button("Nhập từ file .txt…", action: importFile)
                        Button("Khôi phục bản sao lưu…") { BackupActions.restorePicking(store) }
                    }
                    .padding(.top, 4)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    List {
                        ForEach($store.items) { $item in
                            RowView(item: $item, index: (store.index(of: item.id) ?? 0) + 1)
                        }
                        .onMove { store.items.move(fromOffsets: $0, toOffset: $1) }
                        .onDelete { store.delete(at: $0) }
                    }
                    .onChange(of: store.currentID) { id in
                        if let id = id { withAnimation { proxy.scrollTo(id, anchor: .center) } }
                    }
                }
            }
            Divider()
            footer
        }
        .navigationTitle(store.active?.name ?? "Loop Paste")
        .toolbar { toolbarContent }
        .sheet(isPresented: $showImport) { ImportSheet() }
        .sheet(isPresented: $showHistory) { HistorySheet() }
        .alert("Xoá toàn bộ bộ đếm?", isPresented: $confirmResetCounts) {
            Button("Xoá bộ đếm", role: .destructive) { store.resetAllCounts() }
            Button("Huỷ", role: .cancel) {}
        } message: { Text("Số lần dán (lần này và tổng) của mọi nội dung trong kịch bản này về 0, lịch sử các lần bật bị xoá. Danh sách nội dung được giữ nguyên.") }
        .alert("Trộn ngẫu nhiên thứ tự?", isPresented: $confirmShuffle) {
            Button("Trộn") { store.shuffle() }
            Button("Huỷ", role: .cancel) {}
        } message: { Text("Thứ tự \(store.items.count) nội dung của kịch bản này sẽ được xáo ngẫu nhiên (thứ tự cũ không lấy lại được), dán tiếp từ dòng đầu. Bộ đếm được giữ nguyên. Nên xuất file .txt trước nếu muốn giữ thứ tự cũ.") }
        .alert("Xoá toàn bộ danh sách?", isPresented: $confirmClear) {
            Button("Xoá tất cả", role: .destructive) { store.clearAll() }
            Button("Huỷ", role: .cancel) {}
        } message: { Text("Mọi nội dung và bộ đếm của kịch bản này sẽ bị xoá, không hoàn tác được.") }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Menu {
                Button("Nhập nhiều dòng…") { showImport = true }
                Button("Nhập từ file .txt…", action: importFile)
                Divider()
                Button("Khôi phục từ bản sao lưu…") { BackupActions.restorePicking(store) }
            } label: { Label("Nhập", systemImage: "square.and.arrow.down") }
                .help("Nhập nội dung hoặc khôi phục bản sao lưu")

            Menu {
                Button("Sao chép toàn bộ nội dung (mỗi dòng một nội dung)") { store.copyAllToClipboard() }
                    .disabled(store.items.isEmpty)
                Divider()
                Button("Xuất danh sách ra file .txt…") { exportFile(withCounts: false) }.disabled(store.items.isEmpty)
                Button("Xuất kèm bộ đếm ra file .txt…") { exportFile(withCounts: true) }.disabled(store.items.isEmpty)
                Divider()
                Button("Sao lưu tất cả kịch bản…") { BackupActions.exportAll(store) }
            } label: { Label("Xuất / Sao lưu", systemImage: "square.and.arrow.up") }
                .help("Sao chép toàn bộ nội dung, xuất .txt hoặc sao lưu tất cả kịch bản")

            Button { confirmShuffle = true } label: { Label("Trộn", systemImage: "shuffle") }
                .disabled(store.items.count < 2)
                .help("RANDOM: trộn ngẫu nhiên thứ tự các nội dung")

            Button { showHistory = true } label: { Label("Lịch sử", systemImage: "clock.arrow.circlepath") }
                .help("Lịch sử các lần bật loop")

            Button { openSettingsWindow(openWindow) } label: { Label("Cài đặt", systemImage: "gearshape") }
                .help("Cài đặt: dán, cảnh báo, sao lưu, cập nhật (⌘,)")
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            TextField("Thêm nội dung mới (1 dòng), nhấn Enter…", text: $newText)
                .textFieldStyle(.roundedBorder)
                .onSubmit(addNew)
            Button("Thêm", action: addNew).disabled(newText.trimmingCharacters(in: .whitespaces).isEmpty)
            Button { showImport = true } label: { Label("Nhập nhiều dòng", systemImage: "text.badge.plus") }
            Menu {
                Button("Xoá bộ đếm…") { confirmResetCounts = true }
                Button("Xoá toàn bộ danh sách…") { confirmClear = true }
            } label: { Image(systemName: "trash") }
                .menuStyle(.borderlessButton).fixedSize()
                .help("Xoá bộ đếm / xoá danh sách")
        }
        .padding(12)
        .overlay(alignment: .topTrailing) {
            Text("\(store.items.count) nội dung · lần này \(store.sessionPastes) · tổng \(store.totalPastes) lần dán")
                .font(.caption2).foregroundStyle(.secondary)
                .padding(.trailing, 14).offset(y: -16)
        }
    }

    private func addNew() {
        store.add(newText)
        newText = ""
    }

    private func importFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.plainText, .text]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url,
              let text = try? String(contentsOf: url, encoding: .utf8) else { return }
        store.addLines(text, replace: false)
    }

    private func exportFile(withCounts: Bool) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        let base = (store.active?.name ?? "Loop Paste").replacingOccurrences(of: "/", with: "-")
        panel.nameFieldStringValue = base + (withCounts ? " - bo dem" : "") + ".txt"
        panel.title = withCounts ? "Xuất danh sách kèm bộ đếm" : "Xuất danh sách"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try store.exportText(withCounts: withCounts).write(to: url, atomically: true, encoding: .utf8)
        } catch {
            let alert = NSAlert()
            alert.messageText = "Không ghi được file"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }
}

// MARK: - Thanh tuỳ chọn nhanh của kịch bản

/// Các tuỳ chọn hay chỉnh, hiện thẳng trên cửa sổ chính thay vì giấu trong menu.
struct OptionsBar: View {
    @EnvironmentObject var store: Store
    let openSettings: (SettingsTab) -> Void

    var body: some View {
        HStack(spacing: 14) {
            HStack(spacing: 6) {
                Text("Hết danh sách:").foregroundStyle(.secondary).fixedSize()
                Picker("", selection: $store.wrap) {
                    Text("Quay lại đầu").tag(true)
                    Text("Dừng").tag(false)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            Toggle("Tự trộn mỗi vòng", isOn: $store.shuffleEachLoop)
                .toggleStyle(.checkbox)
                .disabled(!store.wrap)
                .help("RANDOM: mỗi khi dán hết một vòng, tự xáo ngẫu nhiên thứ tự cho vòng sau")
            Spacer()
            Button { openSettings(.alerts) } label: {
                Label(alertSummary, systemImage: store.alertPastesOn || store.alertLoopsOn ? "bell.fill" : "bell.slash")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(store.alertPastesOn || store.alertLoopsOn ? Color.orange : Color.secondary)
            .help("Chỉnh cảnh báo")
        }
        .font(.callout)
        .controlSize(.small)
        .padding(.horizontal, 14).padding(.vertical, 7)
        .background(Color.primary.opacity(0.03))
        .disabled(store.active == nil)
    }

    private var alertSummary: String {
        var parts: [String] = []
        if store.alertPastesOn { parts.append("mỗi \(store.alertPastesEvery) lần dán") }
        if store.alertLoopsOn { parts.append("mỗi \(store.alertLoopsEvery) vòng" + (store.alertLoopsStop ? " (tự tắt)" : "")) }
        return parts.isEmpty ? "Cảnh báo: tắt" : "Cảnh báo " + parts.joined(separator: ", ")
    }
}

// MARK: - Đầu cửa sổ: công tắc + trạng thái + phiên hiện tại

struct HeaderView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Toggle(isOn: Binding(get: { store.enabled }, set: { store.setEnabled($0) })) {
                    Text(store.enabled ? "Loop đang BẬT" : "Loop đang tắt")
                        .font(.title3.weight(.semibold))
                }
                .toggleStyle(.switch)
                Text(store.statusText)
                    .font(.callout).foregroundStyle(.secondary).lineLimit(2)
                if store.enabled, let i = store.currentIndex {
                    Text("Sắp dán: #\(i + 1) — \(store.items[i].text)")
                        .font(.callout.weight(.medium)).lineLimit(1).truncationMode(.tail)
                }
            }
            Spacer()
            SessionCounter()
            Button { store.move(by: -1) } label: { Image(systemName: "backward.fill") }
                .help("Lùi về nội dung trước")
            Button { store.move(by: 1) } label: { Image(systemName: "forward.fill") }
                .help("Bỏ qua, sang nội dung kế")
        }
        .padding(14)
        .background(store.enabled ? Color.green.opacity(0.12) : Color.gray.opacity(0.08))
    }
}

/// Ô số lớn: số lần dán trong lần bật hiện tại (hoặc lần bật gần nhất khi đang tắt).
struct SessionCounter: View {
    @EnvironmentObject var store: Store

    var body: some View {
        VStack(spacing: 0) {
            Text("\(store.sessionPastes)")
                .font(.system(size: 26, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(store.enabled ? Color.green : Color.primary)
            Text(caption).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(minWidth: 96)
        .padding(.vertical, 4).padding(.horizontal, 8)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
        .help("Số lần dán kể từ lúc bật loop. Mỗi lần bật lại sẽ đếm từ 0; tổng cộng dồn vẫn giữ.")
    }

    private var caption: String {
        if let s = store.runningSession {
            return "lần bật này · \(s.loops) vòng · từ \(s.start.formatted(date: .omitted, time: .shortened))"
        }
        if store.lastSession != nil { return "lần bật gần nhất" }
        return "lần bật này"
    }
}

struct PermissionBanner: View {
    @EnvironmentObject var store: Store

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                Text("Cần cấp quyền “Giám sát đầu vào” để biết khi bạn bấm ⌘V").font(.callout.weight(.semibold))
                Text("Cài đặt hệ thống → Quyền riêng tư & Bảo mật → Giám sát đầu vào → bật Loop Paste. Nếu bật rồi mà chưa chạy, hãy thoát và mở lại app.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Mở Cài đặt") { store.requestPermission() }
        }
        .padding(12)
        .background(Color.orange.opacity(0.14))
    }
}

// MARK: - Banner cập nhật

struct UpdateBanner: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var updater: Updater

    var body: some View {
        switch updater.state {
        case .idle:
            EmptyView()
        case .checking:
            bar(icon: "arrow.triangle.2.circlepath", color: .blue, text: "Đang kiểm tra cập nhật…", progress: true)
        case .upToDate:
            bar(icon: "checkmark.seal.fill", color: .green,
                text: "Bạn đang dùng bản mới nhất (\(updater.currentVersion)).", dismiss: true)
        case .available(let v, _):
            HStack(spacing: 10) {
                Image(systemName: "arrow.down.circle.fill").foregroundStyle(.blue).font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Có bản mới \(v) (bạn đang dùng \(updater.currentVersion)).").font(.callout.weight(.semibold))
                    if store.autoInstallUpdates && store.enabled {
                        Text("Sẽ tự cài khi bạn tắt loop.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button("Xem thay đổi") { updater.openReleasePage() }
                Button("Cập nhật & mở lại") { updater.downloadAndInstall(store: store) }
                    .buttonStyle(.borderedProminent)
            }
            .padding(10).background(Color.blue.opacity(0.12))
        case .downloading:
            bar(icon: "arrow.down.circle", color: .blue, text: "Đang tải bản cập nhật…", progress: true)
        case .installing:
            bar(icon: "shippingbox", color: .blue, text: "Đang cài đặt, app sẽ tự mở lại…", progress: true)
        case .failed(let msg):
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Text(msg).font(.callout).lineLimit(2)
                Spacer()
                Button("Mở GitHub") { updater.openReleasePage() }
                Button { updater.check() } label: { Text("Thử lại") }
            }
            .padding(10).background(Color.orange.opacity(0.12))
        }
    }

    private func bar(icon: String, color: Color, text: String, progress: Bool = false, dismiss: Bool = false) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(color)
            Text(text).font(.callout)
            if progress { ProgressView().controlSize(.small) }
            Spacer()
        }
        .padding(10).background(color.opacity(0.10))
        .task(id: text) {
            if dismiss {
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                updater.dismissStatus()
            }
        }
    }
}

// MARK: - Một dòng nội dung

struct RowView: View {
    @EnvironmentObject var store: Store
    @Binding var item: Item
    let index: Int

    private var isCurrent: Bool { store.currentID == item.id }

    var body: some View {
        HStack(spacing: 10) {
            Button { store.setCurrent(item.id) } label: {
                Image(systemName: isCurrent ? "arrowtriangle.right.circle.fill" : "circle")
                    .foregroundStyle(isCurrent ? Color.accentColor : Color.secondary.opacity(0.5))
                    .font(.title3)
            }
            .buttonStyle(.borderless)
            .help("Đặt làm nội dung sẽ dán tiếp theo")

            Text("\(index)")
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                .frame(width: 30, alignment: .trailing)

            TextField("Nội dung…", text: $item.text)
                .textFieldStyle(.plain)

            CountBadge(session: item.sessionCount, total: item.count)

            Button { store.delete(item.id) } label: { Image(systemName: "trash") }
                .buttonStyle(.borderless).foregroundStyle(.secondary)
                .help("Xoá dòng này")
        }
        .padding(.vertical, 4)
        .listRowBackground(isCurrent ? Color.accentColor.opacity(0.14) : Color.clear)
        .contextMenu {
            Button("Đặt làm nội dung tiếp theo") { store.setCurrent(item.id) }
            Button("Nhân đôi dòng") { store.duplicate(item.id) }
            Button("Xoá bộ đếm dòng này") { store.resetCount(item.id) }
            Divider()
            Button("Xoá dòng", role: .destructive) { store.delete(item.id) }
        }
        .onChange(of: item.text) { _ in
            if store.enabled && isCurrent { store.publishCurrent() }
        }
    }
}

struct CountBadge: View {
    let session: Int
    let total: Int

    var body: some View {
        HStack(spacing: 6) {
            HStack(spacing: 4) {
                if session > 0 { Image(systemName: "checkmark.circle.fill") }
                Text("\(session) lần").monospacedDigit()
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(session > 0 ? Color.green : Color.secondary)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .frame(minWidth: 66)
            .background(Capsule().fill(session > 0 ? Color.green.opacity(0.15) : Color.gray.opacity(0.12)))
            .help("Số lần dán trong lần bật này")

            Text("tổng \(total)")
                .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                .frame(minWidth: 54, alignment: .leading)
                .help("Tổng số lần dán từ trước tới nay")
        }
    }
}

// MARK: - Lịch sử các lần bật

struct HistorySheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var confirmClear = false

    private var rows: [Session] { store.sessions.reversed() }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Lịch sử các lần bật — \(store.active?.name ?? "")").font(.title3.weight(.semibold))
            Text("Mỗi dòng là một lần bật → tắt loop và số lần dán trong lần đó. Lần bật không dán gì sẽ không được ghi.")
                .font(.callout).foregroundStyle(.secondary)
            if rows.isEmpty {
                Text("Chưa có lần bật nào.").foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 160)
            } else {
                Table(rows) {
                    TableColumn("Bắt đầu") { s in Text(s.start.formatted(date: .abbreviated, time: .shortened)) }
                    TableColumn("Thời lượng") { s in Text(duration(s)) }
                    TableColumn("Số lần dán") { s in
                        Text("\(s.pastes)").monospacedDigit()
                            .foregroundStyle(s.end == nil ? Color.green : Color.primary)
                    }
                    TableColumn("Số vòng") { s in Text("\(s.loops)").monospacedDigit() }
                }
                .frame(minHeight: 240)
            }
            HStack {
                Text("\(rows.count) lần bật · \(rows.reduce(0) { $0 + $1.pastes }) lần dán")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Xoá lịch sử…") { confirmClear = true }.disabled(rows.isEmpty)
                Button("Đóng") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 560)
        .alert("Xoá lịch sử các lần bật?", isPresented: $confirmClear) {
            Button("Xoá", role: .destructive) { store.clearHistory() }
            Button("Huỷ", role: .cancel) {}
        } message: { Text("Bộ đếm tổng của từng dòng vẫn được giữ.") }
    }

    private func duration(_ s: Session) -> String {
        guard let end = s.end else { return "đang chạy" }
        let sec = Int(end.timeIntervalSince(s.start))
        if sec < 60 { return "\(sec) giây" }
        if sec < 3600 { return "\(sec / 60) phút" }
        return "\(sec / 3600) giờ \((sec % 3600) / 60) phút"
    }
}

// MARK: - Nhập nhiều dòng

struct ImportSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var replace = false

    private var lineCount: Int {
        text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Nhập nhiều nội dung vào “\(store.active?.name ?? "")”").font(.title3.weight(.semibold))
            Text("Dán danh sách vào đây — mỗi dòng là một nội dung. Dòng trống sẽ bị bỏ qua.")
                .foregroundStyle(.secondary)
            TextEditor(text: $text)
                .font(.body.monospaced())
                .frame(minHeight: 220)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.gray.opacity(0.3)))
            Picker("", selection: $replace) {
                Text("Thêm vào cuối danh sách").tag(false)
                Text("Thay thế toàn bộ danh sách").tag(true)
            }
            .pickerStyle(.segmented).labelsHidden()
            HStack {
                Text("\(lineCount) dòng").foregroundStyle(.secondary)
                Spacer()
                Button("Huỷ") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Nhập") {
                    store.addLines(text, replace: replace)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(lineCount == 0)
            }
        }
        .padding(18)
        .frame(width: 520)
    }
}

// MARK: - Menu trên thanh menu hệ thống

struct MenuContent: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var updater: Updater
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Toggle("Bật loop “\(store.active?.name ?? "")”", isOn: Binding(get: { store.enabled }, set: { store.setEnabled($0) }))
        if let i = store.currentIndex {
            Text("Dán tiếp: #\(i + 1) — \(store.items[i].text)")
        }
        Button("Bỏ qua → nội dung kế") { store.move(by: 1) }.disabled(store.items.isEmpty)
        Button("Lùi ← nội dung trước") { store.move(by: -1) }.disabled(store.items.isEmpty)
        Divider()
        Picker("Kịch bản", selection: Binding(get: { store.activeID ?? UUID() }, set: { store.selectScenario($0) })) {
            ForEach(store.scenarios) { s in Text(s.name).tag(s.id) }
        }
        Text("Lần bật này \(store.sessionPastes) · tổng \(store.totalPastes) lần dán")
        Divider()
        if case .available(let v, _) = updater.state {
            Button("Cập nhật lên bản \(v)…") { showMain() }
        } else {
            Button("Kiểm tra cập nhật…") { updater.check(); showMain() }
        }
        Button("Sao chép toàn bộ nội dung") { store.copyAllToClipboard() }.disabled(store.items.isEmpty)
        Button("Sao lưu tất cả kịch bản…") { BackupActions.exportAll(store) }
        Button("Mở cửa sổ Loop Paste") { showMain() }
        Button("Cài đặt…") { openSettingsWindow(openWindow) }
        Button("Thoát") { NSApp.terminate(nil) }
    }

    private func showMain() {
        NSApp.activate(ignoringOtherApps: true)
        openWindow(id: "main")
    }
}
