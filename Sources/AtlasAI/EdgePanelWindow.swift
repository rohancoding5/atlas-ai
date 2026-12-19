import AppKit
import SwiftUI
import Combine

final class EdgePanelWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class HoverTrackingView: NSView {
    var isExpandedProvider: (() -> Bool)?
    var onHoverChange: ((Bool) -> Void)?

    private var didSetupTrackingAreas = false

    func setupTrackingAreas(bulgeRect: NSRect) {
        guard !didSetupTrackingAreas else { return }
        didSetupTrackingAreas = true
        addTrackingArea(NSTrackingArea(
            rect: bulgeRect,
            options: [.activeAlways, .mouseEnteredAndExited],
            owner: self,
            userInfo: ["region": "bulge"]
        ))
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.activeAlways, .mouseEnteredAndExited],
            owner: self,
            userInfo: ["region": "full"]
        ))
    }

    override func mouseEntered(with event: NSEvent) {
        guard matchesCurrentState(event) else { return }
        onHoverChange?(true)
    }

    override func mouseExited(with event: NSEvent) {
        guard matchesCurrentState(event) else { return }
        onHoverChange?(false)
    }

    private func matchesCurrentState(_ event: NSEvent) -> Bool {
        let region = event.trackingArea?.userInfo?["region"] as? String
        let expanded = isExpandedProvider?() ?? false
        return expanded ? region == "full" : region == "bulge"
    }
}

@MainActor
final class EdgePanelController {
    private var window: EdgePanelWindow!
    private(set) var bridge: AtlasBridge!
    private weak var glass: NSVisualEffectView?
    private var cancellable: AnyCancellable?
    let state: PanelState
    let vm: ChatViewModel
    let setup: SetupModel
    let onOpenSetup: () -> Void
    let onOpenSettings: () -> Void

    private let fixedSize = CGSize(width: Theme.bulgeWidth + Theme.panelWidth, height: Theme.panelHeight)
    private let collapsedBulgeHeight: CGFloat = 160

    init(state: PanelState, vm: ChatViewModel, setup: SetupModel,
         onOpenSetup: @escaping () -> Void, onOpenSettings: @escaping () -> Void) {
        self.state = state
        self.vm = vm
        self.setup = setup
        self.onOpenSetup = onOpenSetup
        self.onOpenSettings = onOpenSettings
    }

    func show() {
        guard let screen = Self.targetScreen() else { return }
        let frame = frameFor(size: fixedSize, screen: screen)

        let window = EdgePanelWindow(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear

        window.hasShadow = false
        window.level = .floating

        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        window.isReleasedWhenClosed = false

        let container = HoverTrackingView(frame: NSRect(origin: .zero, size: fixedSize))
        container.wantsLayer = true

        let glass = NSVisualEffectView(frame: NSRect(x: 12, y: 10, width: fixedSize.width - 24, height: fixedSize.height - 20))
        glass.material = .hudWindow
        glass.blendingMode = .behindWindow
        glass.state = .active
        glass.appearance = NSAppearance(named: .darkAqua)
        glass.wantsLayer = true
        glass.layer?.cornerRadius = 30
        glass.layer?.cornerCurve = .continuous
        glass.layer?.masksToBounds = true
        glass.alphaValue = 0
        container.addSubview(glass)
        self.glass = glass

        let bridge = AtlasBridge(vm: vm, state: state, setup: setup, frame: container.bounds)
        container.addSubview(bridge.webView)
        self.bridge = bridge

        let bulgeWidth = Theme.bulgeWidth
        let collapsedHeight = collapsedBulgeHeight
        let totalSize = fixedSize
        let bulgeRect = NSRect(
            x: totalSize.width - bulgeWidth,
            y: (totalSize.height - collapsedHeight) / 2,
            width: bulgeWidth,
            height: collapsedHeight
        )
        container.isExpandedProvider = { [weak state] in state?.isExpanded ?? false }
        container.onHoverChange = { [weak state] hovering in
            DebugLog.log("panel hover -> \(hovering)")
            state?.hoverChanged(hovering)
        }
        window.contentView = container
        container.setupTrackingAreas(bulgeRect: bulgeRect)

        self.window = window
        window.orderFrontRegardless()
        DebugLog.log("EdgePanel shown: screen=\(screen.frame) visibleFrame=\(screen.visibleFrame) windowFrame=\(window.frame) isVisible=\(window.isVisible) level=\(window.level.rawValue) screensCount=\(NSScreen.screens.count)")

        cancellable = state.$isExpanded.removeDuplicates().sink { [weak window, weak glass] expanded in
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = expanded ? 0.22 : 0.16
                glass?.animator().alphaValue = expanded ? 1 : 0
            }
            window?.ignoresMouseEvents = !expanded

            if !expanded, window?.isKeyWindow == true { window?.resignKey() }
        }
    }

    private static func targetScreen() -> NSScreen? {
        let mouseLocation = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouseLocation, $0.frame, false) } ?? NSScreen.main
    }

    private func frameFor(size: CGSize, screen: NSScreen) -> NSRect {
        let visible = screen.visibleFrame
        let x = visible.maxX - size.width
        let y = visible.midY - size.height / 2
        return NSRect(x: x, y: y, width: size.width, height: size.height)
    }
}
