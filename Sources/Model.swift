import SwiftUI
import AppKit
import ApplicationServices

// MARK: - Dữ liệu

struct Item: Identifiable, Codable, Equatable {
    var id = UUID()
    var text: String
    /// Tổng số lần dán từ trước tới nay.
    var count: Int = 0
    /// Số lần dán trong lần bật loop hiện tại (hoặc lần bật gần nhất).
    var sessionCount: Int = 0

    init(text: String) { self.text = text }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        text = try c.decodeIfPresent(String.self, forKey: .text) ?? ""
        count = try c.decodeIfPresent(Int.self, forKey: .count) ?? 0
        sessionCount = try c.decodeIfPresent(Int.self, forKey: .sessionCount) ?? 0
    }
}

/// Một lần bật → tắt loop.
struct Session: Identifiable, Codable, Equatable {
    var id = UUID()
    var start: Date
    var end: Date?
    var pastes: Int = 0
    /// Số vòng đã đi hết danh sách trong lần bật này.
    var loops: Int = 0
}

extension Session {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        start = try c.decodeIfPresent(Date.self, forKey: .start) ?? Date()
        end = try c.decodeIfPresent(Date.self, forKey: .end)
        pastes = try c.decodeIfPresent(Int.self, forKey: .pastes) ?? 0
        loops = try c.decodeIfPresent(Int.self, forKey: .loops) ?? 0
    }
}

/// Một kịch bản LOOP: danh sách nội dung + con trỏ + bộ đếm + lịch sử các lần bật. Lưu thành file riêng.
struct Scenario: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var items: [Item] = []
    var currentID: UUID?
    var wrap: Bool = true
    /// RANDOM: mỗi khi đi hết một vòng thì tự trộn lại thứ tự.
    var shuffleEachLoop: Bool = false
    var sessions: [Session] = []

    init(name: String, items: [Item] = []) {
        self.name = name
        self.items = items
        self.currentID = items.first?.id
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Kịch bản"
        items = try c.decodeIfPresent([Item].self, forKey: .items) ?? []
        currentID = try c.decodeIfPresent(UUID.self, forKey: .currentID)
        wrap = try c.decodeIfPresent(Bool.self, forKey: .wrap) ?? true
        shuffleEachLoop = try c.decodeIfPresent(Bool.self, forKey: .shuffleEachLoop) ?? false
        sessions = try c.decodeIfPresent([Session].self, forKey: .sessions) ?? []
    }

    var totalPastes: Int { items.reduce(0) { $0 + $1.count } }
    var sessionPastes: Int { items.reduce(0) { $0 + $1.sessionCount } }
}

private struct Settings: Codable {
    var order: [UUID] = []
    var activeID: UUID?
    var sound: Bool = false
    var autoCheckUpdates: Bool = true
    var lastUpdateCheck: Date?
    var autoInstallUpdates: Bool?   // tuỳ chọn thêm ở 2.0.1 (thiếu = bật)
    // Thêm ở 2.1.0 (thiếu = mặc định)
    var alertPastesOn: Bool?
    var alertPastesEvery: Int?
    var alertLoopsOn: Bool?
    var alertLoopsEvery: Int?
    var alertLoopsStop: Bool?
    var alertSound: Bool?
    var publishDelay: Double?
    // Thêm ở 2.3.0
    var autoBackup: Bool?
    var lastAutoBackup: Date?
}

/// File sao lưu toàn bộ (mọi kịch bản + cài đặt). Cùng định dạng trên macOS và Windows.
private struct Backup: Codable {
    var app = "LoopPaste"
    var format = 1
    var created: Date
    var appVersion: String?
    var platform: String?
    var settings: Settings?
    var scenarios: [Scenario]
}

/// Thông tin một file sao lưu (để hỏi người dùng trước khi khôi phục).
struct BackupInfo {
    let url: URL
    let created: Date
    let platform: String
    let scenarioCount: Int
    let itemCount: Int
    let names: [String]
}

enum RestoreMode { case merge, replace }

/// Định dạng cũ (bản 1.0, một danh sách duy nhất trong data.json).
private struct LegacyData: Codable {
    var items: [Item]
    var currentID: UUID?
    var wrap: Bool
    var sound: Bool
}

