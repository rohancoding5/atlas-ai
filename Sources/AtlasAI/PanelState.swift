import Foundation
import SwiftUI

@MainActor
final class PanelState: ObservableObject {
    @Published var isExpanded = false

    var isPinned = false {
        didSet {
            guard oldValue != isPinned else { return }
            if isPinned {
                collapseTask?.cancel()
            } else if isExpanded && !isHovering {
                scheduleCollapse(after: 5)
            }
        }
    }

    private var holds = Set<String>()

    func setHold(_ key: String, _ on: Bool) {
        let was = !holds.isEmpty
        if on { holds.insert(key) } else { holds.remove(key) }
        if was && holds.isEmpty && isExpanded && !isHovering && !isPinned { scheduleCollapse(after: 2) }
        if !holds.isEmpty { collapseTask?.cancel() }
    }

    private var isHovering = false
    private var collapseTask: Task<Void, Never>?

    func hoverChanged(_ hovering: Bool) {
        guard isHovering != hovering else { return }
        isHovering = hovering
        collapseTask?.cancel()
        if hovering {
            if !isExpanded { withAnimation(Theme.spring) { isExpanded = true } }
        } else if !isPinned && holds.isEmpty {
            scheduleCollapse(after: 0.5)
        }
    }

    func peek() {
        collapseTask?.cancel()
        if !isExpanded { withAnimation(Theme.spring) { isExpanded = true } }
        if !isHovering && !isPinned && holds.isEmpty { scheduleCollapse(after: 8) }
    }

    func collapseNow() {
        collapseTask?.cancel()
        isHovering = false
        if isExpanded { withAnimation(Theme.spring) { isExpanded = false } }
    }

    private func scheduleCollapse(after seconds: Double) {
        collapseTask?.cancel()
        collapseTask = Task {
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled, !isHovering, !isPinned, holds.isEmpty else { return }
            withAnimation(Theme.spring) { isExpanded = false }
        }
    }
}
