import Foundation

struct ExcludedApp: Codable, Equatable, Identifiable, Sendable {
    var bundleID: String
    var name: String
    var id: String { bundleID }
}

struct Preferences: Codable, Equatable, Sendable {
    var excludedApps: [ExcludedApp] = []
    var extraIgnoredPasteboardTypes: [String] = []
    var manuallyPaused: Bool = false
    var pauseUntil: Date? = nil
    var frontAppPauseBundleID: String? = nil
    var frontAppPauseName: String? = nil
    var frontAppPauseUntil: Date? = nil
    var ignoreNextCopy: Bool = false
    var showShortcutFooter: Bool = true
    var keepPanelOpen: Bool = false
    /// After Option-Return paste, put the previous system clipboard back.
    var oneShotPaste: Bool = false
    /// Compact, comfortable, or large list rows.
    var rowDensity: RowDensity = .comfortable
    /// Collapse consecutive same-app copies a few seconds apart into one session row.
    var groupCopyBursts: Bool = true
    /// Last display the quick panel used (`NSScreen` display ID).
    var lastQuickPanelDisplayID: UInt32? = nil
    var lastQuickPanelOriginX: Double? = nil
    var lastQuickPanelOriginY: Double? = nil
    var hasSeenFirstRun: Bool = false
    /// Days to keep unpinned text-like clips. `0` means keep forever.
    var textRetentionDays: Int = 0
    /// Days to keep unpinned image clips. `0` means keep forever.
    var imageRetentionDays: Int = 0
    /// When on, typing a marked snippet abbreviation expands it. Unmarked snippets stay inert.
    var abbreviationExpansionEnabled: Bool = true
    var hotkeyKeyCode: UInt32 = 8
    var hotkeyCarbonModifiers: UInt32 = 768
    var hotkeyLabel: String = "⌘⇧C"

    /// Folder sync is off until the user enables it.
    var syncEnabled: Bool = false
    var syncHistory: Bool = true
    var syncSnippets: Bool = true
    /// Security-scoped bookmark for the chosen sync folder.
    var syncFolderBookmark: Data? = nil
    /// Display path shown in Settings (bookmark is the source of truth).
    var syncFolderDisplayPath: String? = nil
    /// Passphrase was saved to Keychain. Avoids probing Keychain just to enable the Sync toggle.
    var syncPassphraseConfigured: Bool = false
    /// When off, copies arriving via Universal Clipboard (iPhone / iPad) are not recorded.
    var includeUniversalClipboard: Bool = true
    /// Front app can open a board first and choose plain vs rich paste.
    var perAppContextRules: [PerAppContextRule] = []
    /// When Focus is on (named modes are not readable on macOS).
    var focusOnDefaults: FocusContextDefaults = FocusContextDefaults()
    /// When Focus is off.
    var focusOffDefaults: FocusContextDefaults = FocusContextDefaults()
    /// After selecting text in another app, show a small chip for plain copy / save as snippet.
    var selectionChipEnabled: Bool = false
    /// After the Mac has been idle, opening the panel or library requires Touch ID / password.
    var touchIDAfterIdleEnabled: Bool = false
    /// Minutes of idle before Touch ID is required. One of 1, 5, 15, 30.
    var idleLockMinutes: Int = HistoryAccessPolicy.defaultIdleMinutes
    /// Matching OTP-style copies are removed from history after a short lifetime.
    var shortCodeExpiryEnabled: Bool = false
    var shortCodePattern: ShortCodePattern = .sixDigit
    /// One of 30, 60, 300, 900.
    var shortCodeLifetimeSeconds: Int = ShortCodePolicy.defaultLifetimeSeconds
    /// User patterns that never enter history (literal / `*contains*` / `/regex/`). Empty by default.
    var ignorePatterns: [String] = []
    /// Cap how large a single copy can be before skip or reference-only storage.
    /// On by default so one huge paste cannot fill the disk; Skip vs reference stays under Settings → Trust.
    var largeCopyCapEnabled: Bool = true
    /// One of LargeCopyPolicy.maxByteChoices.
    var largeCopyMaxBytes: Int = LargeCopyPolicy.defaultMaxBytes
    var largeCopyMode: LargeCopyMode = .reference