// MARK: - Theo dõi phím ⌘V toàn hệ thống

final class PasteMonitor {
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    var onPaste: (() -> Void)?

    var isRunning: Bool { tap != nil }

    @discardableResult
    func start() -> Bool {
        if tap != nil { return true }
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon = refcon else { return Unmanaged.passUnretained(event) }
            let monitor = Unmanaged<PasteMonitor>.fromOpaque(refcon).takeUnretainedValue()
            monitor.handle(type: type, event: event)
            return Unmanaged.passUnretained(event)
        }
        guard let t = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,          // chỉ nghe, không chặn phím
            eventsOfInterest: mask,
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }
        tap = t
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, t, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: t, enable: true)
        return true
    }

    func stop() {
        if let s = source { CFRunLoopRemoveSource(CFRunLoopGetMain(), s, .commonModes) }
        if let t = tap { CFMachPortInvalidate(t) }
        tap = nil
        source = nil
    }

    private func handle(type: CGEventType, event: CGEvent) {
        switch type {
        case .tapDisabledByTimeout:
            if let t = tap { CGEvent.tapEnable(tap: t, enable: true) }
        case .tapDisabledByUserInput:
            stop()   // quyền bị thu hồi; bộ hẹn giờ sẽ thử bật lại
        case .keyDown:
            let flags = event.flags
            guard flags.contains(.maskCommand), !flags.contains(.maskControl) else { return }
            guard event.getIntegerValueField(.keyboardEventAutorepeat) == 0 else { return }
            var isV = event.getIntegerValueField(.keyboardEventKeycode) == 9
            if !isV {
                var length = 0
                var chars = [UniChar](repeating: 0, count: 4)
                event.keyboardGetUnicodeString(maxStringLength: 4, actualStringLength: &length, unicodeString: &chars)
                isV = String(utf16CodeUnits: chars, count: length).lowercased() == "v"
            }
            if isV { DispatchQueue.main.async { [weak self] in self?.onPaste?() } }
        default:
            break
        }
    }
}

// MARK: - Store

final class Store: ObservableObject {
    @Published var scenarios: [Scenario] = [] { didSet { markChanged(from: oldValue) } }
    @Published private(set) var activeID: UUID? { didSet { scheduleSave() } }
    @Published var sound = false { didSet { scheduleSave() } }
    @Published var autoCheckUpdates = true { didSet { scheduleSave() } }
    var lastUpdateCheck: Date? { didSet { scheduleSave() } }
    @Published var autoInstallUpdates = true { didSet { scheduleSave() } }

    // Cảnh báo (tính theo lần bật hiện tại)
    @Published var alertPastesOn = false { didSet { scheduleSave() } }
    @Published var alertPastesEvery = 50 { didSet { scheduleSave() } }
    @Published var alertLoopsOn = false { didSet { scheduleSave() } }
    @Published var alertLoopsEvery = 1 { didSet { scheduleSave() } }
    /// Đạt số vòng cảnh báo thì tự tắt loop.
    @Published var alertLoopsStop = false { didSet { scheduleSave() } }
    @Published var alertSound = true { didSet { scheduleSave() } }
    /// Độ trễ (giây) trước khi nạp nội dung kế vào clipboard sau mỗi lần dán.
    @Published var publishDelay: Double = 0.25 { didSet { scheduleSave() } }
    /// Tự sao lưu toàn bộ mỗi ngày vào thư mục backups (giữ 14 bản gần nhất).
    @Published var autoBackup = true { didSet { scheduleSave() } }
    @Published private(set) var lastAutoBackup: Date?

    @Published private(set) var enabled = false
    @Published private(set) var finished = false
    @Published private(set) var foreignClipboard = false
    @Published private(set) var hasPermission = false

    private let monitor = PasteMonitor()
    private var pendingPublish = false
    private var saveWork: DispatchWorkItem?
    private var dirty = Set<UUID>()
    private var settingsDirty = false
    private var loading = false
    private var timer: Timer?
    private let dir: URL
    private let scenarioDir: URL
    private let settingsURL: URL
    let backupDir: URL
    private var backupTimer: Timer?

    /// Trễ giữa lúc bấm ⌘V và lúc nạp nội dung kế tiếp, để app đích kịp đọc clipboard.
    private let maxSessions = 300

