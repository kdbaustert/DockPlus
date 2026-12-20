import AppKit
import QuickLookUI
import SwiftUI

/// A file from a stack's grid, previewed in the middle of the dock's screen. Not `QLPreviewPanel`:
/// that is not a non-activating panel, so giving it the keyboard would bring DockPlus forward, and
/// the grid closes when another app comes forward.
@MainActor
final class QuickLookPreview {
    private static let size = NSSize(width: 760, height: 560)

    /// Never key: the grid keeps the keyboard, and with it Space and Escape.
    private let panel = DockPopupPanel()
    private let host = FirstMouseHostingView(rootView: AnyView(EmptyView()))

    var isShown: Bool { panel.isVisible }

    init() {
        panel.contentView = host
    }

    func show(_ url: URL, within visible: NSRect) {
        let size = NSSize(
            width: min(Self.size.width, visible.width - 40), height: min(Self.size.height, visible.height - 40))
        host.rootView = AnyView(QuickLookCard(url: url).frame(width: size.width, height: size.height))
        panel.setFrame(
            NSRect(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2, width: size.width, height: size.height),
            display: true)
        panel.orderFrontRegardless()
    }

    func close() {
        panel.orderOut(nil)
        // Takes the preview down with it, so a film stops playing.
        host.rootView = AnyView(EmptyView())
    }

    func owns(_ event: NSEvent) -> Bool { event.window === panel }
}

private struct QuickLookCard: View {
    let url: URL

    var body: some View {
        VStack(spacing: 10) {
            Text(FileManager.default.displayName(atPath: url.path))
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
                .truncationMode(.middle)
            QuickLookContent(url: url)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .padding(12)
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
        .padding(4)
    }
}

private struct QuickLookContent: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> QLPreviewView {
        let view = QLPreviewView(frame: .zero, style: .normal)!
        view.autostarts = true
        return view
    }

    func updateNSView(_ view: QLPreviewView, context: Context) {
        view.previewItem = url as NSURL
    }

    static func dismantleNSView(_ view: QLPreviewView, coordinator: ()) {
        view.close()
    }
}
