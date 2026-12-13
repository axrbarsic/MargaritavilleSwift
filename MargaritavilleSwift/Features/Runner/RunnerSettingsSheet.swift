import SwiftUI

struct RunnerSettingsSheet: View {
    @Bindable var appSettings: AppSettingsStore
    @Bindable var workSession: WorkSessionStore
    let feedback: RunnerFeedbackEngine
    let onSwitchMode: (AppWorkMode) -> Void
    let onClose: () -> Void

    private var strings: RunnerStrings {
        RunnerStrings(language: appSettings.runnerLanguage)
    }

    var body: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(Color.white.opacity(0.22))
                .frame(width: 40, height: 5)
                .padding(.top, 10)
                .padding(.bottom, 10)

            HStack {
                Text(strings.settings)
                    .font(.system(size: 22, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                Button {
                    feedback.fire(.close)
                    onClose()
                } label: {
                    Text(strings.close)
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color(hex: 0xEEF5F0))
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .background(RunnerTheme.secondary)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)

            Divider().overlay(Color.white.opacity(0.06))

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    modeRow
                    languageRow
                    soundRow
                    hapticsRow
                    matrixRainRow
                    vividPaletteRow
                    depthRow
                    hdrGlowRow

                    RunnerDirectoryEditorSection(
                        appSettings: appSettings,
                        workSession: workSession,
                        strings: strings,
                        feedback: feedback
                    )

                    Text("Margaritaville Runner · \(AppBuildInfo.versionLabel)")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Color.white.opacity(0.35))
                        .padding(.top, 16)
                        .padding(.bottom, 12)
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.visible)
        }
        .background(RunnerTheme.panel.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    private var modeRow: some View {
        settingRow(title: strings.mode) {
            HStack(spacing: 2) {
                ForEach([AppWorkMode.runner, AppWorkMode.houseman]) { mode in
                    let isSelected = appSettings.workMode == mode
                    Button {
                        guard appSettings.workMode != mode else { return }
                        feedback.fire(.select)
                        onSwitchMode(mode)
                    } label: {
                        Text(mode.title)
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .foregroundStyle(isSelected ? RunnerTheme.darkOnGreen : Color(hex: 0xCFE5D6))
                            .padding(.horizontal, 10)
                            .frame(minHeight: 44)
                            .background(isSelected ? RunnerTheme.green : .clear)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(2)
            .background(Color.white.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    private var languageRow: some View {
        settingRow(title: strings.languageLabel) {
            Picker(strings.languageLabel, selection: $appSettings.runnerLanguage) {
                ForEach(RunnerLanguage.allCases) { language in
                    Text(language.displayName).tag(language)
                }
            }
            .pickerStyle(.menu)
            .tint(RunnerTheme.mint)
            .padding(.horizontal, 8)
            .frame(minHeight: 44)
            .background(RunnerTheme.fieldBackground)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(RunnerTheme.line, lineWidth: 1)
            }
            .onChange(of: appSettings.runnerLanguage) { _, _ in
                feedback.fire(.select)
            }
        }
    }

    private var soundRow: some View {
        settingRow(title: strings.sound) {
            Toggle(strings.sound, isOn: $appSettings.runnerSoundEnabled)
                .labelsHidden()
                .tint(RunnerTheme.green)
                .onChange(of: appSettings.runnerSoundEnabled) { _, enabled in
                    feedback.configure(sound: enabled, haptics: appSettings.runnerHapticsEnabled)
                    feedback.fire(enabled ? .select : .deselect)
                }
        }
    }

    private var hapticsRow: some View {
        settingRow(title: strings.haptics) {
            HStack(spacing: 10) {
                Button {
                    feedback.testHaptics()
                    feedback.fire(.confirm, sound: true, haptics: false)
                } label: {
                    Text(strings.testHaptics)
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color(hex: 0xEEF5F0))
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .background(RunnerTheme.secondary)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)

                Toggle(strings.haptics, isOn: $appSettings.runnerHapticsEnabled)
                    .labelsHidden()
                    .tint(RunnerTheme.green)
                    .onChange(of: appSettings.runnerHapticsEnabled) { _, enabled in
                        feedback.configure(sound: appSettings.runnerSoundEnabled, haptics: enabled)
                        feedback.fire(enabled ? .select : .deselect)
                    }
            }
        }
    }

    private var matrixRainRow: some View {
        let binding = Binding<Bool>(
            get: { appSettings.appBackgroundMode == .matrixRain },
            set: { enabled in
                guard enabled != (appSettings.appBackgroundMode == .matrixRain) else { return }
                appSettings.appBackgroundMode = enabled ? .matrixRain : .off
                feedback.fire(enabled ? .select : .deselect)
            }
        )
        return settingRow(title: strings.rain) {
            Toggle(strings.rain, isOn: binding)
                .labelsHidden()
                .tint(RunnerTheme.green)
        }
    }

    private var vividPaletteRow: some View {
        settingRow(title: strings.vividPalette) {
            Toggle(strings.vividPalette, isOn: $appSettings.vividStatusPaletteEnabled)
                .labelsHidden()
                .tint(RunnerTheme.green(vivid: appSettings.vividStatusPaletteEnabled))
                .onChange(of: appSettings.vividStatusPaletteEnabled) { _, enabled in
                    feedback.fire(enabled ? .select : .deselect)
                }
        }
    }

    private var depthRow: some View {
        settingRow(title: strings.depth) {
            Toggle(strings.depth, isOn: $appSettings.runnerDepthEnabled)
                .labelsHidden()
                .tint(RunnerTheme.green)
                .onChange(of: appSettings.runnerDepthEnabled) { _, enabled in
                    feedback.fire(enabled ? .select : .deselect)
                }
        }
    }

    private var hdrGlowRow: some View {
        settingRow(title: strings.hdrGlow) {
            Toggle(strings.hdrGlow, isOn: $appSettings.runnerHDREnabled)
                .labelsHidden()
                .tint(RunnerTheme.green)
                .onChange(of: appSettings.runnerHDREnabled) { _, enabled in
                    feedback.fire(enabled ? .select : .deselect)
                }
        }
    }

    private func settingRow<Control: View>(title: String, @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(Color(hex: 0xEEF5F0))
            Spacer()
            control()
        }
        .frame(minHeight: 52)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1)
        }
    }
}
