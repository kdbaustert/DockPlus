import AppKit
import Carbon.HIToolbox

/// The key combination that shows the dock from anywhere. A short list instead of a recorder, so
/// every choice is known to leave macOS's own shortcuts alone (⌥⌘D, the obvious one, is the macOS
/// Dock's).
enum DockShortcut: String, CaseIterable {
    case off, controlOptionD, controlOptionCommandD, optionSpace

    var title: String {
        switch self {
        case .off: "Off"
        case .controlOptionD: "⌃⌥D"
        case .controlOptionCommandD: "⌃⌥⌘D"
        case .optionSpace: "⌥Space"
        }
    }

    var key: HotKey? {
        switch self {
        case .off: nil
        case .controlOptionD: HotKey(code: kVK_ANSI_D, modifiers: controlKey | optionKey)
        case .controlOptionCommandD: HotKey(code: kVK_ANSI_D, modifiers: controlKey | optionKey | cmdKey)
        case .optionSpace: HotKey(code: kVK_Space, modifiers: optionKey)
        }
    }
}

struct HotKey: Hashable {
    let code: Int
    /// Carbon's masks, not AppKit's.
    let modifiers: Int
}

/// System-wide key combinations, through Carbon: still the only way to take a key without asking for
/// Input Monitoring, and the key never reaches the app in front.
@MainActor
final class HotKeys {
    private static let signature: OSType = 0x444B_504C // "DKPL"

    private var actions: [UInt32: () -> Void] = [:]
    private var registered: [UInt32: EventHotKeyRef] = [:]
    private var nextID: UInt32 = 1
    private var handler: EventHandlerRef?

    init() {
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        // Delivered on the main thread, by the application's own event loop. `self` is never
        // released: AppDelegate's launcher keeps it until DockPlus quits.
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            GetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                MemoryLayout<EventHotKeyID>.size, nil, &id)
            let pressed = id.id
            let hotKeys = Unmanaged<HotKeys>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { hotKeys.actions[pressed]?() }
            return noErr
        }, 1, &pressed, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    /// The id to unregister it by; nil when macOS refuses the key.
    func register(_ key: HotKey, action: @escaping () -> Void) -> UInt32? {
        let id = nextID
        nextID += 1
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            UInt32(key.code), UInt32(key.modifiers), EventHotKeyID(signature: Self.signature, id: id),
            GetApplicationEventTarget(), 0, &ref)
        guard status == noErr, let ref else {
            NSLog("DockPlus: could not register hot key %d with modifiers %d: %d", key.code, key.modifiers, status)
            return nil
        }
        actions[id] = action
        registered[id] = ref
        return id
    }

    func unregister(_ id: UInt32) {
        actions[id] = nil
        if let ref = registered.removeValue(forKey: id) { UnregisterEventHotKey(ref) }
    }
}

/// Opening a pinned app from the keyboard: the shortcut shows the dock with its first nine pinned
/// apps numbered, and the number opens one.
@MainActor
final class KeyboardLauncher {
    /// The digits are taken from every app while the numbers show, so not for long.
    private static let timeout: TimeInterval = 5
    /// By position on the keyboard, not by character: where the digits need Shift (a French layout)
    /// the same keys work without it.
    private static let digits = [
        kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9,
    ]

    private let model: DockModel
    private let settings: DockSettings
    private let hotKeys = HotKeys()
    private let target: () -> DockController?
    private var shortcutID: UInt32?
    private var keysWhileShown: [UInt32] = []
    private var shown: DockController?
    private var timer: Timer?

    /// `target` is the dock to show: the one on the pointer's display.
    init(model: DockModel, settings: DockSettings, target: @escaping () -> DockController?) {
        self.model = model
        self.settings = settings
        self.target = target
        registerShortcut()
        observeContinuously(ownedBy: self) { [settings] in
            _ = settings.dockShortcut
        } onChange: { [weak self] in
            self?.registerShortcut()
        }
    }

    private func registerShortcut() {
        dismiss()
        if let shortcutID { hotKeys.unregister(shortcutID) }
        shortcutID = settings.dockShortcut.key.flatMap { key in
            hotKeys.register(key) { [weak self] in self?.toggle() }
        }
    }

    private func toggle() {
        if shown == nil { show() } else { dismiss() }
    }

    func show() {
        dismiss()
        // Not where the dock cannot be seen, behind a full-screen app: the digits would go missing
        // from what is being typed with nothing on screen to say why.
        guard let dock = target(), dock.showNumbers() else { return }
        shown = dock
        takeKeys()
        let timer = Timer(timeInterval: Self.timeout, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.dismiss() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func takeKeys() {
        // With the shortcut's modifiers too, for a number pressed before they are let go.
        let held = settings.dockShortcut.key?.modifiers ?? 0
        for (index, code) in Self.digits.enumerated() {
            for modifiers in [0, held] {
                takeKey(HotKey(code: code, modifiers: modifiers)) { [weak self] in self?.open(number: index + 1) }
            }
        }
        takeKey(HotKey(code: kVK_Escape, modifiers: 0)) { [weak self] in self?.dismiss() }
    }

    private func takeKey(_ key: HotKey, action: @escaping () -> Void) {
        if let id = hotKeys.register(key, action: action) { keysWhileShown.append(id) }
    }

    private func open(number: Int) {
        dismiss()
        let numbered = DockModel.numberedItems(model.items)
        if let item = model.items.first(where: { numbered[$0.id] == number }) { model.click(item, modifiers: []) }
    }

    /// Also for a dock about to be torn down, which would leave the digits taken with no numbers up.
    func dismiss() {
        timer?.invalidate()
        timer = nil
        for id in keysWhileShown { hotKeys.unregister(id) }
        keysWhileShown = []
        shown?.hideNumbers()
        shown = nil
    }
}

extension DockModel {
    /// The number that opens each of the first nine pinned apps, by item id. Pure, for the tests.
    nonisolated static func numberedItems(_ items: [DockItem]) -> [String: Int] {
        let pinned = items.filter { $0.kind == .app && $0.isPinned }.prefix(9)
        return Dictionary(uniqueKeysWithValues: zip(pinned.map(\.id), 1...9))
    }
}
