import SwiftUI
import AppKit
import Combine

/// Cập nhật qua GitHub Releases.
/// - Repo lấy từ khoá `LPUpdateRepo` trong Info.plist (vd. "phudigital/loop-paste").
/// - Release cần có tag dạng `v1.2` và file đính kèm tên kết thúc bằng `-macOS.zip` (chứa `Loop Paste.app`).
final class Updater: ObservableObject {
    enum State: Equatable {
        case idle
        case checking
        case upToDate
        case available(version: String, notes: String)
        case downloading
        case installing
        case failed(String)
    }

    @Published private(set) var state: State = .idle

    let currentVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    let repo = Bundle.main.object(forInfoDictionaryKey: "LPUpdateRepo") as? String ?? ""

    private var assetURL: URL?
    private var releasePage: URL?

    var releasesPage: URL? { URL(string: "https://github.com/\(repo)/releases") }

    var hasUpdate: Bool { if case .available = state { return true } else { return false } }

    private weak var store: Store?
    private var timer: Timer?
    private var bag = Set<AnyCancellable>()

    init(store: Store) {
        self.store = store
        // Kiểm tra ngay sau khi mở app, rồi mỗi giờ xem đã đến hạn chưa (checkAutomatically tự giới hạn).
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in self?.checkAutomatically() }
        timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            self?.checkAutomatically()
        }
        // Có bản mới mà loop đang bật → chờ; tắt loop (hoặc bật tuỳ chọn tự cài) thì cài luôn.
        // @Published báo trước khi giá trị đổi nên chờ sang vòng sau rồi mới đọc.
        store.$enabled.merge(with: store.$autoInstallUpdates).dropFirst(2)
            .sink { [weak self] _ in DispatchQueue.main.async { self?.autoInstallIfReady() } }
            .store(in: &bag)
    }

    /// Kiểm tra tự động tối đa 1 lần / 6 giờ.
    func checkAutomatically() {
        guard let store = store, store.autoCheckUpdates else { return }
        if let last = store.lastUpdateCheck, Date().timeIntervalSince(last) < 6 * 3600 {
            autoInstallIfReady()
            return
        }
        store.lastUpdateCheck = Date()
        check(silent: true)
    }

    /// Tự tải và cài bản mới nếu bật tuỳ chọn "Tự cài" và loop đang tắt (không cắt ngang lúc đang dán).
    func autoInstallIfReady() {
        guard let store = store, store.autoInstallUpdates, !store.enabled, hasUpdate else { return }
        downloadAndInstall(store: store)
    }

    func check(silent: Bool = false) {
        guard !repo.isEmpty, let url = URL(string: "https://api.github.com/repos/\(repo)/releases/latest") else {
            if !silent { state = .failed("Chưa cấu hình repo GitHub (LPUpdateRepo).") }
            return
        }
        if state == .checking || state == .downloading || state == .installing { return }
        if !silent { state = .checking }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("LoopPaste/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: req) { [weak self] data, resp, err in
            DispatchQueue.main.async { self?.handleCheck(data: data, resp: resp, err: err, silent: silent) }
        }.resume()
    }

    private func handleCheck(data: Data?, resp: URLResponse?, err: Error?, silent: Bool) {
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard err == nil, code == 200, let data = data,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String else {
            if silent { state = .idle; return }
            if code == 404 { state = .failed("Repo \(repo) chưa có bản phát hành nào (hoặc là repo riêng tư).") }
            else { state = .failed("Không kiểm tra được cập nhật: \(err?.localizedDescription ?? "HTTP \(code)")") }
            return
        }
        let version = tag.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
        let assets = json["assets"] as? [[String: Any]] ?? []
        let mac = assets.first { ($0["name"] as? String)?.lowercased().hasSuffix("-macos.zip") == true }
        assetURL = (mac?["browser_download_url"] as? String).flatMap(URL.init(string:))
        releasePage = (json["html_url"] as? String).flatMap(URL.init(string:))

        if Self.compare(version, currentVersion) > 0 {
            state = .available(version: version, notes: json["body"] as? String ?? "")
            autoInstallIfReady()
        } else {
            state = silent ? .idle : .upToDate
        }
    }

    /// So sánh "1.10.2" với "1.9": >0 nếu a mới hơn.
    static func compare(_ a: String, _ b: String) -> Int {
        let pa = a.split(separator: ".").map { Int($0.filter(\.isNumber)) ?? 0 }
        let pb = b.split(separator: ".").map { Int($0.filter(\.isNumber)) ?? 0 }
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0, y = i < pb.count ? pb[i] : 0
            if x != y { return x < y ? -1 : 1 }
        }
        return 0
    }

    func dismissStatus() {
        if state == .upToDate { state = .idle }
    }

    func openReleasePage() {
        if let u = releasePage ?? releasesPage { NSWorkspace.shared.open(u) }
    }

    /// Tải bản mới, giải nén, thay thế app hiện tại rồi mở lại.
    func downloadAndInstall(store: Store) {
        guard let url = assetURL else {
            state = .failed("Bản phát hành không có file …-macOS.zip. Mở trang GitHub để tải tay.")
            return
        }
        state = .downloading
        var req = URLRequest(url: url, timeoutInterval: 120)
        req.setValue("LoopPaste/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        URLSession.shared.downloadTask(with: req) { [weak self] tmp, resp, err in
            guard let self = self else { return }
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            guard err == nil, code == 200, let tmp = tmp else {
                DispatchQueue.main.async {
                    self.state = .failed("Tải bản cập nhật thất bại: \(err?.localizedDescription ?? "HTTP \(code)")")
                }
                return
            }
            // Phải chuyển file ra khỏi vị trí tạm trước khi hàm này trả về.
            let work = FileManager.default.temporaryDirectory
                .appendingPathComponent("looppaste-update-\(UUID().uuidString)", isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
                let zip = work.appendingPathComponent("update.zip")
                try FileManager.default.moveItem(at: tmp, to: zip)
                DispatchQueue.main.async { self.install(zip: zip, work: work, store: store) }
            } catch {
                try? FileManager.default.removeItem(at: work)
                DispatchQueue.main.async { self.state = .failed("Không lưu được file tải về: \(error.localizedDescription)") }
            }
        }.resume()
    }

    private func install(zip: URL, work: URL, store: Store) {
        state = .installing
        let fm = FileManager.default
        let fail: (String) -> Void = { msg in
            try? fm.removeItem(at: work)
            self.state = .failed(msg)
        }
        let unzipDir = work.appendingPathComponent("x", isDirectory: true)
        guard run("/usr/bin/ditto", ["-x", "-k", zip.path, unzipDir.path]) == 0 else {
            return fail("Giải nén bản cập nhật thất bại.")
        }
        guard let newApp = findApp(in: unzipDir),
              Bundle(url: newApp)?.bundleIdentifier == Bundle.main.bundleIdentifier else {
            return fail("File cập nhật không chứa Loop Paste.app hợp lệ.")
        }
        let current = Bundle.main.bundleURL
        guard fm.isWritableFile(atPath: current.deletingLastPathComponent().path) else {
            return fail("Không có quyền ghi vào thư mục \(current.deletingLastPathComponent().path). Hãy chép app vào thư mục khác hoặc tải tay.")
        }
        _ = run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", newApp.path])

        // Script chờ app này thoát rồi thay thế và mở lại; sau đó tự xoá thư mục tạm.
        let script = """
        #!/bin/sh
        while /bin/kill -0 "$1" 2>/dev/null; do /bin/sleep 0.3; done
        /bin/rm -rf "$2.old"
        /bin/mv "$2" "$2.old" && /bin/mv "$3" "$2" && /bin/rm -rf "$2.old" || { [ -d "$2.old" ] && [ ! -d "$2" ] && /bin/mv "$2.old" "$2"; }
        /usr/bin/open "$2"
        /bin/rm -rf "$4"
        """
        let scriptURL = work.appendingPathComponent("apply.sh")
        do {
            try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        } catch {
            return fail("Không ghi được script cập nhật.")
        }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = [scriptURL.path, String(ProcessInfo.processInfo.processIdentifier),
                       current.path, newApp.path, work.path]
        do { try p.run() } catch { return fail("Không chạy được script cập nhật.") }

        if store.enabled { store.setEnabled(false) }
        store.saveNow()
        NSApp.terminate(nil)
    }

    private func findApp(in dir: URL) -> URL? {
        guard let e = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil,
                                                     options: [.skipsHiddenFiles]) else { return nil }
        for case let u as URL in e where u.pathExtension == "app" { return u }
        return nil
    }

    @discardableResult
    private func run(_ exe: String, _ args: [String]) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        do { try p.run() } catch { return -1 }
        p.waitUntilExit()
        return p.terminationStatus
    }
}
