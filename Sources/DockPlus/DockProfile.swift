import Foundation

/// A named set of what's on the dock: pinned apps, stacks and widgets. Everything else (size,
/// position, behaviour) is shared by every profile.
///
/// The active profile's copy here is only as new as the last switch. Until the next one, the
/// settings themselves hold its contents, so editing the dock never has to write both.
struct DockProfile: Codable, Equatable {
    var name: String
    var pinnedApps: [String]
    var stacks: [String]
    /// The widgets that are on, in order. One added to DockPlus later is off in an older profile.
    var widgets: [String]
}

extension DockSettings {
    /// Starts as a copy of the dock as it is now, and becomes the active one.
    func addProfile(named name: String) {
        saveActiveProfile()
        profiles.append(currentProfile(named: name))
        activeProfile = name
    }

    func switchProfile(to name: String) {
        guard name != activeProfile, let profile = profiles.first(where: { $0.name == name }) else { return }
        saveActiveProfile()
        activeProfile = name
        pinnedApps = profile.pinnedApps
        stacks = profile.stacks
        widgetOrder = profile.widgets + widgetOrder.filter { !profile.widgets.contains($0) }
        for (widget, isOn) in Self.widgetSwitches where self[keyPath: isOn] != profile.widgets.contains(widget) {
            self[keyPath: isOn].toggle()
        }
    }

    func renameProfile(_ name: String, to newName: String) {
        guard let index = profiles.firstIndex(where: { $0.name == name }) else { return }
        profiles[index].name = newName
        if activeProfile == name { activeProfile = newName }
    }

    /// The dock stays as it is. The active profile goes only when it's the last one: with others
    /// left, the dock would belong to none of them and the next switch would lose it.
    func deleteProfile(_ name: String) {
        guard canDeleteProfile(name) else { return }
        profiles.removeAll { $0.name == name }
        if activeProfile == name { activeProfile = "" }
    }

    func canDeleteProfile(_ name: String) -> Bool {
        name != activeProfile || profiles.count == 1
    }

    /// The name without the spaces around it, or nil when it's empty or taken: profiles are told
    /// apart by name.
    func availableProfileName(_ typed: String) -> String? {
        let name = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty || profiles.contains { $0.name == name } ? nil : name
    }

    private func saveActiveProfile() {
        guard let index = profiles.firstIndex(where: { $0.name == activeProfile }) else { return }
        profiles[index] = currentProfile(named: activeProfile)
    }

    private func currentProfile(named name: String) -> DockProfile {
        DockProfile(
            name: name, pinnedApps: pinnedApps, stacks: stacks,
            widgets: widgetOrder.filter { widget in Self.widgetSwitches[widget].map { self[keyPath: $0] } ?? false })
    }
}
