import AppKit
import SwiftUI

/// The window-preview panel: rest the pointer on a running app and, after the configured delay,
/// thumbnails of its windows appear beside the dock. Fed by `DockController.tick`, which already
/// knows where the pointer is and which item it is over.
@MainActor
final class PreviewController {
    /// How long the pointer may be between the bar and the panel before the panel gives up. The gap
    /// is real: the name labels sit in it.
    private static let leaveGrace: TimeInterval = 0.35
    /// Switching between icons while the panel is already up ignores most of the dwell — as the
    /// Windows taskbar does, where only the first preview waits.
    private static let switchDelay: TimeInterval = 0.1
    fileprivate static let thumbHeight: CGFloat = 175
    fileprivate static let thumbWidth: CGFloat = 280

    private let settings: DockSettings
    private let panel = DockPopupPanel()
    private let host = FirstMouseHostingView(rootView: AnyView(EmptyView()))

    private var shownItemID: String?
    private var hoverItemID: String?
    /// The hovered item whose capture came back with nothing. Resting on it must not re-run the
    /// whole ScreenCaptureKit + AX + Spaces lookup every dwell period — Finder with no windows did.
    private var emptyItemID: String?
    private var hoverStart: Date?
    private var leftAt: Date?
    private var captureTask: Task<Void, Never>?
    private var refreshTimer: Timer?
    private var pointerInPanel = false
    /// The last CPU and memory reading of the shown app; the next one is measured against it.
    private var lastUsage: ProcessUsage.Sample?
    /// The screen this dock lives on — where the panel must stay, whichever screen is "first".
    private weak var clampScreen: NSScreen?

    /// While the pointer is in the panel, the dock must not auto-hide under it.
    var keepsDockShown: Bool { panel.isVisible && pointerInPanel }
    /// Up, or on its way up: either way the dwell and the leave grace still run on the pointer ticks.
    var isActive: Bool { panel.isVisible || captureTask != nil || hoverStart != nil }

    init(settings: DockSettings) {
        self.settings = settings
        panel.contentView = host
    }

    /// One pointer tick. `center` is the hovered item's along-axis centre within the strip.
    func update(
        hovered: DockItem?, center: CGFloat?, mouse: NSPoint,
        dockFrame: NSRect, edge: DockEdge, barReach: CGFloat, isDockHidden: Bool,
        screen: NSScreen? = nil
    ) {
        clampScreen = screen
        guard settings.showsWindowPreviews, !isDockHidden else {
            hide()
            return
        }
        pointerInPanel = panel.isVisible && panel.frame.insetBy(dx: -8, dy: -8).contains(mouse)

        let eligible = hovered.flatMap { item -> DockItem? in
            item.kind == .app && item.isRunning && item.pid != nil ? item : nil
        }
        if let item = eligible, let center {
            leftAt = nil
            if item.id == shownItemID || item.id == emptyItemID { return }
            if item.id != hoverItemID {
                hoverItemID = item.id
                hoverStart = Date()
                emptyItemID = nil
            }
            let dwell = panel.isVisible ? min(settings.previewDelay, Self.switchDelay) : settings.previewDelay
            if let start = hoverStart, Date().timeIntervalSince(start) >= dwell {
                show(item, at: DockAnchor(center: center, dockFrame: dockFrame, edge: edge, barReach: barReach))
            }
        } else if pointerInPanel {
            leftAt = nil
        } else if panel.isVisible || captureTask != nil {
            // Not over an icon and not in the panel: a grace period covers the walk across the gap.
            if let left = leftAt {
                if Date().timeIntervalSince(left) > Self.leaveGrace { hide() }
            } else {
                leftAt = Date()
            }
        } else {
            hoverItemID = nil
            emptyItemID = nil
            hoverStart = nil
        }
    }

    func hide() {
        refreshTimer?.invalidate()
        refreshTimer = nil
        captureTask?.cancel()
        captureTask = nil
        shownItemID = nil
        hoverItemID = nil
        emptyItemID = nil
        hoverStart = nil
        leftAt = nil
        pointerInPanel = false
        lastUsage = nil
        orderOutPanel()
    }

    private func orderOutPanel() {
        guard panel.isVisible else { return }
        panel.orderOut(nil)
        // The thumbnails are the panel's biggest allocation; a dismissed panel keeps none.
        host.rootView = AnyView(EmptyView())
    }

