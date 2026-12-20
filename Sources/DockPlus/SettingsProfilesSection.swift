import SwiftUI

/// General ▸ Profiles: make, switch, rename and delete the sets in `DockSettings.profiles`.
struct ProfilesSection: View {
    let settings: DockSettings
    @State private var naming: Naming?
    @State private var typedName = ""
    @State private var deleting: String?

    private enum Naming: Equatable {
        case new
        case rename(String)
    }

    var body: some View {
        SettingsSection(
            title: "Profiles", anchor: SettingsAnchor.profiles,
            footer: "Each profile keeps its own pinned apps, stacks and widgets. Changes to the dock go to the "
                + "active profile. You can also switch from the menu-bar icon."
        ) {
            ForEach(settings.profiles, id: \.name) { row($0.name) }
            SettingsRow(title: "New profile", subtitle: "Starts as a copy of the dock as it is now.") {
                Button("New Profile…") { ask(.new, startingWith: "") }
            }
        }
        .alert(naming == .new ? "New Profile" : "Rename Profile", isPresented: isPresented($naming)) {
            TextField("Name", text: $typedName)
            Button(naming == .new ? "Create" : "Rename", action: commitName)
                .disabled(settings.availableProfileName(typedName) == nil)
            Button("Cancel", role: .cancel) {}
        }
        .alert("Delete the profile “\(deleting ?? "")”?", isPresented: isPresented($deleting), presenting: deleting) { name in
            Button("Delete", role: .destructive) { settings.deleteProfile(name) }
            Button("Cancel", role: .cancel) {}
        } message: { name in
            Text(name == settings.activeProfile
                ? "The dock stays as it is." : "Its pinned apps, stacks and widgets are forgotten.")
        }
    }

    private func row(_ name: String) -> some View {
        SettingsRow(title: name, subtitle: name == settings.activeProfile ? "Active" : nil) {
            HStack(spacing: 8) {
                if name != settings.activeProfile {
                    Button("Switch") { settings.switchProfile(to: name) }
                }
                Button("Rename…") { ask(.rename(name), startingWith: name) }
                Button("Delete…") { deleting = name }
                    .disabled(!settings.canDeleteProfile(name))
                    .help(settings.canDeleteProfile(name) ? "" : "Switch to another profile first")
            }
        }
    }

    private func ask(_ naming: Naming, startingWith name: String) {
        typedName = name
        self.naming = naming
    }

    private func commitName() {
        guard let name = settings.availableProfileName(typedName) else { return }
        switch naming {
        case .new: settings.addProfile(named: name)
        case .rename(let old): settings.renameProfile(old, to: name)
        case nil: break
        }
    }

    private func isPresented<Value>(_ value: Binding<Value?>) -> Binding<Bool> {
        Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
    }
}
