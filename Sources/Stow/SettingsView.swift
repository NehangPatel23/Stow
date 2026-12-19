import AppKit
import SwiftUI

struct SettingsPage: View {
    @Bindable var model: AppModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let theme = Theme(scheme: scheme)
        ZStack {
            settingsAtmosphere(theme)
            VStack(spacing: 0) {
                settingsChrome(theme)
                SettingsView(model: model)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .top) {
            if let notice = model.notice {
                ToastBanner(notice: notice, theme: theme) {
                    model.performUndo()
                }
                .padding(.top, 64)
                .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : Theme.toastMotion, value: model.notice?.id)
    }

    private func settingsChrome(_ theme: Theme) -> some View {
        HStack(spacing: 12) {
            Button {
                model.showsSettings = false
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.accent)
                    .frame(width: 30, height: 30)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(theme.chip)
                    )
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .help("Back")
            .accessibilityLabel("Back")

            VStack(alignment: .leading, spacing: 2) {
                Text("Settings")
                    .font(theme.brandFont(size: 18))
                    .tracking(-0.2)
                Text("Shortcut, storage, sync, privacy, and how the window behaves.")
                    .font(theme.bodyFont(size: 12))
                    .foregroundStyle(theme.secondary)
            }
            Spacer()
            AppIconMark(size: 28)
        }
        .padding(.horizontal, 28)
        .padding(.top, 20)
        .padding(.bottom, 16)
    }

    private func settingsAtmosphere(_ theme: Theme) -> some View {
        theme.atmosphere
            .ignoresSafeArea()
    }
}

struct SettingsView: View {
    @Bindable var model: AppModel
    @Environment(\.colorScheme) private var scheme
    @State private var ignoredType = ""
    @State private var ignorePatternDraft = ""
    @State private var recording = false
    @State private var recordingSlotIndex: Int? = nil
    @State private var syncPassphrase = ""
    @State private var showSyncPassphrase = false
    @State private var passphraseSaved = false
    @FocusState private var ignoredFocused: Bool
    @FocusState private var ignorePatternFocused: Bool

    private var densityBinding: Binding<RowDensity> {
        Binding(
            get: { model.preferences.rowDensity },
            set: { model.preferences.rowDensity = $0 }
        )
    }

    private var syncEnabledBinding: Binding<Bool> {
        Binding(
            get: { model.preferences.syncEnabled },
            set: { newValue in
                if newValue && !model.preferences.canEnableSync {
                    return
                }
                model.preferences.syncEnabled = newValue
            }
        )
    }