    private func show(_ item: DockItem, at anchor: DockAnchor) {
        guard let pid = item.pid else { return }
        shownItemID = item.id

        guard WindowCapture.canCapture else {
            // The system prompt the first time; the pointer to Settings each time after.
            WindowCapture.askForPermissionOnce()
            if !WindowCapture.canCapture {
                present({ _ in PermissionStrip() }, at: anchor)
            }
            return
        }

        captureTask?.cancel()
        let scale = clampScreen?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 1
        // On a live refresh this is the last refresh's reading; on a first show, the capture's own
        // length is the only span there is to measure CPU over.
        let usageBefore = lastUsage?.pid == pid ? lastUsage : ProcessUsage.sample(pid)
        captureTask = Task { [weak self] in
            let result = await WindowCapture.thumbnails(pid: pid, maxHeight: Self.thumbHeight, scale: scale)
            guard let self, !Task.isCancelled, shownItemID == item.id else { return }
            captureTask = nil
            let usage = ProcessUsage.sample(pid)
            lastUsage = usage
            let thumbs = onThisDisplay(result ?? [])
            guard !thumbs.isEmpty else {
                // Running, but nothing to show — a windowless agent, every capture came up blank, a
                // capture failed (nil from `thumbnails`; see below), or every window is on another
                // display's dock.
                // Not `hide()`: that forgets the hover, and the next dwell would capture again.
                // The refresh timer goes, though: with the panel down it has nothing to refresh.
                refreshTimer?.invalidate()
                refreshTimer = nil
                // So does the reading: kept, the next show of this app would measure its CPU over
                // the whole time the panel was down.
                lastUsage = nil
                // A capture that failed is not remembered as empty: with the dwell cleared instead,
                // resting here does not retry (it would fail again, and log, every period), but
                // moving off and back does.
                if result == nil { hoverStart = nil } else { emptyItemID = item.id }
                shownItemID = nil
                leftAt = nil
                orderOutPanel()
                return
            }
            let actions = PreviewActions(
                raise: { [weak self] id in
                    WindowActions.raise(id, pid: pid)
                    self?.hide()
                },
                close: { [weak self] id in
                    WindowActions.close(id, pid: pid)
                    // The window needs a moment to go; then what is left is re-captured.
                    Task { [weak self] in
                        try? await Task.sleep(for: .milliseconds(450))
                        guard let self, shownItemID == item.id else { return }
                        shownItemID = nil
                        show(item, at: anchor)
                    }
                },
                minimize: { id in WindowActions.minimize(id, pid: pid) },
                toggleFullScreen: { [weak self] id in
                    WindowActions.toggleFullScreen(id, pid: pid)
                    self?.hide()
                },
                snap: { [weak self] thumb, snap in
                    WindowActions.snap(thumb, pid: pid, to: snap)
                    self?.hide()
                },
                openNewWindow: { [weak self] in
                    WindowActions.openNewWindow(pid: pid)
                    self?.hide()
                },
                quit: { [weak self] in
                    NSRunningApplication(processIdentifier: pid)?.terminate()
                    self?.hide()
                })
            let header = thumbs.count > 1
                ? PreviewHeader(
                    icon: NSRunningApplication(processIdentifier: pid)?.icon,
                    cpuPercent: usageBefore.flatMap { before in usage.flatMap { ProcessUsage.cpuPercent(from: before, to: $0) } },
                    memory: usage?.footprint)
                : nil
            present({ width in
                PreviewStrip(
                    appName: item.name, header: header, thumbs: thumbs,
                    showsControls: settings.previewShowsControls, width: width, actions: actions)
            }, at: anchor)
            startRefresh(item, at: anchor)
        }
    }

    /// Every thumbnail, unless each display's dock is to show only its own screen's windows. After
    /// the capture rather than before, from the frames that come back with it: filtering first would
    /// need the screen threaded into WindowCapture, to save only the other screens' captures.
    private func onThisDisplay(_ thumbs: [WindowThumb]) -> [WindowThumb] {
        guard settings.previewsShowOnlyThisDisplay, settings.displayMode == .all,
              let displayID = clampScreen?.displayID
        else { return thumbs }
        let display = CGDisplayBounds(displayID)
        return thumbs.filter { Self.isMostlyOn($0.frame, display: display) }
    }

    /// Whether more than half of `frame` lies on `display`, both in window-server coordinates (which
    /// is what `CGDisplayBounds` and ScreenCaptureKit's frames share). More than half, so a window
    /// straddling two screens shows on at most one dock — the one whose screen holds most of it.
    nonisolated static func isMostlyOn(_ frame: CGRect, display: CGRect) -> Bool {
        let area = frame.width * frame.height
        guard area > 0 else { return false }
        let overlap = frame.intersection(display)
        return !overlap.isNull && overlap.width * overlap.height > area / 2
    }

