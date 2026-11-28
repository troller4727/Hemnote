import SwiftUI

struct SettingsView: View {
    @Bindable var settings: AppSettings

    var body: some View {
        Form {
            Picker(localized("settings.side"), selection: $settings.side) {
                ForEach(PanelSide.allCases, id: \.self) { side in
                    Text(side.localizedTitle).tag(side)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("settings-side")

            slider(
                localized("settings.triggerWidth"),
                value: $settings.triggerWidth,
                range: AppSettings.triggerWidthRange,
                step: 1,
                unit: "pt",
                identifier: "settings-trigger-width"
            )

            slider(
                localized("settings.revealDelay"),
                value: $settings.revealDelayMilliseconds,
                range: AppSettings.revealDelayRange,
                step: 20,
                unit: "ms",
                identifier: "settings-reveal-delay"
            )

            slider(
                localized("settings.hideDelay"),
                value: $settings.hideDelayMilliseconds,
                range: AppSettings.hideDelayRange,
                step: 50,
                unit: "ms",
                identifier: "settings-hide-delay"
            )

            slider(
                localized("settings.cardWidth"),
                value: $settings.panelWidth,
                range: AppSettings.panelWidthRange,
                step: 5,
                unit: "pt",
                identifier: "settings-panel-width"
            )

            slider(
                localized("settings.cardHeight"),
                value: $settings.cardHeight,
                range: AppSettings.cardHeightRange,
                step: 10,
                unit: "pt",
                identifier: "settings-card-height"
            )

            Toggle(localized("settings.launchAtLogin"), isOn: $settings.launchAtLogin)
                .accessibilityIdentifier("settings-launch-at-login")

            Picker(localized("settings.language"), selection: $settings.language) {
                ForEach(AppLanguage.allCases, id: \.self) { language in
                    Text(language.pickerTitle).tag(language)
                }
            }
            .accessibilityIdentifier("settings-language")
            .onChange(of: settings.language) { _, language in
                Localizer.shared.language = language
            }
        }
        .formStyle(.grouped)
        // Sets the window title; the scene's default title follows the macOS
        // language, not the app's. Observable, so it updates live.
        .navigationTitle(localized("settings.windowTitle"))
        .frame(width: 380)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func slider(
        _ title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        unit: String,
        identifier: String
    ) -> some View {
        LabeledContent(title) {
            HStack {
                Slider(value: value, in: range, step: step)
                Text("\(Int(value.wrappedValue)) \(unit)")
                    .font(.caption.monospacedDigit())
                    .frame(width: 62, alignment: .trailing)
            }
        }
        .accessibilityIdentifier(identifier)
    }
}