    init() {
        dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LoopPaste", isDirectory: true)
        scenarioDir = dir.appendingPathComponent("scenarios", isDirectory: true)
        settingsURL = dir.appendingPathComponent("settings.json")
        backupDir = dir.appendingPathComponent("backups", isDirectory: true)
        try? FileManager.default.createDirectory(at: scenarioDir, withIntermediateDirectories: true)
        load()
        autoBackupIfDue()
        backupTimer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            self?.autoBackupIfDue()
        }

        monitor.onPaste = { [weak self] in self?.handlePaste() }
        checkPermission()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.checkPermission()
        }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            guard let self = self else { return }
            if self.enabled { self.setEnabled(false) }
            self.saveNow()
        }
    }

    // MARK: Kịch bản đang chọn

    var activeIndex: Int? { scenarios.firstIndex { $0.id == activeID } }

    var active: Scenario? { activeIndex.map { scenarios[$0] } }

    /// Danh sách nội dung của kịch bản đang chọn (đọc/ghi).
    var items: [Item] {
        get { activeIndex.map { scenarios[$0].items } ?? [] }
        set { if let a = activeIndex { scenarios[a].items = newValue } }
    }

    var currentID: UUID? {
        get { activeIndex.flatMap { scenarios[$0].currentID } }
        set { if let a = activeIndex { scenarios[a].currentID = newValue } }
    }

    var wrap: Bool {
        get { activeIndex.map { scenarios[$0].wrap } ?? true }
        set { if let a = activeIndex { scenarios[a].wrap = newValue } }
    }

    var shuffleEachLoop: Bool {
        get { activeIndex.map { scenarios[$0].shuffleEachLoop } ?? false }
        set { if let a = activeIndex { scenarios[a].shuffleEachLoop = newValue } }
    }

    var sessions: [Session] { active?.sessions ?? [] }

    var currentIndex: Int? { items.firstIndex { $0.id == currentID } }
    func index(of id: UUID) -> Int? { items.firstIndex { $0.id == id } }
    var totalPastes: Int { active?.totalPastes ?? 0 }
    var sessionPastes: Int { active?.sessionPastes ?? 0 }
    /// Lần bật đang chạy (nếu loop đang bật).
    var runningSession: Session? { enabled ? active?.sessions.last : nil }
    var lastSession: Session? { active?.sessions.last }

    var statusText: String {
        if items.isEmpty { return "Danh sách trống — hãy thêm nội dung bên dưới." }
        if finished { return "Đã dán hết danh sách. Bật lại để chạy từ đầu." }
        guard enabled else { return "Đang tắt — clipboard của bạn không bị thay đổi." }
        if foreignClipboard { return "Clipboard đã bị đổi từ bên ngoài. Bấm vòng tròn ở dòng cần dán để nạp lại." }
        if let i = currentIndex { return "Clipboard đang chứa nội dung #\(i + 1). Bấm ⌘V để dán, app tự chuyển sang nội dung kế." }
        return ""
    }

    // MARK: Quản lý kịch bản

    func selectScenario(_ id: UUID) {
        guard id != activeID, scenarios.contains(where: { $0.id == id }) else { return }
        if enabled { setEnabled(false) }
        finished = false
        foreignClipboard = false
        activeID = id
    }

    @discardableResult
    func addScenario(name: String? = nil) -> UUID {
        let s = Scenario(name: name ?? uniqueName("Kịch bản \(scenarios.count + 1)"))
        scenarios.append(s)
        selectScenario(s.id)
        return s.id
    }

    func renameScenario(_ id: UUID, to name: String) {
        let t = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, let i = scenarios.firstIndex(where: { $0.id == id }) else { return }
        scenarios[i].name = t
    }

    func duplicateScenario(_ id: UUID) {
        guard let i = scenarios.firstIndex(where: { $0.id == id }) else { return }
        let src = scenarios[i]
        var copy = Scenario(name: uniqueName(src.name + " (bản sao)"),
                            items: src.items.map { Item(text: $0.text) })
        copy.wrap = src.wrap
        copy.shuffleEachLoop = src.shuffleEachLoop
        scenarios.insert(copy, at: i + 1)
        selectScenario(copy.id)
    }

    func deleteScenario(_ id: UUID) {
        guard let i = scenarios.firstIndex(where: { $0.id == id }) else { return }
        if id == activeID {
            if enabled { setEnabled(false) }
            let next = scenarios.indices.contains(i + 1) ? scenarios[i + 1].id
                     : (i > 0 ? scenarios[i - 1].id : nil)
            activeID = next
        }
        scenarios.remove(at: i)
        if scenarios.isEmpty { addScenario(name: "Kịch bản 1") }
    }

    func moveScenarios(from: IndexSet, to: Int) {
        scenarios.move(fromOffsets: from, toOffset: to)
        settingsDirty = true
        scheduleSave()
    }

    private func uniqueName(_ base: String) -> String {
        var name = base, n = 2
        while scenarios.contains(where: { $0.name == name }) { name = "\(base) \(n)"; n += 1 }
        return name
    }

    // MARK: Quyền

    func checkPermission() {
        if !monitor.isRunning { monitor.start() }
        let ok = monitor.isRunning
        if ok != hasPermission { hasPermission = ok }
    }

    func requestPermission() {
        _ = CGRequestListenEventAccess()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Điều khiển loop

    func setEnabled(_ on: Bool) {
        guard let a = activeIndex else { enabled = false; return }
        if on {
            guard !items.isEmpty, !enabled else { return }
            if finished || currentIndex == nil { currentID = items.first?.id }
            finished = false
            // Mỗi lần bật là một phiên mới: bộ đếm "lần này" về 0.
            var s = scenarios[a]
            for i in s.items.indices { s.items[i].sessionCount = 0 }
            s.sessions.append(Session(start: Date()))
            if s.sessions.count > maxSessions { s.sessions.removeFirst(s.sessions.count - maxSessions) }
            scenarios[a] = s
            enabled = true
            publishCurrent()
        } else {
            guard enabled else { return }
            enabled = false
            pendingPublish = false
            closeSession(at: a)
        }
    }

    private func closeSession(at a: Int) {
        guard let last = scenarios[a].sessions.indices.last, scenarios[a].sessions[last].end == nil else { return }
        if scenarios[a].sessions[last].pastes == 0 {
            scenarios[a].sessions.removeLast()   // bật rồi tắt mà không dán gì → không ghi lịch sử
        } else {
            scenarios[a].sessions[last].end = Date()
        }
    }

    func setCurrent(_ id: UUID) {
        currentID = id
        finished = false
        if enabled { publishCurrent() }
    }

    func move(by delta: Int) {
        guard !items.isEmpty else { return }
        let n = items.count
        let base = currentIndex ?? 0
        let target = wrap ? ((base + delta) % n + n) % n : min(max(base + delta, 0), n - 1)
        setCurrent(items[target].id)
    }

    /// Nạp nội dung hiện tại vào clipboard.
    func publishCurrent() {
        guard let i = currentIndex else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(items[i].text, forType: .string)
        foreignClipboard = false
    }

    private func handlePaste() {
        guard enabled, !pendingPublish, let a = activeIndex, let i = currentIndex else { return }
        // Bỏ qua ⌘V bấm ngay trong cửa sổ Loop Paste (đang soạn nội dung).
        if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Bundle.main.bundleIdentifier { return }
        // Nếu bạn vừa copy thứ khác, đừng đếm và đừng ghi đè.
        if NSPasteboard.general.string(forType: .string) != items[i].text {
            foreignClipboard = true
            return
        }

        var s = scenarios[a]
        s.items[i].count += 1
        s.items[i].sessionCount += 1
        if let last = s.sessions.indices.last { s.sessions[last].pastes += 1 }
        if sound { NSSound(named: NSSound.Name("Tink"))?.play() }

        let next = i + 1
        let completedLoop = next >= s.items.count
        if completedLoop, let last = s.sessions.indices.last { s.sessions[last].loops += 1 }
        let stop = checkAlerts(scenario: s, completedLoop: completedLoop)

        if next < s.items.count {
            s.currentID = s.items[next].id
        } else if s.wrap {
            if s.shuffleEachLoop { Self.reshuffle(&s.items, avoidingFirst: s.items[i].id) }
            s.currentID = s.items[0].id
        } else {
            s.currentID = s.items[0].id
            scenarios[a] = s
            finished = true
            enabled = false
            closeSession(at: a)
            return
        }
        scenarios[a] = s
        if stop { setEnabled(false); return }
        pendingPublish = true
        DispatchQueue.main.asyncAfter(deadline: .now() + publishDelay) { [weak self] in
            guard let self = self else { return }
            self.pendingPublish = false
            if self.enabled { self.publishCurrent() }
        }
    }

    /// Hiện cảnh báo khi đạt mốc số lần dán / số vòng của lần bật này. Trả về true nếu cần tự tắt loop.
    private func checkAlerts(scenario s: Scenario, completedLoop: Bool) -> Bool {
        guard let session = s.sessions.last else { return false }
        var lines: [String] = []
        var stop = false
        if alertPastesOn, alertPastesEvery > 0, session.pastes % alertPastesEvery == 0 {
            lines.append("Đã dán \(session.pastes) lần")
        }
        if completedLoop, alertLoopsOn, alertLoopsEvery > 0, session.loops % alertLoopsEvery == 0 {
            lines.append("Hoàn thành \(session.loops) vòng danh sách")
            if alertLoopsStop && s.wrap { stop = true }
        }
        guard !lines.isEmpty else { return false }
        let sub = "\(s.name)" + (stop ? " · đã tự tắt loop" : "")
        AlertHUD.shared.show(title: lines.joined(separator: " · "), subtitle: sub, sound: alertSound)
        return stop
    }

    func testAlert() {
        AlertHUD.shared.show(title: "Đã dán \(alertPastesEvery) lần", subtitle: "Thử cảnh báo · \(active?.name ?? "")",
                             sound: alertSound)
    }

    // MARK: Trộn ngẫu nhiên / xuất file

    /// Trộn ngẫu nhiên thứ tự các nội dung của kịch bản đang chọn; con trỏ về dòng đầu (bộ đếm giữ nguyên).
    func shuffle() {
        guard let a = activeIndex, scenarios[a].items.count > 1 else { return }
        var s = scenarios[a]
        Self.reshuffle(&s.items, avoidingFirst: nil)
        s.currentID = s.items.first?.id
        scenarios[a] = s
        finished = false
        if enabled { publishCurrent() }
    }

    /// Trộn mảng; nếu có `avoidingFirst` thì tránh để nội dung vừa dán đứng đầu (không dán trùng 2 lần liền).
    static func reshuffle(_ items: inout [Item], avoidingFirst id: UUID?) {
        guard items.count > 1 else { return }
        items.shuffle()
        if let id = id, items[0].id == id { items.swapAt(0, Int.random(in: 1..<items.count)) }
    }

    /// Nội dung file .txt: mỗi dòng một nội dung (nhập lại được), hoặc kèm bộ đếm (cách nhau bằng tab).
    func exportText(withCounts: Bool) -> String {
        let lines: [String]
        if withCounts {
            lines = ["Nội dung\tLần bật này\tTổng"] + items.map { "\($0.text)\t\($0.sessionCount)\t\($0.count)" }
        } else {
            lines = items.map(\.text)
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Sao chép toàn bộ nội dung kịch bản đang chọn vào clipboard, mỗi nội dung một dòng.
    /// Đang bật loop thì tắt trước (nếu không, lần ⌘V kế sẽ thấy clipboard "bị đổi từ ngoài").
    func copyAllToClipboard() {
        guard !items.isEmpty else { return }
        let wasOn = enabled
        if wasOn { setEnabled(false) }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(items.map(\.text).joined(separator: "\n"), forType: .string)
        AlertHUD.shared.show(title: "Đã sao chép \(items.count) nội dung vào clipboard",
                             subtitle: (active?.name ?? "") + (wasOn ? " · đã tắt loop" : " · mỗi nội dung một dòng"),
                             sound: false, seconds: 2.5)
    }

    // MARK: Chỉnh sửa danh sách

    func add(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        items.append(Item(text: t))
        ensureCurrent()
    }

    func addLines(_ raw: String, replace: Bool) {
        let lines = raw.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if replace {
            items = lines.map { Item(text: $0) }
            currentID = items.first?.id
            finished = false
        } else {
            items.append(contentsOf: lines.map { Item(text: $0) })
        }
        ensureCurrent()
        if enabled { items.isEmpty ? setEnabled(false) : publishCurrent() }
    }

    func delete(_ id: UUID) {
        let wasCurrent = (id == currentID)
        let idx = index(of: id)
        items.removeAll { $0.id == id }
        if wasCurrent, let idx = idx, !items.isEmpty {
            currentID = items[min(idx, items.count - 1)].id
        }
        ensureCurrent()
        if wasCurrent && enabled { items.isEmpty ? setEnabled(false) : publishCurrent() }
    }

    func delete(at offsets: IndexSet) {
        let ids = offsets.map { items[$0].id }
        ids.forEach { delete($0) }
    }

    func duplicate(_ id: UUID) {
        guard let i = index(of: id) else { return }
        items.insert(Item(text: items[i].text), at: i + 1)
    }

    func resetCount(_ id: UUID) {
        guard let i = index(of: id) else { return }
        items[i].count = 0
        items[i].sessionCount = 0
    }

    func resetAllCounts() {
        guard let a = activeIndex else { return }
        var s = scenarios[a]
        for i in s.items.indices { s.items[i].count = 0; s.items[i].sessionCount = 0 }
        s.sessions = enabled ? s.sessions.suffix(1).map { var x = $0; x.pastes = 0; return x } : []
        scenarios[a] = s
    }

    func clearHistory() {
        guard let a = activeIndex else { return }
        scenarios[a].sessions = enabled ? Array(scenarios[a].sessions.suffix(1)) : []
    }

    func clearAll() {
        setEnabled(false)
        items = []
        currentID = nil
        finished = false
    }

    private func ensureCurrent() {
        if currentIndex == nil { currentID = items.first?.id }
    }

    // MARK: Lưu / đọc — settings.json + scenarios/<id>.json

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()
    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    private func fileURL(for id: UUID) -> URL {
        scenarioDir.appendingPathComponent(id.uuidString + ".json")
    }

    private func load() {
        loading = true
        defer { loading = false; dirty.removeAll(); settingsDirty = false; saveWork?.cancel() }

        let fm = FileManager.default
        var loaded: [UUID: Scenario] = [:]
        if let files = try? fm.contentsOfDirectory(at: scenarioDir, includingPropertiesForKeys: nil) {
            for f in files where f.pathExtension == "json" {
                if let d = try? Data(contentsOf: f), var s = try? Self.decoder.decode(Scenario.self, from: d) {
                    // Phiên dở dang do app bị tắt đột ngột → đóng lại.
                    if let last = s.sessions.indices.last, s.sessions[last].end == nil {
                        s.sessions[last].end = s.sessions[last].start
                    }
                    loaded[s.id] = s
                }
            }
        }
        var settings = Settings()
        if let d = try? Data(contentsOf: settingsURL), let st = try? Self.decoder.decode(Settings.self, from: d) {
            settings = st
        }

        var migrated = false
        if loaded.isEmpty {
            // Chuyển dữ liệu bản 1.0 (data.json) sang kịch bản đầu tiên.
            let legacyURL = dir.appendingPathComponent("data.json")
            if let d = try? Data(contentsOf: legacyURL), let old = try? JSONDecoder().decode(LegacyData.self, from: d) {
                var s = Scenario(name: "Kịch bản 1", items: old.items)
                s.currentID = old.currentID
                s.wrap = old.wrap
                settings.sound = old.sound
                loaded[s.id] = s
                try? fm.moveItem(at: legacyURL, to: dir.appendingPathComponent("data.json.bak"))
            } else {
                let s = Scenario(name: "Kịch bản 1",
                                 items: ["Nội dung mẫu số 1", "Nội dung mẫu số 2", "Nội dung mẫu số 3"].map { Item(text: $0) })
                loaded[s.id] = s
            }
            migrated = true
        }

        var ordered = settings.order.compactMap { loaded.removeValue(forKey: $0) }
        ordered += loaded.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        scenarios = ordered
        activeID = ordered.contains(where: { $0.id == settings.activeID }) ? settings.activeID : ordered.first?.id
        sound = settings.sound
        autoCheckUpdates = settings.autoCheckUpdates
        lastUpdateCheck = settings.lastUpdateCheck
        autoInstallUpdates = settings.autoInstallUpdates ?? true
        alertPastesOn = settings.alertPastesOn ?? false
        alertPastesEvery = max(1, settings.alertPastesEvery ?? 50)
        alertLoopsOn = settings.alertLoopsOn ?? false
        alertLoopsEvery = max(1, settings.alertLoopsEvery ?? 1)
        alertLoopsStop = settings.alertLoopsStop ?? false
        alertSound = settings.alertSound ?? true
        publishDelay = min(2, max(0.05, settings.publishDelay ?? 0.25))
        autoBackup = settings.autoBackup ?? true
        lastAutoBackup = settings.lastAutoBackup
        for i in scenarios.indices where scenarios[i].items.firstIndex(where: { $0.id == scenarios[i].currentID }) == nil {
            scenarios[i].currentID = scenarios[i].items.first?.id
        }

        if migrated {
            loading = false
            dirty = Set(scenarios.map(\.id))
            settingsDirty = true
            saveNow()
        }
    }

    private func markChanged(from old: [Scenario]) {
        guard !loading else { return }
        let oldByID = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for s in scenarios where oldByID[s.id] != s { dirty.insert(s.id) }
        let newIDs = Set(scenarios.map(\.id))
        let removed = oldByID.keys.filter { !newIDs.contains($0) }
        for id in removed { try? FileManager.default.removeItem(at: fileURL(for: id)) }
        if old.map(\.id) != scenarios.map(\.id) { settingsDirty = true }
        scheduleSave()
    }

    private func scheduleSave() {
        guard !loading else { return }
        settingsDirty = true
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    private func currentSettings() -> Settings {
        Settings(order: scenarios.map(\.id), activeID: activeID, sound: sound,
                 autoCheckUpdates: autoCheckUpdates, lastUpdateCheck: lastUpdateCheck,
                 autoInstallUpdates: autoInstallUpdates,
                 alertPastesOn: alertPastesOn, alertPastesEvery: alertPastesEvery,
                 alertLoopsOn: alertLoopsOn, alertLoopsEvery: alertLoopsEvery,
                 alertLoopsStop: alertLoopsStop, alertSound: alertSound,
                 publishDelay: publishDelay, autoBackup: autoBackup, lastAutoBackup: lastAutoBackup)
    }

    func saveNow() {
        saveWork?.cancel()
        for s in scenarios where dirty.contains(s.id) {
            if let d = try? Self.encoder.encode(s) { try? d.write(to: fileURL(for: s.id), options: .atomic) }
        }
        dirty.removeAll()
        if settingsDirty {
            if let d = try? Self.encoder.encode(currentSettings()) { try? d.write(to: settingsURL, options: .atomic) }
            settingsDirty = false
        }
    }

    // MARK: Sao lưu / khôi phục toàn bộ

    static var backupFileName: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd-HHmm"
        return "LoopPaste-saoluu-\(f.string(from: Date())).json"
    }

    /// Ghi toàn bộ kịch bản + cài đặt ra một file JSON.
    func writeBackup(to url: URL) throws {
        var scs = scenarios
        // Đang bật loop: ghi lần bật hiện tại như đã kết thúc, để file sao lưu tự nhất quán.
        if enabled, let a = activeIndex, let last = scs[a].sessions.indices.last, scs[a].sessions[last].end == nil {
            scs[a].sessions[last].end = Date()
        }
        var st = currentSettings()
        st.lastUpdateCheck = nil
        st.lastAutoBackup = nil
        let b = Backup(created: Date(),
                       appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
                       platform: "macOS", settings: st, scenarios: scs)
        try Self.encoder.encode(b).write(to: url, options: .atomic)
    }

    /// Đọc thử file sao lưu (không đổi dữ liệu). Ném lỗi có thông điệp tiếng Việt nếu file không hợp lệ.
    func inspectBackup(at url: URL) throws -> BackupInfo {
        let b = try readBackup(url)
        return BackupInfo(url: url, created: b.created, platform: b.platform ?? "?",
                          scenarioCount: b.scenarios.count,
                          itemCount: b.scenarios.reduce(0) { $0 + $1.items.count },
                          names: b.scenarios.map(\.name))
    }

    private func readBackup(_ url: URL) throws -> Backup {
        let data = try Data(contentsOf: url)
        guard let b = try? Self.decoder.decode(Backup.self, from: data), b.app == "LoopPaste" else {
            throw NSError(domain: "LoopPaste", code: 1, userInfo: [NSLocalizedDescriptionKey:
                "File này không phải bản sao lưu của Loop Paste (hoặc đã bị hỏng)."])
        }
        guard b.format <= 1 else {
            throw NSError(domain: "LoopPaste", code: 2, userInfo: [NSLocalizedDescriptionKey:
                "Bản sao lưu được tạo bởi phiên bản Loop Paste mới hơn. Hãy cập nhật app rồi thử lại."])
        }
        return b
    }

    /// Khôi phục: `.merge` thêm các kịch bản vào cuối (đổi tên nếu trùng); `.replace` thay toàn bộ kịch bản
    /// và cài đặt. Trước khi thay, tự lưu một bản sao lưu dữ liệu hiện tại vào thư mục backups.
    /// Trả về số kịch bản đã khôi phục.
    @discardableResult
    func restoreBackup(from url: URL, mode: RestoreMode) throws -> Int {
        let b = try readBackup(url)
        if enabled { setEnabled(false) }
        finished = false
        foreignClipboard = false
        var incoming = b.scenarios
        for i in incoming.indices {
            if let last = incoming[i].sessions.indices.last, incoming[i].sessions[last].end == nil {
                incoming[i].sessions[last].end = incoming[i].sessions[last].start
            }
            if incoming[i].items.firstIndex(where: { $0.id == incoming[i].currentID }) == nil {
                incoming[i].currentID = incoming[i].items.first?.id
            }
        }
        switch mode {
        case .merge:
            var firstID: UUID?
            for var s in incoming {
                if scenarios.contains(where: { $0.id == s.id }) { s.id = UUID() }
                s.name = uniqueName(s.name)
                if firstID == nil { firstID = s.id }
                scenarios.append(s)
            }
            if let f = firstID { selectScenario(f) }
        case .replace:
            try? FileManager.default.createDirectory(at: backupDir, withIntermediateDirectories: true)
            try writeBackup(to: backupDir.appendingPathComponent(
                Self.backupFileName.replacingOccurrences(of: ".json", with: "-truoc-khi-khoi-phuc.json")))
            guard !incoming.isEmpty else { return 0 }
            scenarios = incoming
            let st = b.settings
            let want = st?.activeID
            activeID = incoming.contains(where: { $0.id == want }) ? want : incoming.first?.id
            if let st = st {
                sound = st.sound
                alertPastesOn = st.alertPastesOn ?? alertPastesOn
                alertPastesEvery = max(1, st.alertPastesEvery ?? alertPastesEvery)
                alertLoopsOn = st.alertLoopsOn ?? alertLoopsOn
                alertLoopsEvery = max(1, st.alertLoopsEvery ?? alertLoopsEvery)
                alertLoopsStop = st.alertLoopsStop ?? alertLoopsStop
                alertSound = st.alertSound ?? alertSound
                publishDelay = min(2, max(0.05, st.publishDelay ?? publishDelay))
            }
            dirty = Set(scenarios.map(\.id))
            settingsDirty = true
        }
        saveNow()
        return incoming.count
    }

    /// Các bản tự sao lưu, mới nhất trước.
    var autoBackups: [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: backupDir, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    /// Mỗi ngày một bản (khi có dữ liệu), giữ 14 bản tự động gần nhất.
    func autoBackupIfDue(force: Bool = false) {
        guard force || autoBackup else { return }
        if !force, let last = lastAutoBackup, Date().timeIntervalSince(last) < 20 * 3600 { return }
        try? FileManager.default.createDirectory(at: backupDir, withIntermediateDirectories: true)
        guard (try? writeBackup(to: backupDir.appendingPathComponent(Self.backupFileName))) != nil else { return }
        lastAutoBackup = Date()
        settingsDirty = true
        scheduleSave()
        let auto = autoBackups.filter { !$0.lastPathComponent.contains("truoc-khi") }
        for old in auto.dropFirst(14) { try? FileManager.default.removeItem(at: old) }
    }
}
