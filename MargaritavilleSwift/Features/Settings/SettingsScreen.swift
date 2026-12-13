import SwiftUI

struct SettingsScreen: View {
    @Bindable var workSession: WorkSessionStore
    @Bindable var appSettings: AppSettingsStore
    @Bindable var aiVisualPresetStore: AIVisualPresetStore
    let activeHotel: HotelProfile
    let onSelectHotel: (HotelProfile) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.interactionFeedback) private var feedback
    @Environment(\.appleSyncStatus) private var appleSyncStatus
    @State private var selectedCategory: SettingsCategory = .appearance
    @State private var isChangelogPresented = false
    @State private var isResetConfirmationPresented = false

    var body: some View {
        ZStack {
            AppBackgroundView()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    workModeSection
                    SettingsCategorySelector(selectedCategory: $selectedCategory)
                        .onChange(of: selectedCategory) { _, _ in
                            feedback.tap()
                        }
                    selectedCategoryContent
                }
                .padding(.horizontal, 18)
                .padding(.top, 18)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
        .sheet(isPresented: $isChangelogPresented) {
            BuildChangelogScreen()
                .preferredColorScheme(.dark)
        }
        .confirmationDialog(
            "Сбросить настройки?",
            isPresented: $isResetConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button("Сбросить", role: .destructive, action: resetSettings)
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Сбросятся фон, оформление, звуки, вибрация и жесты. Смена, сотрудники и расходники сохранятся.")
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button(action: { dismiss() }) {
                Image(systemName: "chevron.backward")
                    .font(.system(size: 24, weight: .black))
                    .frame(width: 48, height: 48)
                    .foregroundStyle(OceanKeyTheme.secondaryText)
                    .background(OceanKeyTheme.surface.opacity(0.82))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Закрыть настройки")

            Text("Настройки")
                .font(.system(size: 38, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.74)
        }
    }

    private var workModeSection: some View {
        SettingsPanel(
            title: "Режим",
            subtitle: "Houseman — утренняя работа с номерами. Runner — вечерний список уборщиц, которым готовят тележки на завтра."
        ) {
            Picker("Режим", selection: Binding(
                get: { appSettings.workMode },
                set: { nextMode in
                    guard nextMode != appSettings.workMode else { return }
                    feedback.confirm()
                    workSession.flushPendingPersistence()
                    appSettings.workMode = nextMode
                    if nextMode == .runner {
                        dismiss()
                    }
                }
            )) {
                ForEach(AppWorkMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    @ViewBuilder
    private var selectedCategoryContent: some View {
        switch selectedCategory {
        case .appearance:
            appearanceSection
            SettingsSoundSection(appSettings: appSettings)
            settingsSection
        case .background:
            SettingsBackgroundSection(appSettings: appSettings)
        case .workflow:
            SettingsWorkSection(
                appSettings: appSettings,
                workSession: workSession,
                activeHotel: activeHotel,
                appleSyncStatus: appleSyncStatus
            )
        case .developer:
            experimentalSection
#if DEBUG
            SettingsTestDataSection(
                workSession: workSession,
                housekeepers: appSettings.housekeepers
            )
#endif
            developerSection
        }
    }

    private var experimentalSection: some View {
        SettingsPanel(
            title: "Эффекты ячеек",
            subtitle: "Только рабочие визуальные режимы с настроенными параметрами по умолчанию."
        ) {
            Toggle(isOn: $appSettings.developerLive3DCellsEnabled) {
                SettingsInfoRow(
                    title: "Живые 3D-ячейки",
                    value: appSettings.developerLive3DCellsEnabled ? "Вкл" : "Выкл",
                    systemName: "cube.transparent.fill",
                    subtitle: "Объёмный 3D-вид обычных и VIP-ячеек."
                )
            }
            .tint(OceanKeyTheme.accent)
            .onChange(of: appSettings.developerLive3DCellsEnabled) { _, _ in
                feedback.confirm()
            }
            .accessibilityIdentifier("settings.experimental.live3DCells")

            Toggle(isOn: $appSettings.developerCellPhysicsEnabled) {
                SettingsInfoRow(
                    title: "Живые ячейки",
                    value: appSettings.developerCellPhysicsEnabled ? "Вкл" : "Выкл",
                    systemName: "waveform.path",
                    subtitle: "Упругий отклик ячеек при смене статуса и VIP."
                )
            }
            .tint(OceanKeyTheme.accent)
            .onChange(of: appSettings.developerCellPhysicsEnabled) { _, _ in
                feedback.confirm()
            }

            Toggle(isOn: $appSettings.developerVIPJellyEnabled) {
                SettingsInfoRow(
                    title: "VIP-желе",
                    value: appSettings.developerVIPJellyEnabled ? "Вкл" : "Выкл",
                    systemName: "water.waves",
                    subtitle: "Живая волнистая форма VIP-ячеек."
                )
            }
            .tint(OceanKeyTheme.accent)
            .onChange(of: appSettings.developerVIPJellyEnabled) { _, _ in
                feedback.confirm()
            }

            Toggle(isOn: $appSettings.developerVIPHDREnabled) {
                SettingsInfoRow(
                    title: "VIP HDR-свет",
                    value: appSettings.developerVIPHDREnabled ? "Вкл" : "Выкл",
                    systemName: "sun.max.fill",
                    subtitle: "Повышенная OLED HDR-яркость VIP-ячеек."
                )
            }
            .tint(OceanKeyTheme.accent)
            .onChange(of: appSettings.developerVIPHDREnabled) { _, _ in
                feedback.confirm()
            }

            Toggle(isOn: $appSettings.developerStatusHDRPulseEnabled) {
                SettingsInfoRow(
                    title: "HDR-всплеск статуса",
                    value: appSettings.developerStatusHDRPulseEnabled ? "Вкл" : "Выкл",
                    systemName: "bolt.fill",
                    subtitle: "HDR-вспышка и плавное остывание после смены статуса."
                )
            }
            .tint(OceanKeyTheme.accent)
            .onChange(of: appSettings.developerStatusHDRPulseEnabled) { _, _ in
                feedback.confirm()
            }
        }
    }

    private var developerSection: some View {
        SettingsPanel(
            title: "О сборке",
            subtitle: "История изменений установленных версий."
        ) {
            Button(action: openChangelog) {
                SettingsInfoRow(
                    title: "Версия \(AppBuildInfo.versionLabel)",
                    value: "Изменения",
                    systemName: "list.bullet.clipboard.fill",
                    subtitle: "Короткая выжимка по последним билдам."
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var appearanceSection: some View {
        SettingsPanel(
            title: "Внешний вид",
            subtitle: "Размер ячеек, палитра статусов и жесты задач на основном экране."
        ) {
            VStack(alignment: .leading, spacing: 10) {
                Picker("Размер ячеек", selection: $appSettings.roomCellGeometry) {
                    ForEach(RoomCellGeometry.allCases) { geometry in
                        Text(geometry.title).tag(geometry)
                    }
                }
                .pickerStyle(.segmented)

                SettingsInfoRow(
                    title: "Ячейки",
                    value: appSettings.roomCellGeometry.description,
                    systemName: "rectangle.roundedtop.fill",
                    subtitle: "Стандартный режим меняет статус удержанием, расширенный увеличивает комнату почти на весь экран."
                )

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Ячеек в ряду")
                            .font(.system(size: 16, weight: .black, design: .rounded))
                        Spacer()
                        Text("\(appSettings.margaritavilleGridColumnCount.rawValue)")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(OceanKeyTheme.secondaryText)
                    }

                    Picker("Ячеек в ряду", selection: $appSettings.margaritavilleGridColumnCount) {
                        ForEach(MargaritavilleGridColumnCount.allCases) { count in
                            Text(count.title).tag(count)
                        }
                    }
                    .pickerStyle(.segmented)

                    Text("Выбери, сколько комнат показывать в одном ряду на главном экране.")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(OceanKeyTheme.secondaryText.opacity(0.82))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(OceanKeyTheme.surface.opacity(0.84))
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .onChange(of: appSettings.margaritavilleGridColumnCount) { _, _ in
                    feedback.confirm()
                }

                Toggle(isOn: $appSettings.transparentSurfacesEnabled) {
                    SettingsInfoRow(
                        title: "Прозрачные панели",
                        value: appSettings.transparentSurfacesEnabled ? "AWS26" : "Обычные",
                        systemName: "square.3.layers.3d.down.right",
                        subtitle: "Ослабляет плотный чёрный фон у общих панелей, карточек и окон поверх живого фона."
                    )
                }
                .tint(OceanKeyTheme.accent)
                .onChange(of: appSettings.transparentSurfacesEnabled) { _, _ in
                    feedback.confirm()
                }

                Toggle(isOn: $appSettings.vividStatusPaletteEnabled) {
                    SettingsInfoRow(
                        title: "Сочная палитра",
                        value: appSettings.vividStatusPaletteEnabled ? "Скриншот" : "Обычная",
                        systemName: "paintpalette.fill",
                        subtitle: "Второй режим фиксирует яркие цвета ячеек как на твоём скриншоте."
                    )
                }
                .tint(OceanKeyTheme.accent)
                .onChange(of: appSettings.vividStatusPaletteEnabled) { _, _ in
                    feedback.confirm()
                }

                if activeHotel.workflowKind == .tasksSLB {
                    Toggle(isOn: $appSettings.roomTaskLongPress) {
                        SettingsInfoRow(
                            title: "Долгий тап",
                            value: appSettings.roomTaskLongPress ? "Включен" : "Быстрый",
                            systemName: "hand.tap.fill",
                            subtitle: "Защищает S, L, B от случайных касаний во время скролла."
                        )
                    }
                    .tint(OceanKeyTheme.accent)
                    .onChange(of: appSettings.roomTaskLongPress) { _, _ in
                        feedback.confirm()
                    }
                }
            }
        }
    }

    private var settingsSection: some View {
        SettingsPanel(
            title: "Сброс",
            subtitle: "Вернуть визуальные и рабочие параметры к значениям по умолчанию."
        ) {
            Button(action: confirmResetSettings) {
                SettingsInfoRow(
                    title: "Сброс настроек",
                    value: "По умолчанию",
                    systemName: "arrow.counterclockwise.circle.fill",
                    subtitle: "Смена, справочник сотрудников и каталог расходников сохранятся."
                )
            }
            .buttonStyle(.plain)
        }
    }

    private func openChangelog() {
        feedback.tap()
        isChangelogPresented = true
    }

    private func confirmResetSettings() {
        feedback.tap()
        isResetConfirmationPresented = true
    }

    private func resetSettings() {
        feedback.confirm()
        appSettings.resetToDefaults()
    }

}

#Preview {
    SettingsScreen(
        workSession: .preview(),
        appSettings: AppSettingsStore(),
        aiVisualPresetStore: try! AIVisualPresetStore(inMemory: true),
        activeHotel: .current,
        onSelectHotel: { _ in }
    )
        .preferredColorScheme(.dark)
}
