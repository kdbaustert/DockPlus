import SwiftUI

struct AppearancePane: View {
    @Bindable var settings: DockSettings

    var body: some View {
        SettingsPage(title: "Appearance", subtitle: "Where the dock sits and how big it is.") {
            SettingsSection(title: "Position", anchor: SettingsAnchor.position) {
                SettingsChoice(
                    title: "Position on screen",
                    selection: $settings.edge,
                    options: [
                        .init(value: .left, title: "Left", symbol: "rectangle.leftthird.inset.filled"),
                        .init(value: .bottom, title: "Bottom", symbol: "rectangle.bottomthird.inset.filled"),
                        .init(value: .right, title: "Right", symbol: "rectangle.rightthird.inset.filled"),
                    ])
            }
            SettingsSection(title: "Size", anchor: SettingsAnchor.size) {
                SettingsSlider(title: "Icon size", value: $settings.iconSize, range: DockSettings.iconSizeRange)
                SettingsSlider(
                    title: "Icon padding", subtitle: "Space between neighbouring icons.",
                    value: $settings.iconPadding, range: DockSettings.iconPaddingRange)
                SettingsSlider(
                    title: "Dock padding", subtitle: "Space between the icons and the edge of the bar.",
                    value: $settings.dockPadding, range: DockSettings.dockPaddingRange)
            }
            SettingsSection(title: "Theme", anchor: SettingsAnchor.theme) {
                SettingsRow(title: "Bar tint", subtitle: "A colour washed over the glass. Reset returns to plain glass.") {
                    HStack(spacing: 8) {
                        ColorPicker("", selection: Binding(
                            get: { Color(hex: settings.barTint) ?? .clear },
                            set: { settings.barTint = $0.hexString ?? settings.barTint }
                        ), supportsOpacity: false)
                        .labelsHidden()
                        Button("Reset") { settings.barTint = "" }
                            .disabled(settings.barTint.isEmpty)
                    }
                }
                SettingsSlider(
                    title: "Tint intensity",
                    value: $settings.barTintIntensity, range: DockSettings.barTintIntensityRange,
                    format: { "\(Int($0))%" })
                    .disabled(settings.barTint.isEmpty)
                SettingsSlider(
                    title: "Corner radius", value: $settings.barCornerRadius, range: DockSettings.barCornerRadiusRange)
                SettingsToggle(title: "Icon shadows", isOn: $settings.iconShadows)
                SettingsToggle(
                    title: "Running app tiles",
                    subtitle: "A glass tile behind each running app, with a dot for each of its windows on this Desktop. The frontmost app's tile takes the accent colour.",
                    isOn: $settings.showsRunningTiles)
                SettingsRow(title: "Dot colour", subtitle: "Reset returns to the label colour.") {
                    HStack(spacing: 8) {
                        ColorPicker("", selection: Binding(
                            get: { Color(hex: settings.runningDotColor) ?? .primary },
                            set: { settings.runningDotColor = $0.hexString ?? settings.runningDotColor }
                        ), supportsOpacity: false)
                        .labelsHidden()
                        Button("Reset") { settings.runningDotColor = "" }
                            .disabled(settings.runningDotColor.isEmpty)
                    }
                }
                .disabled(!settings.showsRunningTiles)
            }
        }
    }
}