    var body: some View {
        let theme = Theme(scheme: scheme)
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                shortcutSection(theme)
                slotsSection(theme)
                windowSection(theme)
                contextDefaultsSection(theme)
                abbreviationsSection(theme)
                storageSection(theme)
                syncSection(theme)
                trustSection(theme)
                privacySection(theme)
                pasteboardSection(theme)
                accessSection(theme)
            }
            .padding(.horizontal, 32)
            .padding(.top, 12)
            .padding(.bottom, 40)
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
            .background(ClearScrollBackground())
        }
        .scrollContentBackground(.hidden)
        .background(
            ShortcutRecorder(
                isRecording: Binding(
                    get: { recording || recordingSlotIndex != nil },
                    set: { active in
                        if !active {
                            recording = false
                            recordingSlotIndex = nil
                        }
                    }
                )
            ) { event in
                if let index = recordingSlotIndex {
                    applySlot(event, index: index)
                } else {
                    apply(event)
                }
            }
        )
        .onAppear {
            passphraseSaved = model.preferences.syncPassphraseConfigured
        }
        .onChange(of: model.preferences.syncPassphraseConfigured) { _, configured in
            passphraseSaved = configured
        }
        .onDisappear {
            HotkeyController.passThrough = false
            recording = false
            recordingSlotIndex = nil
        }
    }

    private func shortcutSection(_ theme: Theme) -> some View {
        settingsSection(
            title: "Shortcut",
            detail: "Open Stow from anywhere. Escape cancels while recording.",
            symbol: "command",
            theme: theme
        ) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Open Stow")
                        .font(.system(size: 13, weight: .medium))
                    Text(recording ? "Waiting for keys…" : "Global hotkey")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.secondary)
                }
                Spacer()
                Button {
                    recording.toggle()
                } label: {
                    HStack(spacing: 8) {
                        if recording {
                            Circle()
                                .fill(Color.red.opacity(0.85))
                                .frame(width: 7, height: 7)
                        }
                        Text(recording ? "Press keys" : model.preferences.hotkeyLabel)
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                    }
                    .foregroundStyle(recording ? theme.accent : theme.accent)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous).fill(recording ? theme.chipActive : theme.keycap)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(theme.separator)
                    )
                }
                .buttonStyle(.plain)
                .animation(.snappy(duration: 0.2), value: recording)
                .help("Click, then press a shortcut with Control, Option, or Command")
            }
        }
    }

    private func windowSection(_ theme: Theme) -> some View {
        settingsSection(
            title: "Window",
            detail: "How the list and panel feel while you work.",
            symbol: "macwindow",
            theme: theme
        ) {
            VStack(spacing: 0) {
                settingsToggle(
                    title: "Shortcut footer",
                    detail: "Show Paste, Plain, Once, Copy, Pin, and Delete at the bottom.",
                    isOn: Binding(
                        get: { model.preferences.showShortcutFooter },
                        set: { model.preferences.showShortcutFooter = $0 }
                    ),
                    theme: theme
                )
                settingsDivider(theme)
                settingsToggle(
                    title: "Keep open while pasting",
                    detail: "Leave Stow up so you can paste several clips in a row.",
                    isOn: Binding(
                        get: { model.preferences.keepPanelOpen },
                        set: { model.preferences.keepPanelOpen = $0 }
                    ),
                    theme: theme
                )
                settingsDivider(theme)
                settingsToggle(
                    title: "One-shot paste",
                    detail: "After Option-Return paste, put the previous system clipboard back. ⌘⌥↩ always does this once.",
                    isOn: Binding(
                        get: { model.preferences.oneShotPaste },
                        set: { model.preferences.oneShotPaste = $0 }
                    ),
                    theme: theme
                )
                settingsDivider(theme)
                settingsToggle(
                    title: "Group copy bursts",
                    detail: "Copies from the same app a few seconds apart collapse into one session. Expand to browse, or paste the whole group.",
                    isOn: Binding(
                        get: { model.preferences.groupCopyBursts },
                        set: { model.preferences.groupCopyBursts = $0 }
                    ),
                    theme: theme
                )
                settingsDivider(theme)
                settingsToggle(
                    title: "Selection chip",
                    detail: "After you select text in another app, a small chip offers plain copy and save as snippet. Off until you turn it on; needs Accessibility.",
                    isOn: Binding(
                        get: { model.preferences.selectionChipEnabled },
                        set: { model.preferences.selectionChipEnabled = $0 }
                    ),
                    theme: theme
                )
                settingsDivider(theme)
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Row density")
                            .font(.system(size: 13, weight: .medium))
                        Text(model.preferences.rowDensity.detail)
                            .font(.system(size: 11))
                            .foregroundStyle(theme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 12)
                    Picker("Row density", selection: densityBinding) {
                        ForEach(RowDensity.allCases) { density in
                            Text(density.title).tag(density)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(maxWidth: 280)
                    .accessibilityLabel("Row density")
                }
                .padding(.vertical, 14)
            }
        }
    }

    private func contextDefaultsSection(_ theme: Theme) -> some View {
        settingsSection(
            title: "Context defaults",
            detail: "Open a board first and choose plain or rich paste based on the front app or whether Focus is on. Named Focus modes are not readable on macOS.",
            symbol: "app.badge.checkmark",
            theme: theme
        ) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Per app")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.secondary)

                if model.preferences.perAppContextRules.isEmpty {
                    emptyHint("No app rules yet. Add the app you were just in.", theme: theme)
                } else {
                    VStack(spacing: 10) {
                        ForEach(model.preferences.perAppContextRules) { rule in
                            contextRuleRow(rule, theme: theme)
                        }
                    }
                }

                settingsAction("Add rule for last app", symbol: "plus.circle", theme: theme) {
                    model.addContextRuleForFrontApp()
                }

                settingsDivider(theme)

                Text("Focus")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.secondary)

                focusDefaultsBlock(
                    title: "When Focus is on",
                    defaults: Binding(
                        get: { model.preferences.focusOnDefaults },
                        set: { model.preferences.focusOnDefaults = $0 }
                    ),
                    theme: theme
                )

                focusDefaultsBlock(
                    title: "When Focus is off",
                    defaults: Binding(
                        get: { model.preferences.focusOffDefaults },
                        set: { model.preferences.focusOffDefaults = $0 }
                    ),
                    theme: theme
                )

                HStack(spacing: 10) {
                    Text(FocusStatusClient.shared.authorizationTitle)
                        .font(.system(size: 11))
                        .foregroundStyle(theme.secondary)
                    Spacer()
                    Button("Allow Focus status") {
                        FocusStatusClient.shared.requestAuthorization()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
    }

    private func contextRuleRow(_ rule: PerAppContextRule, theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(rule.name)
                        .font(.system(size: 13, weight: .medium))
                    Text(rule.bundleID)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(theme.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    model.removeContextRule(rule)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(theme.secondary)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(theme.chip))
                }
                .buttonStyle(.plain)
                .help("Remove \(rule.name)")
            }

            boardPicker(
                selection: Binding(
                    get: { rule.board },
                    set: { board in
                        var updated = rule
                        updated.board = board
                        model.updateContextRule(updated)
                    }
                ),
                theme: theme
            )

            pasteModePicker(
                selection: Binding(
                    get: { rule.pasteMode },
                    set: { mode in
                        var updated = rule
                        updated.pasteMode = mode
                        model.updateContextRule(updated)
                    }
                )
            )
        }
        .padding(12)
        .background(theme.chip.opacity(0.65), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func focusDefaultsBlock(
        title: String,
        defaults: Binding<FocusContextDefaults>,
        theme: Theme
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(title, isOn: Binding(
                get: { defaults.wrappedValue.enabled },
                set: { enabled in
                    var value = defaults.wrappedValue
                    value.enabled = enabled
                    defaults.wrappedValue = value
                }
            ))
            .toggleStyle(.switch)
            .font(.system(size: 13, weight: .medium))

            if defaults.wrappedValue.enabled {
                boardPicker(
                    selection: Binding(
                        get: { defaults.wrappedValue.board },
                        set: { board in
                            var value = defaults.wrappedValue
                            value.board = board
                            defaults.wrappedValue = value
                        }
                    ),
                    theme: theme
                )
                pasteModePicker(
                    selection: Binding(
                        get: { defaults.wrappedValue.pasteMode },
                        set: { mode in
                            var value = defaults.wrappedValue
                            value.pasteMode = mode
                            defaults.wrappedValue = value
                        }
                    )
                )
            }
        }
        .padding(12)
        .background(theme.chip.opacity(0.65), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func boardPicker(selection: Binding<ContextBoardChoice>, theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Open first")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(theme.secondary)
            Picker("Open first", selection: Binding(
                get: { selection.wrappedValue.kind },
                set: { kind in
                    switch kind {
                    case .history:
                        selection.wrappedValue = .history
                    case .snippetsAll:
                        selection.wrappedValue = .snippetsAll
                    case .snippetsUnfiled:
                        selection.wrappedValue = .snippetsUnfiled
                    case .collection:
                        if let first = model.collections.first {
                            selection.wrappedValue = .collection(first.id)
                        } else {
                            selection.wrappedValue = .snippetsAll
                        }
                    }
                }
            )) {
                ForEach(ContextBoardChoice.Kind.allCases) { kind in
                    if kind != .collection || !model.collections.isEmpty {
                        Text(kind.title).tag(kind)
                    }
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)

            if selection.wrappedValue.kind == .collection, !model.collections.isEmpty {
                Picker("Board", selection: Binding(
                    get: { selection.wrappedValue.collectionID ?? model.collections[0].id },
                    set: { selection.wrappedValue = .collection($0) }
                )) {
                    ForEach(model.collections) { collection in
                        Text(collection.name).tag(collection.id)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
            }
        }
    }

    private func pasteModePicker(selection: Binding<ContextPasteMode>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Paste")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme(scheme: scheme).secondary)
            Picker("Paste", selection: selection) {
                ForEach(ContextPasteMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            Text(selection.wrappedValue.detail)
                .font(.system(size: 11))
                .foregroundStyle(Theme(scheme: scheme).secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func slotsSection(_ theme: Theme) -> some View {
        settingsSection(
            title: "Named slots",
            detail: "Fixed registers that keep a clip until you replace them. Click a shortcut to record a new one. Escape cancels.",
            symbol: "rectangle.stack",
            theme: theme
        ) {
            VStack(spacing: 0) {
                ForEach(Array(model.slots.enumerated()), id: \.element.id) { offset, slot in
                    if offset > 0 { settingsDivider(theme) }
                    HStack(alignment: .center, spacing: 14) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(slot.name)
                                .font(.system(size: 13, weight: .medium))
                            Text(
                                slot.isEmpty
                                    ? "Empty — assign from a clip’s right-click menu."
                                    : ClipText.previewLine(from: slot.payload?.preview ?? "", limit: 72)
                            )
                                .font(.system(size: 11))
                                .foregroundStyle(theme.secondary)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 12)
                        Button {
                            recording = false
                            recordingSlotIndex = recordingSlotIndex == slot.index ? nil : slot.index
                        } label: {
                            HStack(spacing: 6) {
                                if recordingSlotIndex == slot.index {
                                    Circle()
                                        .fill(Color.red.opacity(0.85))
                                        .frame(width: 7, height: 7)
                                }
                                Text(recordingSlotIndex == slot.index ? "Press keys" : slot.hotkeyLabel)
                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                            }
                            .foregroundStyle(theme.accent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(recordingSlotIndex == slot.index ? theme.chipActive : theme.keycap))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(theme.separator))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Shortcut for \(slot.name)")
                        if !slot.isEmpty {
                            Button("Clear") {
                                model.clearSlot(slot.index)
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(theme.secondary)
                        }
                    }
                    .padding(.vertical, 12)
                }
            }
        }
    }

    private func abbreviationsSection(_ theme: Theme) -> some View {
        settingsSection(
            title: "Abbreviations",
            detail: "Only snippets you mark with an abbreviation expand. Everything else stays inert.",
            symbol: "textformat.abc",
            theme: theme
        ) {
            settingsToggle(
                title: "Expand while typing",
                detail: model.abbreviationExpansions.isEmpty
                    ? "Mark a snippet with Edit Snippet…, then type that abbreviation and space or return."
                    : "\(model.abbreviationExpansions.count) marked. Skips secure fields and Stow itself.",
                isOn: Binding(
                    get: { model.preferences.abbreviationExpansionEnabled },
                    set: { model.preferences.abbreviationExpansionEnabled = $0 }
                ),
                theme: theme
            )
        }
    }

    private func storageSection(_ theme: Theme) -> some View {
        settingsSection(
            title: "Storage",
            detail: "History uses the Mac’s data protection. Text and images can expire on their own schedules.",
            symbol: "internaldrive",
            theme: theme
        ) {
            VStack(spacing: 0) {
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("On this Mac")
                            .font(.system(size: 13, weight: .medium))
                        Text("Database, images, and thumbnails in Application Support.")
                            .font(.system(size: 11))
                            .foregroundStyle(theme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 12)
                    Text(ByteFormat.string(for: model.storageByteCount))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(theme.accent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(theme.chipActive))
                }
                .padding(.vertical, 12)

                if model.ocrPendingCount > 0 {
                    settingsDivider(theme)
                    HStack(alignment: .center, spacing: 14) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Indexing screenshots")
                                .font(.system(size: 13, weight: .medium))
                            Text(
                                model.ocrPendingCount == 1
                                    ? "One image is waiting for on-device OCR."
                                    : "\(model.ocrPendingCount) images are waiting for on-device OCR."
                            )
                            .font(.system(size: 11))
                            .foregroundStyle(theme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 12)
                        Text("\(model.ocrPendingCount)")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(theme.secondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(theme.chip))
                    }
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Indexing \(model.ocrPendingCount) screenshots")
                }

                settingsDivider(theme)

                retentionPicker(
                    title: "Text retention",
                    detail: "Unpinned text, links, code, and files older than this are removed.",
                    selection: Binding(
                        get: { model.preferences.textRetentionDays },
                        set: { model.preferences.textRetentionDays = $0 }
                    ),
                    theme: theme
                )

                settingsDivider(theme)

                retentionPicker(
                    title: "Image retention",
                    detail: "Unpinned screenshots and images older than this are removed.",
                    selection: Binding(
                        get: { model.preferences.imageRetentionDays },
                        set: { model.preferences.imageRetentionDays = $0 }
                    ),
                    theme: theme
                )

                settingsDivider(theme)

                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Trim storage")
                            .font(.system(size: 13, weight: .medium))
                        Text("Drop expired clips, remove leftover image files, and compact the database. Pins and snippets stay. A toast shows how much space came back.")
                            .font(.system(size: 11))
                            .foregroundStyle(theme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 12)
                    Button {
                        model.trimStorage()
                    } label: {
                        Text("Trim now")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(theme.accent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(theme.chip))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Trim storage now")
                }
                .padding(.vertical, 12)

                settingsDivider(theme)

                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Local archive")
                            .font(.system(size: 13, weight: .medium))
                        Text("Export all or leave clips out. Import can add new items only, or replace everything.")
                            .font(.system(size: 11))
                            .foregroundStyle(theme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 12)
                    HStack(spacing: 8) {
                        Button {
                            model.exportArchive()
                        } label: {
                            Text("Export…")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(theme.accent)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(theme.chip))
                        }
                        .buttonStyle(.plain)
                        Button {
                            model.importArchive()
                        } label: {
                            Text("Import…")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(theme.accent)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(theme.chip))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 12)
            }
        }
    }

    private func syncSection(_ theme: Theme) -> some View {
        let syncOn = model.preferences.syncEnabled
        let canSync = model.preferences.canEnableSync
        let passphraseReady = !syncPassphrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return settingsSection(
            title: "Sync",
            detail: "Off by default. Encrypted packages go in a folder you choose — often one in iCloud Drive. The passphrase lives in Keychain so Sync can encrypt those packages. Secrets never sync.",
            symbol: "arrow.triangle.2.circlepath",
            theme: theme
        ) {
            VStack(spacing: 0) {
                settingsRow(isActive: syncOn, theme: theme) {
                    settingsLabel(
                        title: "Sync across Macs",
                        detail: "Turn on only after you choose a folder and set a passphrase.",
                        theme: theme
                    )
                } trailing: {
                    Toggle("Sync across Macs", isOn: syncEnabledBinding)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .disabled(!canSync && !syncOn)
                        .help(canSync
                              ? "Sync encrypted history and snippets through the chosen folder"
                              : "Choose a folder and set a passphrase first")
                }

                settingsDivider(theme)

                settingsRow(isActive: true, theme: theme) {
                    settingsLabel(
                        title: "Sync folder",
                        detail: syncFolderDetail,
                        theme: theme
                    )
                } trailing: {
                    HStack(spacing: 8) {
                        settingsCapsuleButton(
                            syncFolderNeedsRepick ? "Choose again…" : "Choose…",
                            accent: true,
                            theme: theme
                        ) {
                            model.chooseSyncFolder()
                        }
                        if model.preferences.syncFolderBookmark != nil {
                            settingsCapsuleButton("Clear", accent: false, theme: theme) {
                                model.clearSyncFolder()
                            }
                        }
                    }
                }

                settingsDivider(theme)

                settingsRow(isActive: true, theme: theme) {
                    settingsLabel(
                        title: "Passphrase",
                        detail: passphraseSaved
                            ? "In Keychain on this Mac. Same phrase on every Mac that shares the folder. macOS may ask before Stow reads it."
                            : "Saved in Keychain (not preferences). Encrypts Sync packages only — not ordinary clipboard history.",
                        theme: theme
                    )
                } trailing: {
                    HStack(spacing: 8) {
                        HStack(spacing: 6) {
                            Group {
                                if showSyncPassphrase {
                                    TextField("Passphrase", text: $syncPassphrase)
                                } else {
                                    SecureField("Passphrase", text: $syncPassphrase)
                                }
                            }
                            .textFieldStyle(.plain)
                            .frame(width: 120)
                            Button {
                                showSyncPassphrase.toggle()
                            } label: {
                                Image(systemName: showSyncPassphrase ? "eye.slash" : "eye")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(theme.secondary)
                                    .frame(width: 22, height: 22)
                            }
                            .buttonStyle(.plain)
                            .help(showSyncPassphrase ? "Hide passphrase" : "Show passphrase")
                        }
                        .padding(.leading, 10)
                        .padding(.trailing, 6)
                        .padding(.vertical, 5)
                        .background(theme.chip, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                        settingsCapsuleButton(
                            passphraseSaved ? "Update" : "Save",
                            accent: true,
                            isEnabled: passphraseReady,
                            theme: theme
                        ) {
                            confirmKeychainPassphraseSave()
                        }
                        if passphraseSaved {
                            settingsCapsuleButton("Clear", accent: false, theme: theme) {
                                model.clearSyncPassphrase()
                                syncPassphrase = ""
                                showSyncPassphrase = false
                                passphraseSaved = model.preferences.syncPassphraseConfigured
                            }
                        }
                    }
                    .layoutPriority(1)
                }

                settingsDivider(theme)

                settingsRow(isActive: syncOn && model.preferences.syncHistory, theme: theme) {
                    settingsLabel(
                        title: "Sync history",
                        detail: "Clipboard history and images. Secret-like clips are left out.",
                        theme: theme
                    )
                } trailing: {
                    Toggle(
                        "Sync history",
                        isOn: Binding(
                            get: { model.preferences.syncHistory },
                            set: { model.preferences.syncHistory = $0 }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .disabled(!syncOn)
                }

                settingsDivider(theme)

                settingsRow(isActive: syncOn && model.preferences.syncSnippets, theme: theme) {
                    settingsLabel(
                        title: "Sync snippets",
                        detail: "Snippets and boards. Independent of history sync.",
                        theme: theme
                    )
                } trailing: {
                    Toggle(
                        "Sync snippets",
                        isOn: Binding(
                            get: { model.preferences.syncSnippets },
                            set: { model.preferences.syncSnippets = $0 }
                        )
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .disabled(!syncOn)
                }

                settingsDivider(theme)

                settingsRow(isActive: canSync, theme: theme) {
                    settingsLabel(
                        title: "Status",
                        detail: model.syncStatus.title,
                        theme: theme
                    )
                } trailing: {
                    HStack(spacing: 8) {
                        settingsCapsuleButton(
                            "Restore",
                            accent: false,
                            isEnabled: canSync,
                            theme: theme
                        ) {
                            model.restoreFromSyncFolder()
                        }
                        settingsCapsuleButton(
                            "Sync now",
                            accent: true,
                            isEnabled: canSync,
                            theme: theme
                        ) {
                            model.syncNow()
                        }
                    }
                }
            }
        }
    }

    private func settingsRow<Leading: View, Trailing: View>(
        isActive: Bool = true,
        theme: Theme,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(alignment: .center, spacing: 14) {
            leading()
            Spacer(minLength: 12)
            trailing()
        }
        .padding(.vertical, 12)
        .opacity(isActive ? 1 : 0.42)
        .animation(.easeOut(duration: 0.15), value: isActive)
    }

    private func settingsLabel(title: String, detail: String, theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
            Text(detail)
                .font(.system(size: 11))
                .foregroundStyle(theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .lineLimit(3)
        }
        .multilineTextAlignment(.leading)
    }

    private func confirmKeychainPassphraseSave() {
        let alert = NSAlert()
        alert.messageText = SyncKeychain.accessExplanationTitle
        alert.informativeText = SyncKeychain.accessExplanationBody
            + "\n\nContinue saves the passphrase to Keychain. macOS may ask once more to allow Stow."
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Save in Keychain")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        model.setSyncPassphrase(syncPassphrase)
        syncPassphrase = ""
        showSyncPassphrase = false
        passphraseSaved = model.preferences.syncPassphraseConfigured
    }

    private func settingsCapsuleButton(
        _ title: String,
        accent: Bool,
        isEnabled: Bool = true,
        theme: Theme,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(accent ? theme.accent : theme.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(theme.chip))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.42)
        .animation(.easeOut(duration: 0.15), value: isEnabled)
    }

    private func retentionPicker(
        title: String,
        detail: String,
        selection: Binding<Int>,
        theme: Theme
    ) -> some View {
        let current = RetentionOption.allCases.first(where: { $0.days == selection.wrappedValue })?.title
            ?? "Forever"
        return HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Menu {
                ForEach(RetentionOption.allCases) { option in
                    Button(option.title) {
                        selection.wrappedValue = option.days
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Text(current)
                        .font(.system(size: 12, weight: .semibold))
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                }
                .foregroundStyle(theme.accent)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(theme.chip))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
        }
        .padding(.vertical, 12)
    }

    private func trustSection(_ theme: Theme) -> some View {
        settingsSection(
            title: "Trust",
            detail: "Touch ID after idle, short-lived codes, ignore patterns, and a cap on huge copies.",
            symbol: "lock.shield",
            theme: theme
        ) {
            VStack(spacing: 0) {
                settingsToggle(
                    title: "Require Touch ID after idle",
                    detail: "After your Mac has been idle — or the screen locks — open the panel or library only after Touch ID or your password.",
                    isOn: Binding(
                        get: { model.preferences.touchIDAfterIdleEnabled },
                        set: { model.preferences.touchIDAfterIdleEnabled = $0 }
                    ),
                    theme: theme
                )
                if model.preferences.touchIDAfterIdleEnabled {
                    settingsDivider(theme)
                    HStack(alignment: .center, spacing: 14) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Idle for")
                                .font(.system(size: 13, weight: .medium))
                            Text("How long the Mac must sit unused before Stow asks again.")
                                .font(.system(size: 11))
                                .foregroundStyle(theme.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 12)
                        Picker("Idle for", selection: idleLockBinding) {
                            ForEach(HistoryAccessPolicy.idleMinuteChoices, id: \.self) { minutes in
                                Text(idleLabel(minutes)).tag(minutes)
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: 160)
                    }
                    .padding(.vertical, 14)
                }
                settingsDivider(theme)
                settingsToggle(
                    title: "Expire short codes",
                    detail: "Matching copies leave history after a short time. Pins stay until you unpin them.",
                    isOn: Binding(
                        get: { model.preferences.shortCodeExpiryEnabled },
                        set: { model.preferences.shortCodeExpiryEnabled = $0 }
                    ),
                    theme: theme
                )
                if model.preferences.shortCodeExpiryEnabled {
                    settingsDivider(theme)
                    HStack(alignment: .center, spacing: 14) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Match")
                                .font(.system(size: 13, weight: .medium))
                            Text(model.preferences.shortCodePattern.detail)
                                .font(.system(size: 11))
                                .foregroundStyle(theme.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 12)
                        Picker("Match", selection: shortCodePatternBinding) {
                            ForEach(ShortCodePattern.allCases) { pattern in
                                Text(pattern.title).tag(pattern)
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: 180)
                    }
                    .padding(.vertical, 14)
                    settingsDivider(theme)
                    HStack(alignment: .center, spacing: 14) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Remove after")
                                .font(.system(size: 13, weight: .medium))
                            Text("How long a matching copy stays in history.")
                                .font(.system(size: 11))
                                .foregroundStyle(theme.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 12)
                        Picker("Remove after", selection: shortCodeLifetimeBinding) {
                            ForEach(ShortCodePolicy.lifetimeChoices, id: \.self) { seconds in
                                Text(ShortCodePolicy.lifetimeTitle(seconds)).tag(seconds)
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: 160)
                    }
                    .padding(.vertical, 14)
                }
                settingsDivider(theme)
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Ignore patterns")
                            .font(.system(size: 13, weight: .medium))
                        Text("Matching copies are never stored. Use plain text, *contains*, or /regex/.")
                            .font(.system(size: 11))
                            .foregroundStyle(theme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if model.preferences.ignorePatterns.isEmpty {
                        emptyHint("No patterns yet.", theme: theme)
                    } else {
                        FlowWrap(spacing: 6) {
                            ForEach(model.preferences.ignorePatterns, id: \.self) { pattern in
                                HStack(spacing: 6) {
                                    Text(pattern)
                                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                                    Button {
                                        model.removeIgnorePattern(pattern)
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 8, weight: .bold))
                                    }
                                    .buttonStyle(.plain)
                                }
                                .foregroundStyle(theme.accent)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(theme.chipActive))
                            }
                        }
                    }
                    HStack(spacing: 8) {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(theme.secondary)
                        TextField("password or /utm_\\w+/", text: $ignorePatternDraft)
                            .textFieldStyle(.plain)
                            .focused($ignorePatternFocused)
                            .onSubmit(addIgnorePattern)
                        Button("Add") {
                            addIgnorePattern()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .disabled(IgnorePatternPolicy.normalize(ignorePatternDraft) == nil)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 11)
                    .background(theme.chip, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(ignorePatternFocused ? theme.accent.opacity(0.35) : theme.separator)
                    )
                }
                .padding(.vertical, 14)
                settingsDivider(theme)
                settingsToggle(
                    title: "Limit large copies",
                    detail: "Huge images and files stay off disk as a reference, or are skipped entirely.",
                    isOn: Binding(
                        get: { model.preferences.largeCopyCapEnabled },
                        set: { model.preferences.largeCopyCapEnabled = $0 }
                    ),
                    theme: theme
                )
                if model.preferences.largeCopyCapEnabled {
                    settingsDivider(theme)
                    HStack(alignment: .center, spacing: 14) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Larger than")
                                .font(.system(size: 13, weight: .medium))
                            Text("Compared to what Stow would store, including referenced file sizes.")
                                .font(.system(size: 11))
                                .foregroundStyle(theme.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 12)
                        Picker("Larger than", selection: largeCopyMaxBytesBinding) {
                            ForEach(LargeCopyPolicy.maxByteChoices, id: \.self) { bytes in
                                Text(LargeCopyPolicy.maxBytesTitle(bytes)).tag(bytes)
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: 140)
                    }
                    .padding(.vertical, 14)
                    settingsDivider(theme)
                    HStack(alignment: .center, spacing: 14) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("When over the limit")
                                .font(.system(size: 13, weight: .medium))
                            Text(model.preferences.largeCopyMode.detail)
                                .font(.system(size: 11))
                                .foregroundStyle(theme.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 12)
                        Picker("When over the limit", selection: largeCopyModeBinding) {
                            ForEach(LargeCopyMode.allCases) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: 180)
                    }
                    .padding(.vertical, 14)
                }
            }
        }
    }

    private var largeCopyMaxBytesBinding: Binding<Int> {
        Binding(
            get: { model.preferences.largeCopyMaxBytes },
            set: { model.preferences.largeCopyMaxBytes = LargeCopyPolicy.normalizedMaxBytes($0) }
        )
    }

    private var largeCopyModeBinding: Binding<LargeCopyMode> {
        Binding(
            get: { model.preferences.largeCopyMode },
            set: { model.preferences.largeCopyMode = $0 }
        )
    }

    private var shortCodePatternBinding: Binding<ShortCodePattern> {
        Binding(
            get: { model.preferences.shortCodePattern },
            set: { model.preferences.shortCodePattern = $0 }
        )
    }

    private var shortCodeLifetimeBinding: Binding<Int> {
        Binding(
            get: { model.preferences.shortCodeLifetimeSeconds },
            set: { model.preferences.shortCodeLifetimeSeconds = ShortCodePolicy.normalizedLifetimeSeconds($0) }
        )
    }

    private var idleLockBinding: Binding<Int> {
        Binding(
            get: { model.preferences.idleLockMinutes },
            set: { model.preferences.idleLockMinutes = HistoryAccessPolicy.normalizedIdleMinutes($0) }
        )
    }

    private func idleLabel(_ minutes: Int) -> String {
        minutes == 1 ? "1 minute" : "\(minutes) minutes"
    }

    private func privacySection(_ theme: Theme) -> some View {
        settingsSection(
            title: "Never record",
            detail: "Apps on this list never write to history.",
            symbol: "eye.slash",
            theme: theme
        ) {
            settingsRow(isActive: true, theme: theme) {
                settingsLabel(
                    title: "Universal Clipboard",
                    detail: "Keep copies that arrive from your iPhone or iPad. Turn off to ignore them.",
                    theme: theme
                )
            } trailing: {
                Toggle(
                    "Universal Clipboard",
                    isOn: Binding(
                        get: { model.preferences.includeUniversalClipboard },
                        set: { model.preferences.includeUniversalClipboard = $0 }
                    )
                )
                .labelsHidden()
                .toggleStyle(.switch)
            }

            settingsDivider(theme)

            if model.preferences.excludedApps.isEmpty {
                emptyHint("No apps excluded yet.", theme: theme)
            } else {
                VStack(spacing: 10) {
                    ForEach(model.preferences.excludedApps) { app in
                        HStack(spacing: 12) {
                            Image(systemName: "app.dashed")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(theme.accent)
                                .frame(width: 30, height: 30)
                                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.chip))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(app.name)
                                    .font(.system(size: 13, weight: .medium))
                                Text(app.bundleID)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(theme.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Button {
                                model.removeExcludedApp(app)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(theme.secondary)
                                    .frame(width: 26, height: 26)
                                    .background(Circle().fill(theme.chip))
                            }
                            .buttonStyle(.plain)
                            .help("Remove \(app.name)")
                        }
                        .padding(12)
                        .background(theme.chip.opacity(0.65), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }

            HStack(spacing: 10) {
                settingsAction("Exclude last app", symbol: "minus.circle", theme: theme) {
                    model.excludeCurrentApp()
                }
                settingsAction("Pause last app 1h", symbol: "pause.circle", theme: theme) {
                    model.pauseFrontAppForOneHour()
                }
            }
            .padding(.top, 8)
        }
    }

    private func pasteboardSection(_ theme: Theme) -> some View {
        settingsSection(
            title: "Ignored pasteboard types",
            detail: "Concealed, transient, and password-manager types are always ignored.",
            symbol: "rectangle.on.rectangle.slash",
            theme: theme
        ) {
            if model.preferences.extraIgnoredPasteboardTypes.isEmpty {
                emptyHint("No extra types yet.", theme: theme)
            } else {
                FlowWrap(spacing: 6) {
                    ForEach(model.preferences.extraIgnoredPasteboardTypes, id: \.self) { type in
                        HStack(spacing: 6) {
                            Text(type)
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                            Button {
                                model.removeIgnoredType(type)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 8, weight: .bold))
                            }
                            .buttonStyle(.plain)
                        }
                        .foregroundStyle(theme.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(theme.chipActive))
                    }
                }
            }

            HStack(spacing: 8) {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(theme.secondary)
                TextField("com.example.custom-type", text: $ignoredType)
                    .textFieldStyle(.plain)
                    .focused($ignoredFocused)
                    .onSubmit(addIgnoredType)
                Button("Add") {
                    addIgnoredType()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(ignoredType.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .background(theme.chip, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(ignoredFocused ? theme.accent.opacity(0.35) : theme.separator)
            )
            .padding(.top, 8)
        }
    }

    private func accessSection(_ theme: Theme) -> some View {
        settingsSection(
            title: "Accessibility",
            detail: "Paste permission, Reduce Motion, larger rows, and remembering which display the panel used.",
            symbol: "hand.raised",
            theme: theme
        ) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Reduce Motion in System Settings skips panel fade and list animations. Large rows live under Window → Row density. The quick panel reopens on the display where you left it.")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    AccessibilityClient.openSettings()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "gearshape")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(theme.accent)
                            .frame(width: 32, height: 32)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(theme.chipActive))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Open Accessibility Settings")
                                .font(.system(size: 13, weight: .medium))
                            Text("System Settings → Privacy & Security")
                                .font(.system(size: 11))
                                .foregroundStyle(theme.secondary)
                        }
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(theme.secondary)
                    }
                    .padding(4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open Accessibility Settings")
                .accessibilityHint("Opens System Settings Privacy and Security")
            }
        }
    }

    private func settingsSection<Content: View>(
        title: String,
        detail: String,
        symbol: String,
        theme: Theme,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.accent)
                    .frame(width: 30, height: 30)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme.chipActive))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 14, weight: .semibold))
                    Text(detail)
                        .font(.system(size: 11))
                        .foregroundStyle(theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            VStack(alignment: .leading, spacing: 14) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(theme.separator)
            )
            .shadow(color: theme.shadow.opacity(0.45), radius: 14, y: 6)
        }
    }

    private func settingsToggle(title: String, detail: String, isOn: Binding<Bool>, theme: Theme) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
        }
        .padding(.vertical, 12)
        .opacity(isOn.wrappedValue ? 1 : 0.42)
        .animation(.easeOut(duration: 0.15), value: isOn.wrappedValue)
    }

    private func settingsDivider(_ theme: Theme) -> some View {
        Rectangle()
            .fill(theme.separator)
            .frame(height: 1)
    }

    private func settingsAction(_ title: String, symbol: String, theme: Theme, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                Text(title)
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(theme.accent)
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(theme.chip, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func emptyHint(_ text: String, theme: Theme) -> some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(theme.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)
    }

    private func addIgnorePattern() {
        model.addIgnorePattern(ignorePatternDraft)
        ignorePatternDraft = ""
    }

    private func addIgnoredType() {
        model.addIgnoredType(ignoredType)
        ignoredType = ""
    }

    private var syncFolderNeedsRepick: Bool {
        if case .error(let message) = model.syncStatus {
            return message.localizedCaseInsensitiveContains("choose")
                && message.localizedCaseInsensitiveContains("folder")
        }
        return false
    }

    private var syncFolderDetail: String {
        if syncFolderNeedsRepick {
            return "macOS needs you to pick the folder again so Stow can keep accessing it."
        }
        return model.preferences.syncFolderDisplayPath ?? "No folder chosen yet."
    }

    private func apply(_ event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard flags.contains(.command) || flags.contains(.option) || flags.contains(.control) else { return }
        if event.keyCode == KeyCode.escape {
            recording = false
            recordingSlotIndex = nil
            return
        }
        let modifiers = HotkeyController.carbonModifiers(from: flags)
        let label = HotkeyController.label(
            keyCode: event.keyCode,
            flags: flags,
            characters: event.charactersIgnoringModifiers
        )
        var updated = model.preferences
        updated.hotkeyKeyCode = UInt32(event.keyCode)
        updated.hotkeyCarbonModifiers = modifiers
        updated.hotkeyLabel = label
        model.preferences = updated
        model.activeHotkeyLabel = label
        recording = false
    }

    private func applySlot(_ event: NSEvent, index: Int) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if event.keyCode == KeyCode.escape {
            recordingSlotIndex = nil
            return
        }
        guard flags.contains(.command) || flags.contains(.option) || flags.contains(.control) else { return }
        let modifiers = HotkeyController.carbonModifiers(from: flags)
        let label = HotkeyController.label(
            keyCode: event.keyCode,
            flags: flags,
            characters: event.charactersIgnoringModifiers
        )
        model.updateSlotHotkey(
            index: index,
            keyCode: UInt32(event.keyCode),
            carbonModifiers: modifiers,
            label: label
        )
        recordingSlotIndex = nil
    }
}

