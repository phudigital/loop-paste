import SwiftUI
import AppKit

/// Bảng cảnh báo nổi ở giữa phía trên màn hình (màn hình có con trỏ chuột).
/// Không lấy focus của app đang dán, tự ẩn sau vài giây; bấm vào để ẩn ngay.
final class AlertHUD {
    static let shared = AlertHUD()
    private var panel: NSPanel?
    private var hideWork: DispatchWorkItem?

    func show(title: String, subtitle: String, sound: Bool, seconds: TimeInterval = 4) {
        if sound { NSSound(named: NSSound.Name("Glass"))?.play() }
        let host = NSHostingView(rootView: HUDView(title: title, subtitle: subtitle) { [weak self] in self?.hide() })
        host.frame.size = host.fittingSize

        let p = panel ?? makePanel()
        panel = p
        p.contentView = host
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        if let vf = screen?.visibleFrame {
            p.setFrame(NSRect(x: vf.midX - host.fittingSize.width / 2, y: vf.maxY - host.fittingSize.height - 24,
                              width: host.fittingSize.width, height: host.fittingSize.height), display: true)
        }
        p.alphaValue = 1
        p.orderFrontRegardless()

        hideWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.hide() }
        hideWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: w)
    }

    func hide() {
        guard let p = panel else { return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.3
            p.animator().alphaValue = 0
        }, completionHandler: { if p.alphaValue < 0.01 { p.orderOut(nil) } })
    }

    private func makePanel() -> NSPanel {
        let p = NSPanel(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: true)
        p.isFloatingPanel = true
        p.level = .statusBar
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = true
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        return p
    }
}

private struct HUDView: View {
    let title: String
    let subtitle: String
    let onTap: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "bell.badge.fill").font(.system(size: 26)).foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 17, weight: .bold))
                Text(subtitle).font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.orange.opacity(0.6), lineWidth: 1.5))
        .padding(8)
        .fixedSize()
        .onTapGesture(perform: onTap)
    }
}