    /// "Live" previews: the open panel re-captures on a beat. Fresh screenshots rather than a video
    /// stream — a stream per window needs lifecycle the panel does not, and at this cadence the eye
    /// reads stills as live for anything but full-motion video.
    private func startRefresh(_ item: DockItem, at anchor: DockAnchor) {
        refreshTimer?.invalidate()
        refreshTimer = nil
        guard settings.livePreviews else { return }
        let timer = Timer(timeInterval: 0.6, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                // Live previews turned off while the panel is up: stop now, not at the next hide.
                guard self.settings.livePreviews else {
                    self.refreshTimer?.invalidate()
                    self.refreshTimer = nil
                    return
                }
                guard self.panel.isVisible, self.shownItemID == item.id, self.captureTask == nil else { return }
                self.shownItemID = nil  // let show() run again for the same item
                self.show(item, at: anchor)
            }
        }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        refreshTimer = timer
    }

    /// `make` is given the width to fit, nil for the view's own. Both are the same view type, so a
    /// strip that has to narrow is updated in place; swapping the root for a wrapper tore it down
    /// twice on every live refresh.
    private func present(_ make: (CGFloat?) -> some View, at anchor: DockAnchor) {
        host.rootView = AnyView(make(nil))
        let visible = (clampScreen ?? NSScreen.screens.first)?.visibleFrame
        var size = host.fittingSize
        // Enough windows outgrow the screen, and a panel wider than `visible` slid its left edge
        // off it. The thumbnails are flexible, so a narrower panel shrinks them to fit instead —
        // and, narrower, they are shorter: measured again at that width, or the strip sat centred
        // in a panel as tall as the full-width one, with a gap under it.
        if let visible, case let room = anchor.maxWidth(within: visible), size.width > room {
            host.rootView = AnyView(make(room))
            size = NSSize(width: room, height: host.fittingSize.height)
        }
        panel.setFrame(anchor.frame(for: size, within: visible), display: true)
        panel.orderFrontRegardless()
    }
}

/// What the preview's thumbnails and buttons do, each already bound to the app.
private struct PreviewActions {
    let raise: (CGWindowID) -> Void
    let close: (CGWindowID) -> Void
    let minimize: (CGWindowID) -> Void
    let toggleFullScreen: (CGWindowID) -> Void
    let snap: (WindowThumb, WindowSnap) -> Void
    let openNewWindow: () -> Void
    let quit: () -> Void
}

/// The app line above the cards, shown when the app has more than one window.
private struct PreviewHeader {
    let icon: NSImage?
    /// Nil when there was no earlier reading to measure against.
    let cpuPercent: Double?
    let memory: UInt64?
}

/// The strip of window cards. Click one to jump to that window; with controls on, each card has a
/// pill of window buttons and a pill with the window's title above its thumbnail.
private struct PreviewStrip: View {
    let appName: String
    let header: PreviewHeader?
    let thumbs: [WindowThumb]
    let showsControls: Bool
    /// Narrower than the strip's own width when there are more windows than fit.
    let width: CGFloat?
    let actions: PreviewActions

