import AppKit
import SwiftUI
import MapKit

@MainActor
final class MapWindowController {
    private var window: NSWindow?

    func show(place: String, completion: ((Bool) -> Void)? = nil) {
        Task {
            let placemark = try? await CLGeocoder().geocodeAddressString(place).first
            guard let coordinate = placemark?.location?.coordinate else {
                DebugLog.log("map: couldn't geocode \"\(place)\"")
                completion?(false)
                return
            }

            let title = [placemark?.locality ?? placemark?.name, placemark?.country]
                .compactMap { $0 }.joined(separator: ", ")
            present(placeName: title.isEmpty ? place : title, coordinate: coordinate)
            completion?(true)
        }
    }

    private func present(placeName: String, coordinate: CLLocationCoordinate2D) {
        guard let screen = Self.targetScreen() else { return }
        let size = CGSize(width: 980, height: 680)
        let visible = screen.visibleFrame
        let frame = NSRect(
            x: visible.midX - size.width / 2,
            y: visible.midY - size.height / 2,
            width: size.width,
            height: size.height
        )

        let w: NSWindow
        if let existing = window {
            w = existing
        } else {
            w = EdgePanelWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
            w.isOpaque = false
            w.backgroundColor = .clear

            w.hasShadow = false
            w.level = .floating
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            w.isReleasedWhenClosed = false
            window = w
        }

        let view = MapWindowView(placeName: placeName, coordinate: coordinate) { [weak self] in
            self?.close()
        }
        w.contentView = NSHostingView(rootView: view)
        w.setFrame(frame, display: true)
        w.alphaValue = 0
        w.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.25
            w.animator().alphaValue = 1
        }
    }

    func close() {
        guard let w = window else { return }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.2
            w.animator().alphaValue = 0
        } completionHandler: {
            Task { @MainActor in w.orderOut(nil) }
        }
    }

    private static func targetScreen() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
    }
}
