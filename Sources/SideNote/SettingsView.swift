import SwiftUI

struct SettingsView: View {
    @Bindable var settings: AppSettings

    var body: some View {
        Form {
            Picker("표시 위치", selection: $settings.side) {
                ForEach(PanelSide.allCases, id: \.self) { side in
                    Text(side.localizedTitle).tag(side)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("settings-side")

            slider(
                "감지 영역 너비",
                value: $settings.triggerWidth,
                range: AppSettings.triggerWidthRange,
                step: 1,
                unit: "pt",
                identifier: "settings-trigger-width"
            )

            slider(
                "표시 지연",
                value: $settings.revealDelayMilliseconds,
                range: AppSettings.revealDelayRange,
                step: 20,
                unit: "ms",
                identifier: "settings-reveal-delay"
            )

            slider(
                "숨김 지연",
                value: $settings.hideDelayMilliseconds,
                range: AppSettings.hideDelayRange,
                step: 50,
                unit: "ms",
                identifier: "settings-hide-delay"
            )

            slider(
                "카드 너비",
                value: $settings.panelWidth,
                range: AppSettings.panelWidthRange,
                step: 5,
                unit: "pt",
                identifier: "settings-panel-width"
            )

            slider(
                "카드 높이",
                value: $settings.cardHeight,
                range: AppSettings.cardHeightRange,
                step: 10,
                unit: "pt",
                identifier: "settings-card-height"
            )

            Toggle("로그인 시 실행", isOn: $settings.launchAtLogin)
                .accessibilityIdentifier("settings-launch-at-login")
        }
        .formStyle(.grouped)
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
