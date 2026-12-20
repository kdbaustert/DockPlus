import AppIntents
import AppKit

// The actions DockPlus offers in Shortcuts, Spotlight and Siri. They run inside DockPlus, launched
// in the background if it isn't running. `build.sh` extracts them into the bundle, and without that
// macOS never lists them.

struct ShowDockIntent: AppIntent {
    static let title: LocalizedStringResource = "Show Dock"
    static let description = IntentDescription(
        "Slides the dock out with its pinned apps numbered. Press 1 to 9 to open one.")

    @MainActor
    func perform() async throws -> some IntentResult {
        (NSApp.delegate as? AppDelegate)?.showDock()
        return .result()
    }
}

struct SetKeepAwakeIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Keep Awake"
    static let description = IntentDescription("Stops your Mac and its display from sleeping, or lets them sleep again.")

    @Parameter(title: "Keep Awake", default: true) var isOn: Bool
    @Parameter(title: "Minutes", description: "Leave empty to stay awake until you turn it off.", inclusiveRange: (1, 1440))
    var minutes: Int?

    static var parameterSummary: some ParameterSummary {
        When(\.$isOn, .equalTo, true) {
            Summary("Turn Keep Awake \(\.$isOn)") { \.$minutes }
        } otherwise: {
            Summary("Turn Keep Awake \(\.$isOn)")
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard isOn else {
            WidgetsModel.shared.stopKeepingAwake()
            return .result()
        }
        // Off the bar, nothing would show that the Mac is being kept awake, so the widget doesn't
        // run there; see `configureKeepAwake`.
        guard DockSettings.shared.showsKeepAwake, WidgetsModel.shared.widgetsOnBar else { throw DockIntentError.keepAwakeWidgetOff }
        WidgetsModel.shared.startKeepingAwake(for: minutes.map { TimeInterval($0 * 60) })
        return .result()
    }
}

struct SetAutoHideIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Dock Auto-Hide"
    static let description = IntentDescription("Turns automatic hiding of the dock on or off.")

    @Parameter(title: "Auto-Hide", default: true) var isOn: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Turn dock auto-hide \(\.$isOn)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        DockSettings.shared.autoHides = isOn
        return .result()
    }
}

struct SetDisplayModeIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Dock Display"
    static let description = IntentDescription("Chooses which display the dock is on.")

    @Parameter(title: "Display") var mode: DisplayMode

    static var parameterSummary: some ParameterSummary {
        Summary("Show the dock on \(\.$mode)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        DockSettings.shared.displayMode = mode
        return .result()
    }
}

extension DisplayMode: AppEnum {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Display"
    static let caseDisplayRepresentations: [DisplayMode: DisplayRepresentation] = [
        .followPointer: "the display with the pointer",
        .primary: "the primary display",
        .specific: "the display chosen in Settings",
        .all: "every display",
    ]
}

enum DockIntentError: Error, CustomLocalizedStringResourceConvertible {
    case keepAwakeWidgetOff

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .keepAwakeWidgetOff: "Keep Awake needs its widget on the dock. Turn it on in DockPlus Settings, with the dock at the bottom."
        }
    }
}

struct DockAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ShowDockIntent(), phrases: ["Show \(.applicationName)"],
            shortTitle: "Show Dock", systemImageName: "dock.rectangle")
        AppShortcut(
            intent: SetKeepAwakeIntent(), phrases: ["Keep my Mac awake with \(.applicationName)"],
            shortTitle: "Keep Awake", systemImageName: "cup.and.saucer")
    }
}