struct ArchiveExportPickerView: View {
    var clips: [Clip]
    var theme: Theme
    var onExport: (Set<String>) -> Void
    var onCancel: () -> Void

    @State private var excludedContentHashes: Set<String> = []

    private var includedCount: Int {
        clips.count - excludedContentHashes.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Choose clips to export")
                        .font(.system(size: 14, weight: .semibold))
                    Text("Uncheck a clip to leave it out. Snippets and boards still export.")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.secondary)
                }
                Spacer()
            }
            .padding(14)

            HStack(spacing: 10) {
                Button("Include all") { excludedContentHashes = [] }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(excludedContentHashes.isEmpty)
                Button("Exclude all") {
                    excludedContentHashes = Set(clips.map(\.contentHash))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(excludedContentHashes.count == clips.count)
                Spacer()
                Text("\(includedCount) of \(clips.count)")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(theme.secondary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 8)

            List {
                ForEach(clips) { clip in
                    Toggle(isOn: binding(for: clip.contentHash)) {
                        HStack(spacing: 10) {
                            Image(systemName: clip.kind.symbolName)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(theme.accent)
                                .frame(width: 24, height: 24)
                                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(theme.chip))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(clip.preview.isEmpty ? clip.kind.title : clip.preview)
                                    .font(.system(size: 12, weight: .medium))
                                    .lineLimit(1)
                                Text("\(clip.sourceAppName) · \(clip.kind.title)")
                                    .font(.system(size: 11))
                                    .foregroundStyle(theme.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .toggleStyle(.checkbox)
                    .listRowBackground(Color.clear)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)

            HStack {
                Spacer()
                Button("Cancel", action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button("Export…") {
                    onExport(excludedContentHashes)
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
            .padding(14)
        }
        .frame(width: 480, height: 520)
    }

    private func binding(for contentHash: String) -> Binding<Bool> {
        Binding(
            get: { !excludedContentHashes.contains(contentHash) },
            set: { included in
                if included {
                    excludedContentHashes.remove(contentHash)
                } else {
                    excludedContentHashes.insert(contentHash)
                }
            }
        )
    }
}

private enum RetentionOption: Int, CaseIterable, Identifiable {
    case forever = 0
    case oneDay = 1
    case oneWeek = 7
    case twoWeeks = 14
    case oneMonth = 30
    case threeMonths = 90
    case oneYear = 365

    var id: Int { rawValue }
    var days: Int { rawValue }

    var title: String {
        switch self {
        case .forever: "Forever"
        case .oneDay: "1 day"
        case .oneWeek: "7 days"
        case .twoWeeks: "14 days"
        case .oneMonth: "30 days"
        case .threeMonths: "90 days"
        case .oneYear: "1 year"
        }
    }
}

/// Simple wrapping layout for ignored-type chips.
private struct FlowWrap: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var width: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            width = max(width, x + size.width)
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
        }
        return CGSize(width: maxWidth.isFinite ? maxWidth : width, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// Stops the system scroll view from painting a lighter gray behind Settings.
private struct ClearScrollBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            guard let scroll = nsView.enclosingScrollView else { return }
            scroll.drawsBackground = false
            scroll.backgroundColor = .clear
            scroll.contentView.drawsBackground = false
        }
    }
}

/// Listens for one shortcut while Settings is recording.
private struct ShortcutRecorder: NSViewRepresentable {
    @Binding var isRecording: Bool
    var onEvent: (NSEvent) -> Void

    func makeNSView(context: Context) -> RecorderView {
        let view = RecorderView()
        view.onEvent = onEvent
        return view
    }

    func updateNSView(_ view: RecorderView, context: Context) {
        view.isRecording = isRecording
        view.onEvent = onEvent
        HotkeyController.passThrough = isRecording
    }
}

private final class RecorderView: NSView {
    var isRecording = false
    var onEvent: ((NSEvent) -> Void)?
    private var monitor: Any?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        install()
    }

    private func install() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            let shouldConsume = self.isRecording && event.window === self.window
            guard shouldConsume else { return event }
            if event.keyCode == KeyCode.escape {
                self.onEvent?(event)
                return nil
            }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard flags.contains(.command) || flags.contains(.option) || flags.contains(.control) else {
                return event
            }
            self.onEvent?(event)
            return nil
        }
    }
}
