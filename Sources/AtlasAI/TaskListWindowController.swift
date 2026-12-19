import AppKit
import SwiftUI

@MainActor
final class TaskListWindowController {
    private var window: NSWindow?
    let store = TaskStore()

    var onShow: (() -> Void)?

    func show() {
        if let onShow { onShow(); return }
        if let window {
            window.orderFrontRegardless()
            return
        }
        guard let screen = NSScreen.main else { return }
        let size = CGSize(width: 320, height: 440)
        let visible = screen.visibleFrame
        let frame = NSRect(
            x: visible.maxX - size.width - 60,
            y: visible.midY - size.height / 2,
            width: size.width,
            height: size.height
        )
        let w = EdgePanelWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = true
        w.level = .floating
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        w.isReleasedWhenClosed = false

        let view = TaskListWindowView(store: store) { [weak self] in
            self?.hide()
        }
        w.contentView = NSHostingView(rootView: view)
        w.alphaValue = 0
        window = w
        w.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.2
            w.animator().alphaValue = 1
        }
    }

    private func hide() {
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            window?.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            self?.window?.orderOut(nil)
        }
    }
}
