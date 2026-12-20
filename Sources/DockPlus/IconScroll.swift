import AppKit

/// Turns scrolling over an icon into single steps through its app's windows.
struct ScrollSteps {
    /// How far two fingers travel for one step. A wheel reports lines, not points, and steps once a
    /// notch however far macOS's acceleration says the notch went.
    static let pointsPerStep: CGFloat = 30
    /// Raising a window takes the window server a moment, and the next step starts from whichever
    /// window is in front: any faster and it would start from the old one.
    static let minimumInterval: TimeInterval = 0.2

    private var travelled: CGFloat = 0
    private var steppedAt: TimeInterval = -.infinity

    /// 1 for the next window, -1 for the one before, 0 for not yet.
    mutating func step(delta: CGFloat, isPrecise: Bool, at time: TimeInterval) -> Int {
        guard time - steppedAt >= Self.minimumInterval else { return 0 }
        travelled = isPrecise ? travelled + delta : delta
        guard travelled != 0, !isPrecise || abs(travelled) >= Self.pointsPerStep else { return 0 }
        let step = travelled < 0 ? 1 : -1
        travelled = 0
        steppedAt = time
        return step
    }

    /// Fingers down again, or on to another icon: what was left over belongs to the last one.
    mutating func restart() { travelled = 0 }
}

extension DockModel {
    /// Brings forward the running app's next window on this Desktop, or the one before it. An app
    /// that isn't in front only comes forward, with the window it already had on top.
    func stepThroughWindows(of item: DockItem, by step: Int) {
        guard let pid = item.pid, WindowActions.requestAccessibilityOnce() else { return }
        let isFrontmost = pid == NSWorkspace.shared.frontmostApplication?.processIdentifier
        Self.axQueue.async {
            // Accessibility's list is what tells a document window from an app's helper windows; the
            // window server's is the one in front-to-back order.
            let standard = Set(Self.menuWindows(of: pid).map(\.id))
            let onScreen = WindowActions.onScreenWindows(of: pid).filter(standard.contains)
            guard let next = Self.window(after: onScreen, by: step, isFrontmost: isFrontmost) else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { WindowActions.raise(next, pid: pid) }
            }
        }
    }

    /// The window to raise, given the app's windows front to back; nil when there is nowhere to go.
    /// Stepped through by id, not by depth: raising one reorders them, and the next step would go
    /// straight back to the window just left. Pure, for the tests.
    nonisolated static func window(after frontToBack: [CGWindowID], by step: Int, isFrontmost: Bool) -> CGWindowID? {
        guard let front = frontToBack.first else { return nil }
        guard isFrontmost else { return front }
        let ordered = frontToBack.sorted()
        guard ordered.count > 1, let index = ordered.firstIndex(of: front) else { return nil }
        return ordered[(index + step + ordered.count) % ordered.count]
    }

    /// A middle click: a new window in a running app. One that isn't running just opens, which
    /// brings up its first.
    func openNewWindow(of item: DockItem) {
        if item.isRunning, let pid = item.pid {
            WindowActions.openNewWindow(pid: pid)
        } else {
            open(item)
        }
    }
}