    private static let defaultsKey = "Stow.Preferences"

    enum CodingKeys: String, CodingKey {
        case excludedApps, extraIgnoredPasteboardTypes, manuallyPaused, pauseUntil
        case frontAppPauseBundleID, frontAppPauseName, frontAppPauseUntil, ignoreNextCopy
        case showShortcutFooter, keepPanelOpen, oneShotPaste, rowDensity, groupCopyBursts, hasSeenFirstRun
        case textRetentionDays, imageRetentionDays, abbreviationExpansionEnabled
        case hotkeyKeyCode, hotkeyCarbonModifiers, hotkeyLabel
        case syncEnabled, syncHistory, syncSnippets, syncFolderBookmark, syncFolderDisplayPath
        case syncPassphraseConfigured
        case includeUniversalClipboard
        case perAppContextRules, focusOnDefaults, focusOffDefaults, selectionChipEnabled
        case touchIDAfterIdleEnabled, idleLockMinutes
        case shortCodeExpiryEnabled, shortCodePattern, shortCodeLifetimeSeconds
        case ignorePatterns
        case largeCopyCapEnabled, largeCopyMaxBytes, largeCopyMode
        case lastQuickPanelDisplayID, lastQuickPanelOriginX, lastQuickPanelOriginY
    }

    private enum LegacyCodingKeys: String, CodingKey {
        case compactRows
    }

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        excludedApps = try container.decodeIfPresent([ExcludedApp].self, forKey: .excludedApps) ?? []
        extraIgnoredPasteboardTypes = try container.decodeIfPresent([String].self, forKey: .extraIgnoredPasteboardTypes) ?? []
        manuallyPaused = try container.decodeIfPresent(Bool.self, forKey: .manuallyPaused) ?? false
        pauseUntil = try container.decodeIfPresent(Date.self, forKey: .pauseUntil)
        frontAppPauseBundleID = try container.decodeIfPresent(String.self, forKey: .frontAppPauseBundleID)
        frontAppPauseName = try container.decodeIfPresent(String.self, forKey: .frontAppPauseName)
        frontAppPauseUntil = try container.decodeIfPresent(Date.self, forKey: .frontAppPauseUntil)
        ignoreNextCopy = try container.decodeIfPresent(Bool.self, forKey: .ignoreNextCopy) ?? false
        showShortcutFooter = try container.decodeIfPresent(Bool.self, forKey: .showShortcutFooter) ?? true
        keepPanelOpen = try container.decodeIfPresent(Bool.self, forKey: .keepPanelOpen) ?? false
        oneShotPaste = try container.decodeIfPresent(Bool.self, forKey: .oneShotPaste) ?? false
        if let density = try container.decodeIfPresent(RowDensity.self, forKey: .rowDensity) {
            rowDensity = density
        } else {
            let legacy = try decoder.container(keyedBy: LegacyCodingKeys.self)
            rowDensity = RowDensity.migrating(
                fromCompactRows: try legacy.decodeIfPresent(Bool.self, forKey: .compactRows)
            )
        }
        groupCopyBursts = try container.decodeIfPresent(Bool.self, forKey: .groupCopyBursts) ?? true
        hasSeenFirstRun = try container.decodeIfPresent(Bool.self, forKey: .hasSeenFirstRun) ?? false
        textRetentionDays = Self.normalizedRetention(
            try container.decodeIfPresent(Int.self, forKey: .textRetentionDays) ?? 0
        )
        imageRetentionDays = Self.normalizedRetention(
            try container.decodeIfPresent(Int.self, forKey: .imageRetentionDays) ?? 0
        )
        abbreviationExpansionEnabled = try container.decodeIfPresent(Bool.self, forKey: .abbreviationExpansionEnabled) ?? true
        hotkeyKeyCode = try container.decodeIfPresent(UInt32.self, forKey: .hotkeyKeyCode) ?? 8
        hotkeyCarbonModifiers = try container.decodeIfPresent(UInt32.self, forKey: .hotkeyCarbonModifiers) ?? 768
        hotkeyLabel = try container.decodeIfPresent(String.self, forKey: .hotkeyLabel) ?? "⌘⇧C"
        syncEnabled = try container.decodeIfPresent(Bool.self, forKey: .syncEnabled) ?? false
        syncHistory = try container.decodeIfPresent(Bool.self, forKey: .syncHistory) ?? true
        syncSnippets = try container.decodeIfPresent(Bool.self, forKey: .syncSnippets) ?? true
        syncFolderBookmark = try container.decodeIfPresent(Data.self, forKey: .syncFolderBookmark)
        syncFolderDisplayPath = try container.decodeIfPresent(String.self, forKey: .syncFolderDisplayPath)
        // Legacy: Sync was already on, so a passphrase must have been saved — do not probe Keychain here.
        if let configured = try container.decodeIfPresent(Bool.self, forKey: .syncPassphraseConfigured) {
            syncPassphraseConfigured = configured
        } else {
            syncPassphraseConfigured = syncEnabled && syncFolderBookmark != nil
        }
        includeUniversalClipboard = try container.decodeIfPresent(Bool.self, forKey: .includeUniversalClipboard) ?? true
        perAppContextRules = try container.decodeIfPresent([PerAppContextRule].self, forKey: .perAppContextRules) ?? []
        focusOnDefaults = try container.decodeIfPresent(FocusContextDefaults.self, forKey: .focusOnDefaults) ?? FocusContextDefaults()
        focusOffDefaults = try container.decodeIfPresent(FocusContextDefaults.self, forKey: .focusOffDefaults) ?? FocusContextDefaults()
        selectionChipEnabled = try container.decodeIfPresent(Bool.self, forKey: .selectionChipEnabled) ?? false
        touchIDAfterIdleEnabled = try container.decodeIfPresent(Bool.self, forKey: .touchIDAfterIdleEnabled) ?? false
        idleLockMinutes = HistoryAccessPolicy.normalizedIdleMinutes(
            try container.decodeIfPresent(Int.self, forKey: .idleLockMinutes) ?? HistoryAccessPolicy.defaultIdleMinutes
        )
        shortCodeExpiryEnabled = try container.decodeIfPresent(Bool.self, forKey: .shortCodeExpiryEnabled) ?? false
        shortCodePattern = try container.decodeIfPresent(ShortCodePattern.self, forKey: .shortCodePattern) ?? .sixDigit
        shortCodeLifetimeSeconds = ShortCodePolicy.normalizedLifetimeSeconds(
            try container.decodeIfPresent(Int.self, forKey: .shortCodeLifetimeSeconds)
                ?? ShortCodePolicy.defaultLifetimeSeconds
        )
        ignorePatterns = try container.decodeIfPresent([String].self, forKey: .ignorePatterns) ?? []
        largeCopyCapEnabled = try container.decodeIfPresent(Bool.self, forKey: .largeCopyCapEnabled) ?? true
        largeCopyMaxBytes = LargeCopyPolicy.normalizedMaxBytes(
            try container.decodeIfPresent(Int.self, forKey: .largeCopyMaxBytes)
                ?? LargeCopyPolicy.defaultMaxBytes
        )
        largeCopyMode = try container.decodeIfPresent(LargeCopyMode.self, forKey: .largeCopyMode) ?? .reference
        lastQuickPanelDisplayID = try container.decodeIfPresent(UInt32.self, forKey: .lastQuickPanelDisplayID)
        lastQuickPanelOriginX = try container.decodeIfPresent(Double.self, forKey: .lastQuickPanelOriginX)
        lastQuickPanelOriginY = try container.decodeIfPresent(Double.self, forKey: .lastQuickPanelOriginY)
    }

    private static let retentionChoices = [0, 1, 7, 14, 30, 90, 365]

    private static func normalizedRetention(_ days: Int) -> Int {
        retentionChoices.contains(days) ? days : 0
    }

    var canEnableSync: Bool {
        syncFolderBookmark != nil && syncPassphraseConfigured
    }

    static func load(defaults: UserDefaults = .standard) -> Preferences {
        guard let data = defaults.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode(Preferences.self, from: data) else {
            return Preferences()
        }
        return decoded
    }

    func save(defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: Self.defaultsKey)
    }
}