    @State private var hoveredID: CGWindowID?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let header {
                headerRow(header)
            }
            cards
        }
        .padding(10)
        // The dock bar's glass, so the panel reads as part of the dock. 25 pt: the cards' 15 pt
        // corners plus the 10 pt around them, so the two curves run parallel.
        .glassEffect(.clear, in: .rect(cornerRadius: 25))
        .padding(4)
        .frame(width: width)
    }

    private func headerRow(_ header: PreviewHeader) -> some View {
        HStack(spacing: 8) {
            if let icon = header.icon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 18, height: 18)
            }
            Text(appName)
                .font(.system(size: 13, weight: .bold))
            Group {
                if let cpu = header.cpuPercent {
                    Text("CPU \(Int(cpu.rounded()))%")
                }
                if let memory = header.memory {
                    Text("RAM \(ByteCountFormatter.string(fromByteCount: Int64(memory), countStyle: .memory))")
                }
            }
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .monospacedDigit()
        }
        .lineLimit(1)
        .padding(.horizontal, 4)
    }

    private var cards: some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(thumbs) { thumb in
                let isHovered = hoveredID == thumb.id
                // One card per window: the button and title pills on top, the thumbnail under them.
                VStack(spacing: 6) {
                    if showsControls {
                        // With several windows, only the card under the pointer has its colours.
                        toolbar(for: thumb, isActive: isHovered || thumbs.count == 1)
                    }
                    Image(decorative: thumb.image, scale: thumb.scale)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: PreviewController.thumbWidth, maxHeight: PreviewController.thumbHeight)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(.primary.opacity(0.15), lineWidth: 0.5))
                        // A window narrower than the pills sits centred under them.
                        .frame(maxWidth: .infinity)
                }
                // Every card as tall as the tallest, its pills at the top: the HStack's fixed
                // height below is that tallest card's.
                .frame(maxHeight: .infinity, alignment: .top)
                .padding(6)
                // Glass on the panel's glass, which draws its own edge; the accent on hover.
                .glassEffect(
                    isHovered ? .clear.tint(.accentColor.opacity(0.25)) : .clear,
                    in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .strokeBorder(isHovered ? Color.accentColor : .clear, lineWidth: 2))
                // The card's own cap. Without it a long window title is what sizes the card: the
                // Text's one-line ideal width is the whole title, and nothing above narrows it.
                .frame(maxWidth: PreviewController.thumbWidth + 12)
                .contentShape(Rectangle())
                .onHover { hovering in
                    withAnimation(.easeOut(duration: 0.12)) {
                        if hovering {
                            hoveredID = thumb.id
                        } else if hoveredID == thumb.id {
                            hoveredID = nil
                        }
                    }
                }
                .onTapGesture { actions.raise(thumb.id) }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(thumb.title)
                .accessibilityAddTraits(.isButton)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func toolbar(for thumb: WindowThumb, isActive: Bool) -> some View {
        HStack(spacing: 15) {
            HStack(spacing: 8) {
                WindowButton(symbol: "power", tint: Color(red: 0.89, green: 0.29, blue: 0.47), label: "Quit \(appName)", action: actions.quit)
                WindowButton(symbol: "xmark", tint: Color(red: 0.93, green: 0.33, blue: 0.29), label: "Close \(thumb.title)") {
                    actions.close(thumb.id)
                }
                .disabled(!thumb.isReachable)
                WindowButton(symbol: "minus", tint: Color(red: 0.96, green: 0.78, blue: 0.27), label: "Minimize \(thumb.title)") {
                    actions.minimize(thumb.id)
                }
                .disabled(!thumb.isReachable)
                WindowButton(
                    symbol: "arrow.up.left.and.arrow.down.right", tint: Color(red: 0.33, green: 0.77, blue: 0.36),
                    label: "Full Screen \(thumb.title)"
                ) {
                    actions.toggleFullScreen(thumb.id)
                }
                snapButton(.leftHalf, symbol: "rectangle.lefthalf.filled", label: "Left Half", for: thumb)
                snapButton(.rightHalf, symbol: "rectangle.righthalf.filled", label: "Right Half", for: thumb)
                snapButton(.fill, symbol: "rectangle.fill", label: "Fill Screen", for: thumb)
                WindowButton(symbol: "plus", tint: Color(red: 0.53, green: 0.67, blue: 0.97), label: "New \(appName) Window", action: actions.openNewWindow)
            }
            .saturation(isActive ? 1 : 0)
            .opacity(isActive ? 1 : 0.5)
            .padding(.horizontal, 9)
            .frame(height: 24)
            .glassEffect(.clear, in: .capsule)
            Text(thumb.title)
                .font(.system(size: 12, weight: .bold))
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
                .glassEffect(.clear, in: .capsule)
        }
    }

    private func snapButton(_ snap: WindowSnap, symbol: String, label: String, for thumb: WindowThumb) -> some View {
        WindowButton(symbol: symbol, tint: Color(red: 0.36, green: 0.75, blue: 0.76), label: "\(label) \(thumb.title)") {
            actions.snap(thumb, snap)
        }
        .disabled(!thumb.isReachable)
    }
}

/// One round, coloured button in a preview's controls pill, drawn like a window's traffic lights.
private struct WindowButton: View {
    let symbol: String
    let tint: Color
    let label: String
    let action: () -> Void

    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        // A disabled button still hears the pointer; it stays grey and does not light up.
        let isLit = isHovered && isEnabled
        Button(action: action) {
            // The glyph and rim are the button's own colour, darkened, as on a window's traffic lights.
            Image(systemName: symbol)
                .font(.system(size: 7, weight: .heavy))
                .foregroundStyle(tint.mix(with: .black, by: isLit ? 0.7 : 0.55))
                .frame(width: 13, height: 13)
                .background(tint.gradient, in: .circle)
                .overlay(Circle().strokeBorder(tint.mix(with: .black, by: 0.3), lineWidth: 0.5))
                .brightness(isLit ? 0.12 : 0)
                .scaleEffect(isLit ? 1.2 : 1)
                .shadow(color: tint.opacity(isLit ? 0.6 : 0), radius: 4)
                .saturation(isEnabled ? 1 : 0)
                .opacity(isEnabled ? 1 : 0.4)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) { isHovered = hovering }
        }
        .help(label)
        .accessibilityLabel(label)
    }
}

/// Shown instead of thumbnails while Screen Recording is not granted.
private struct PermissionStrip: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Window previews need Screen Recording")
                .font(.system(size: 12, weight: .semibold))
            Text("Grant it to DockPlus in System Settings, then relaunch DockPlus.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Button("Open System Settings…") {
                NSWorkspace.shared.openPrivacyPane("ScreenCapture")
            }
        }
        .padding(12)
        .glassEffect(.clear, in: .rect(cornerRadius: 16))
        .padding(4)
    }
}
