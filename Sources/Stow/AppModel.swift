import AppKit
import Foundation
import UniformTypeIdentifiers

struct UndoState: Equatable {
    var clips: [Clip]
    var snippets: [Snippet]
    var message: String
    var deadline: Date
}

struct ArchiveExportPickerState: Identifiable, Equatable {
    var id = UUID()
    var clips: [Clip]
}

enum CaptureSkipReason: Equatable, Sendable {
    case secret(SecretDetector.Reason)
    /// Matched user ignore pattern; never offered as Keep.
    case ignorePattern(String)
    /// Over the large-copy cap in Skip mode; Keep stores the full draft.
    case tooLarge(Int)

    var title: String {
        switch self {
        case .secret(let reason):
            return reason.title
        case .ignorePattern:
            return "ignore pattern"
        case .tooLarge:
            return "large copy"
        }
    }

    var allowsKeep: Bool {
        switch self {
        case .secret, .tooLarge: true
        case .ignorePattern: false
        }
    }
}

struct SkippedCapture: Equatable {
    var draft: ClipDraft
    var reason: CaptureSkipReason
}

struct SnippetSection: Identifiable, Equatable {
    var id: String
    var title: String
    var snippets: [Snippet]
}

enum Library: String, CaseIterable, Identifiable, Equatable {
    case history
    case snippets

    var id: String { rawValue }
    var title: String {
        switch self {
        case .history: "History"
        case .snippets: "Snippets"
        }
    }
}

enum CollectionFilter: Equatable, Hashable {
    case all
    case unfiled
    case collection(UUID)
}

struct ClipDiffSession: Equatable, Sendable {
    var older: Clip
    var newer: Clip
    var result: ClipDiffResult?
    var failure: ClipDiff.Failure?
}

enum MenuBarState: Equatable {
    case ready
    case paused
    case ignoringNext
    case skippedSecret
}

@MainActor
@Observable
final class AppModel {
    let store: HistoryStore
    let historyAccess = HistoryAccessController()
    private let syncEngine: SyncEngine

    var preferences: Preferences {
        didSet {
            let hotkeyChanged = oldValue.hotkeyKeyCode != preferences.hotkeyKeyCode
                || oldValue.hotkeyCarbonModifiers != preferences.hotkeyCarbonModifiers
            let layoutChanged = oldValue.rowDensity != preferences.rowDensity
                || oldValue.showShortcutFooter != preferences.showShortcutFooter
            let retentionChanged = oldValue.textRetentionDays != preferences.textRetentionDays
                || oldValue.imageRetentionDays != preferences.imageRetentionDays
            let syncChanged = oldValue.syncEnabled != preferences.syncEnabled
                || oldValue.syncHistory != preferences.syncHistory
                || oldValue.syncSnippets != preferences.syncSnippets
                || oldValue.syncFolderBookmark != preferences.syncFolderBookmark
            preferences.save()
            if hotkeyChanged {
                onHotkeyChange?()
            }
            if layoutChanged {
                relayoutQuickPanel?()
            }
            if retentionChanged {
                enforceStorageRules(force: true)
            }
            if syncChanged {
                syncEngine.apply(preferences: preferences)
            }
            onChromeChange?()
        }
    }

    var library: Library = .history {
        didSet {
            if oldValue != library {
                cancelEditBeforePaste()
                endClipDiff()
            }
        }
    }
    var query = ""
    var chipKind: ClipKind?
    var chipPinned = false
    /// When true, history lists by paste frequency instead of copy time.
    var chipFrequent = false
    var collectionFilter: CollectionFilter = .all
    private(set) var history: [Clip] = []
    private(set) var snippets: [Snippet] = []
    private(set) var collections: [SnippetCollection] = []
    var selectedID: UUID?
    var selection: Set<UUID> = []
    var selectionAnchor: UUID?
    var expandedHashes: Set<String> = []
    var expandedBurstIDs: Set<UUID> = []
    var copiesByHash: [String: [Clip]] = [:]
    var preview: Clip?
    var banner: String?
    var undo: UndoState?
    var skipped: SkippedCapture?
    var showPermission = false
    var showsSettings = false
    var clipBeingEdited: Clip?
    var snippetBeingEdited: Snippet?
    /// Session-only preview text for paste/copy. Does not update the stored clip.
    var previewPasteDraft: String?
    /// Clip or snippet id the draft belongs to.
    private var previewPasteDraftID: UUID?
    var previewEditFocusToken = 0
    /// Explicit two-clip diff session. Cleared when selection no longer has both ids.
    var clipDiff: ClipDiffSession?
    /// Paste mode from the last context-default resolve. Cleared when no rule applies.
    var sessionContextPasteMode: ContextPasteMode?
    var templateFill: TemplateFillRequest?
    /// Carries an explicit one-shot choice across the template fill sheet.
    private var pendingTemplateOneShot: Bool?
    var archiveExportPicker: ArchiveExportPickerState?
    var joinSeparator = ", "
    var focusToken = 0
    var activeHotkeyLabel: String
    var previousApp: NSRunningApplication?
    /// Fixed clipboard registers (named slots). Independent of scrolling history.
    var slots: [ClipSlot] {
        didSet {
            let hotkeysChanged = oldValue.map { "\($0.hotkeyKeyCode)-\($0.hotkeyCarbonModifiers)" }
                != slots.map { "\($0.hotkeyKeyCode)-\($0.hotkeyCarbonModifiers)" }
            SlotStore.save(slots)
            if hotkeysChanged {
                onSlotsHotkeyChange?()
            }
            onChromeChange?()
        }
    }

    var closePanel: (@MainActor (Bool) -> Void)?
    var openSettings: (@MainActor () -> Void)?
    var presentJoinPrompt: (@MainActor () -> Void)?
    var presentTextPrompt: (@MainActor (
        _ title: String,
        _ message: String,
        _ defaultValue: String,
        _ confirmTitle: String,
        _ onConfirm: @escaping @MainActor (String) -> Void
    ) -> Void)?
    var relayoutQuickPanel: (@MainActor () -> Void)?
    var onSlotsHotkeyChange: (@MainActor () -> Void)?
    var stepAside: (@MainActor (_ app: NSRunningApplication, _ keepOpen: Bool) -> Void)?
    var restorePanelAfterPaste: (@MainActor () -> Void)?
    var onHotkeyChange: (@MainActor () -> Void)?
    var onChromeChange: (@MainActor () -> Void)?
    var notePasteboardWrite: (@MainActor () -> Void)?
    var notice: Notice?
    private(set) var storageByteCount = 0
    /// Distinct image hashes still waiting for on-device OCR.
    private(set) var ocrPendingCount = 0
    private(set) var syncStatus: SyncStatus = .idle
    /// True while screen capture / share UI is detected; lists show titles only.
    private(set) var isPresenting = false
    private var noticeTask: Task<Void, Never>?
    private var ocrTask: Task<Void, Never>?
    private var lastStorageEnforceAt: Date?
    private var lastWidgetPauseGeneration = -1
    private var suppressSyncPush = false
    /// History payload currently on the system clipboard because Stow copied or pasted it.
    private var clipboardOriginHash: String?
    /// Stow's own ⌘V (Option-Return) must not count twice.
    private var suppressNextCommandVUse = false

    init(store: HistoryStore) {
        self.store = store
        let engine = SyncEngine(store: store)
        self.syncEngine = engine
        let loaded = Preferences.load()
        preferences = loaded
        slots = SlotStore.load()
        activeHotkeyLabel = loaded.hotkeyLabel
        engine.onStatusChange = { [weak self] status in
            self?.syncStatus = status
        }
        engine.onLibraryMerged = { [weak self] in
            guard let self else { return }
            self.suppressSyncPush = true
            self.refresh()
            self.suppressSyncPush = false
            self.scheduleOCRIndexing()
            self.syncEngine.noteLocalChange(preferences: self.preferences)
        }
        engine.onBookmarkRefreshed = { [weak self] bookmark, path in
            guard let self else { return }
            self.preferences.syncFolderBookmark = bookmark
            self.preferences.syncFolderDisplayPath = path
        }
        store.applyDataProtection()
        refresh()
        enforceStorageRules(force: true)
        scheduleOCRIndexing()
        engine.apply(preferences: loaded)
        syncStatus = engine.status
        // If this Mac was cleared but a sync package still exists, pull it back immediately.
        if loaded.canEnableSync, history.count <= 1 {
            restoreFromSyncFolder()
        }
    }

    var showingFirstRun: Bool {
        !preferences.hasSeenFirstRun || showPermission
    }

    var menuBarState: MenuBarState {
        if isPaused || frontAppPauseIsActive {
            return .paused
        }
        if preferences.ignoreNextCopy {
            return .ignoringNext
        }
        if skipped != nil {
            return .skippedSecret
        }
        return .ready
    }

    var isPaused: Bool {
        if preferences.manuallyPaused { return true }
        if let until = preferences.pauseUntil, until > Date() { return true }
        return false
    }

    var frontAppPauseIsActive: Bool {
        guard let until = preferences.frontAppPauseUntil else { return false }
        return until > Date()
    }

    var extraIgnoredTypes: Set<String> {
        Set(preferences.extraIgnoredPasteboardTypes)
    }

    var visibleHistory: [Clip] {
        let parsed = SearchQuery.parse(query).merging(kind: chipKind, pinned: chipPinned)
        let now = Date()
        return history.filter { parsed.matches($0, now: now) }
    }

    /// Bursts only when browsing the chronological list with no search text.
    var shouldGroupCopyBursts: Bool {
        preferences.groupCopyBursts
            && !chipFrequent
            && query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var historySections: [HistorySection] {
        if chipFrequent {
            return HistoryOrganizer.frequentSections(clips: visibleHistory)
        }
        let gap = shouldGroupCopyBursts ? CopyBurst.defaultGap : nil
        return HistoryOrganizer.sections(clips: visibleHistory, now: Date(), burstGap: gap)
    }

    var flattenedHistory: [Clip] {
        HistoryOrganizer.flattenedRepresentatives(historySections, expandedBurstIDs: expandedBurstIDs)
    }

    /// Every clip currently shown in history sections, including collapsed burst members.
    var allHistoryMembers: [Clip] {
        HistoryOrganizer.flattened(historySections)
    }

    var visibleSnippets: [Snippet] {
        let parsed = effectiveQuery
        let names = Dictionary(uniqueKeysWithValues: collections.map { ($0.id, $0.name) })
        let filtered = snippets.filter { snippet in
            guard matchesCollectionFilter(snippet) else { return false }
            return parsed.matches(snippet) { names[$0] }
        }
        guard parsed.terms.count == 1, let term = parsed.terms.first?.lowercased() else {
            return filtered
        }
        return filtered.sorted { lhs, rhs in
            let leftExact = lhs.normalizedAbbreviation == term
            let rightExact = rhs.normalizedAbbreviation == term
            if leftExact != rightExact { return leftExact && !rightExact }
            return false
        }
    }

    /// Lowercased abbreviation → expansion text for marked snippets only.
    var abbreviationExpansions: [String: String] {
        var map: [String: String] = [:]
        for snippet in snippets {
            guard let abbr = snippet.normalizedAbbreviation else { continue }
            let fields = snippet.templateFields
            if fields.isEmpty {
                map[abbr] = snippet.text
            } else {
                map[abbr] = SnippetTemplate.render(
                    snippet.text,
                    values: SnippetTemplate.defaults(for: fields)
                )
            }
        }
        return map
    }

    var canExpandAbbreviations: Bool {
        preferences.abbreviationExpansionEnabled
            && !abbreviationExpansions.isEmpty
            && AccessibilityClient.isTrusted(prompt: false)
    }

    var snippetSections: [SnippetSection] {
        let items = visibleSnippets
        switch collectionFilter {
        case .collection(let id):
            let name = collections.first { $0.id == id }?.name ?? "Board"
            return [SnippetSection(id: id.uuidString, title: name, snippets: sortedSnippets(items))]
        case .unfiled:
            return [SnippetSection(id: "unfiled", title: "Unfiled", snippets: sortedSnippets(items))]
        case .all:
            var sections: [SnippetSection] = []
            let pinned = items.filter(\.pinned)
            if !pinned.isEmpty {
                sections.append(SnippetSection(id: "pinned", title: "Pinned", snippets: sortedSnippets(pinned)))
            }
            for collection in collections {
                let board = items.filter { !$0.pinned && $0.collectionID == collection.id }
                if !board.isEmpty {
                    sections.append(
                        SnippetSection(id: collection.id.uuidString, title: collection.name, snippets: sortedSnippets(board))
                    )
                }
            }
            let unfiled = items.filter { !$0.pinned && $0.collectionID == nil }
            if !unfiled.isEmpty {
                sections.append(SnippetSection(id: "unfiled", title: "Unfiled", snippets: sortedSnippets(unfiled)))
            }
            return sections
        }
    }

    var orderedSnippets: [Snippet] {
        snippetSections.flatMap(\.snippets)
    }

    var effectiveQuery: SearchQuery {
        SearchQuery.parse(query).merging(kind: chipKind, pinned: chipPinned)
    }

    func refresh() {
        history = (try? store.foldedHistory()) ?? []
        snippets = (try? store.snippets()) ?? []
        collections = (try? store.collections()) ?? []
        storageByteCount = store.storageByteCount()
        ocrPendingCount = (try? store.pendingOCRCount()) ?? 0
        if case .collection(let id) = collectionFilter, !collections.contains(where: { $0.id == id }) {
            collectionFilter = .all
        }
        if let selectedID, !containsSelection(selectedID) {
            self.selectedID = nil
            preview = nil
        }
        selection.formIntersection(Set(allHistoryMembers.map(\.id) + orderedSnippets.map(\.id)))
        loadPreview()
        if !suppressSyncPush {
            syncEngine.noteLocalChange(preferences: preferences)
        }
        WidgetSnapshotPublisher.publish(from: self)
    }

    func prepareForOpen() {
        query = ""
        chipKind = nil
        chipPinned = false
        chipFrequent = false
        collectionFilter = .all
        expandedHashes = []
        expandedBurstIDs = []
        sessionContextPasteMode = nil
        cancelEditBeforePaste()
        endClipDiff()
        refresh()
        applyContextDefaults()
        if let selectedID, !containsSelection(selectedID) {
            self.selectedID = nil
            preview = nil
        }
        loadPreview()
        focusToken += 1
    }

    /// Apply per-app / Focus board and paste defaults for the app the user returns to.
    func applyContextDefaults() {
        FocusStatusClient.shared.refresh()
        pruneStaleContextRules()
        let resolved = ContextDefaultsResolver.resolve(
            bundleID: previousApp?.bundleIdentifier,
            isFocused: FocusStatusClient.shared.isFocused,
            perAppRules: preferences.perAppContextRules,
            focusOn: preferences.focusOnDefaults,
            focusOff: preferences.focusOffDefaults,
            knownCollections: Set(collections.map(\.id))
        )
        sessionContextPasteMode = resolved.pasteMode
        guard let board = resolved.board else { return }
        applyContextBoard(board)
    }

    private func applyContextBoard(_ board: ContextBoardChoice) {
        switch board.kind {
        case .history:
            library = .history
            collectionFilter = .all
        case .snippetsAll:
            library = .snippets
            collectionFilter = .all
        case .snippetsUnfiled:
            library = .snippets
            collectionFilter = .unfiled
        case .collection:
            library = .snippets
            if let id = board.collectionID, collections.contains(where: { $0.id == id }) {
                collectionFilter = .collection(id)
            } else {
                collectionFilter = .all
            }
        }
    }

    private func pruneStaleContextRules() {
        let known = Set(collections.map(\.id))
        var prefs = preferences
        var changed = false
        for index in prefs.perAppContextRules.indices {
            let resolved = prefs.perAppContextRules[index].board.resolved(knownCollections: known)
            if resolved != prefs.perAppContextRules[index].board {
                prefs.perAppContextRules[index].board = resolved
                changed = true
            }
        }
        let onResolved = prefs.focusOnDefaults.board.resolved(knownCollections: known)
        if onResolved != prefs.focusOnDefaults.board {
            prefs.focusOnDefaults.board = onResolved
            changed = true
        }
        let offResolved = prefs.focusOffDefaults.board.resolved(knownCollections: known)
        if offResolved != prefs.focusOffDefaults.board {
            prefs.focusOffDefaults.board = offResolved
            changed = true
        }
        if changed {
            preferences = prefs
        }
    }

    func addContextRuleForFrontApp() {
        guard let app = appWorthExcluding(), let bundleID = app.bundleIdentifier else {
            notify("No front app to use", symbol: "exclamationmark.circle")
            return
        }
        if preferences.perAppContextRules.contains(where: { $0.bundleID == bundleID }) {
            notify("That app already has a rule", detail: app.localizedName ?? bundleID, symbol: "checkmark.circle")
            return
        }
        preferences.perAppContextRules.append(
            PerAppContextRule(
                bundleID: bundleID,
                name: app.localizedName ?? bundleID,
                board: .history,
                pasteMode: .auto
            )
        )
        notify("Added context rule", detail: app.localizedName ?? bundleID, symbol: "app.badge.checkmark")
    }

    func removeContextRule(_ rule: PerAppContextRule) {
        preferences.perAppContextRules.removeAll { $0.bundleID == rule.bundleID }
    }

    func updateContextRule(_ rule: PerAppContextRule) {
        guard let index = preferences.perAppContextRules.firstIndex(where: { $0.bundleID == rule.bundleID }) else {
            return
        }
        preferences.perAppContextRules[index] = rule
    }

    var isEditingBeforePaste: Bool { previewPasteDraft != nil }

    var isShowingClipDiff: Bool { clipDiff != nil }

    var canEditBeforePaste: Bool {
        guard let clip = selectedClip() else { return false }
        return PreviewPasteDraft.supports(materialized(clip).kind)
    }

    var canDiffSelection: Bool {
        orderedDiffClips() != nil
    }

    func beginEditBeforePaste(_ clip: Clip? = nil) {
        endClipDiff()
        let target = clip.map { materialized($0) } ?? (selectedClip().map(materialized))
        guard let target else {
            notify("Select a clip", symbol: "arrow.down.doc")
            return
        }
        guard PreviewPasteDraft.supports(target.kind) else {
            notify("That clip can't be edited for paste", symbol: "exclamationmark.circle")
            return
        }
        if clip != nil {
            select(target.id)
        }
        let seed: String
        if let rtf = target.rtf,
           let attributed = NSAttributedString(rtf: rtf, documentAttributes: nil) {
            seed = attributed.string
        } else {
            seed = target.text ?? target.preview
        }
        previewPasteDraftID = target.id
        previewPasteDraft = seed
        previewEditFocusToken += 1
    }

    func beginClipDiff() {
        guard let pair = orderedDiffClips() else {
            notify("Select two text clips", symbol: "arrow.left.arrow.right")
            return
        }
        cancelEditBeforePaste()
        let olderText = diffPlainText(for: pair.older)
        let newerText = diffPlainText(for: pair.newer)
        var session = ClipDiffSession(older: pair.older, newer: pair.newer, result: nil, failure: nil)
        switch ClipDiff.compare(olderText, newerText) {
        case .success(let result):
            session.result = result
        case .failure(let failure):
            session.failure = failure
        }
        clipDiff = session
    }

    func endClipDiff() {
        clipDiff = nil
    }

    func pasteDiffClip(older: Bool, plain: Bool = false) {
        guard let session = clipDiff else { return }
        let target = older ? session.older : session.newer
        selection = [session.older.id, session.newer.id]
        selectionAnchor = target.id
        select(target.id)
        pasteSelected(plain: plain)
    }

    private func orderedDiffClips() -> (older: Clip, newer: Clip)? {
        guard selection.count == 2 else { return nil }
        let clips = selection.compactMap { id -> Clip? in
            resolveClipForDiff(id: id)
        }
        guard clips.count == 2 else { return nil }
        let sorted = clips.sorted { $0.createdAt < $1.createdAt }
        let older = sorted[0]
        let newer = sorted[1]
        guard PreviewPasteDraft.supports(older.kind),
              PreviewPasteDraft.supports(newer.kind) else {
            return nil
        }
        let olderText = diffPlainText(for: older)
        let newerText = diffPlainText(for: newer)
        guard !ClipText.isBlank(olderText), !ClipText.isBlank(newerText) else {
            return nil
        }
        return (older, newer)
    }

    private func resolveClipForDiff(id: UUID) -> Clip? {
        if library == .snippets {
            guard let snippet = snippets.first(where: { $0.id == id }) else { return nil }
            return clipFromSnippet(snippet)
        }
        if let match = allHistoryMembers.first(where: { $0.id == id }) {
            return materialized(match)
        }
        if let match = copiesByHash.values.joined().first(where: { $0.id == id }) {
            return materialized(match)
        }
        return nil
    }

    private func diffPlainText(for clip: Clip) -> String {
        if let rtf = clip.rtf,
           let attributed = NSAttributedString(rtf: rtf, documentAttributes: nil) {
            return attributed.string
        }
        if let text = clip.text, !ClipText.isBlank(text) {
            return text
        }
        return clip.preview
    }

    private func clipFromSnippet(_ snippet: Snippet) -> Clip {
        Clip(
            id: snippet.id,
            createdAt: snippet.createdAt,
            pinned: false,
            sourceAppName: "Snippet",
            sourceBundleID: "",
            kind: snippet.kind,
            preview: snippet.preview,
            text: snippet.text,
            html: nil,
            rtf: nil,
            imageRelativePath: nil,
            thumbRelativePath: nil,
            fileURLs: [],
            colorHex: ColorValue.parse(snippet.text)?.hex,
            contentHash: snippet.id.uuidString,
            imageWidth: nil,
            imageHeight: nil,
            byteSize: snippet.text.utf8.count,
            copyCount: 1,
            ocrText: nil
        )
    }

    func updatePreviewPasteDraft(_ text: String) {
        guard previewPasteDraft != nil else { return }
        previewPasteDraft = text
    }

    func cancelEditBeforePaste() {
        previewPasteDraft = nil
        previewPasteDraftID = nil
    }

    private func clearPreviewPasteDraftIfSelectionChanged() {
        guard let draftID = previewPasteDraftID else { return }
        if selectedID != draftID {
            cancelEditBeforePaste()
        }
    }

    func notePreviousApp(_ app: NSRunningApplication?) {
        guard let app, app.bundleIdentifier != Bundle.main.bundleIdentifier else { return }
        previousApp = app
    }

    func shouldCaptureNextCopy() -> Bool {
        if preferences.ignoreNextCopy {
            preferences.ignoreNextCopy = false
            notify("Ignored one copy", symbol: "arrow.uturn.backward.circle")
            return false
        }
        if isPaused {
            return false
        }
        if frontAppPauseIsActive,
           let bundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
           bundleID == preferences.frontAppPauseBundleID {
            return false
        }
        return true
    }

    func isExcluded(_ bundleID: String) -> Bool {
        if frontAppPauseIsActive, bundleID == preferences.frontAppPauseBundleID {
            return true
        }
        return preferences.excludedApps.contains { $0.bundleID == bundleID }
    }

    func ingest(draft: ClipDraft, secret: SecretDetector.Reason?) {
        if draft.contentHash != clipboardOriginHash {
            clipboardOriginHash = nil
        }
        if let secret {
            skipped = SkippedCapture(draft: draft, reason: .secret(secret))
            notify("Skipped a \(secret.title)", detail: "Keep it from the menu if you want it stored.", symbol: "eye.slash")
            onChromeChange?()
            return
        }
        if let pattern = IgnorePatternPolicy.firstMatch(in: draft.text, patterns: preferences.ignorePatterns) {
            skipped = SkippedCapture(draft: draft, reason: .ignorePattern(pattern))
            notify(
                "Skipped a matching copy",
                detail: "Matched ignore pattern “\(pattern)”. It was not stored.",
                symbol: "eye.slash"
            )
            onChromeChange?()
            return
        }
        var draft = draft
        var savedAsReference = false
        if preferences.largeCopyCapEnabled,
           LargeCopyPolicy.exceedsCap(draft, maxBytes: preferences.largeCopyMaxBytes) {
            let estimated = LargeCopyPolicy.estimatedStorageBytes(draft)
            switch preferences.largeCopyMode {
            case .skip:
                skipped = SkippedCapture(draft: draft, reason: .tooLarge(estimated))
                notify(
                    "Skipped a large copy",
                    detail: "\(ByteFormat.string(for: estimated)). Keep it from the menu if you want it stored.",
                    symbol: "externaldrive.badge.exclamationmark"
                )
                onChromeChange?()
                return
            case .reference:
                LargeCopyPolicy.applyReferenceStorage(&draft, estimatedBytes: estimated)
                savedAsReference = true
            }
        }
        skipped = nil
        do {
            applyShortCodeExpiry(&draft)
            _ = try store.record(draft)
            refresh()
            onChromeChange?()
            if draft.kind == .image, draft.imagePNG != nil, draft.ocrText == nil {
                scheduleOCRIndexing()
            }
            if savedAsReference {
                notify(
                    "Saved a reference",
                    detail: ClipText.previewLine(from: draft.preview, limit: 72),
                    symbol: "externaldrive.badge.checkmark"
                )
            } else {
                notify(
                    "Saved to Stow",
                    detail: ClipText.previewLine(from: draft.preview, limit: 72),
                    symbol: "checkmark.circle.fill"
                )
            }
        } catch {
            notify("Couldn't save that copy", symbol: "exclamationmark.circle")
        }
    }

    func keepSkipped() {
        guard let skipped, skipped.reason.allowsKeep else { return }
        self.skipped = nil
        do {
            var draft = skipped.draft
            applyShortCodeExpiry(&draft)
            let clip = try store.record(draft)
            refresh()
            selectedID = clip.id
            loadPreview()
            if clip.kind == .image, clip.ocrText == nil {
                scheduleOCRIndexing()
            }
            notify("Kept the skipped copy", symbol: "checkmark.circle.fill")
        } catch {
            notify("Couldn't save that copy", symbol: "exclamationmark.circle")
        }
        onChromeChange?()
    }

    func discardSkipped() {
        skipped = nil
        notify("Discarded the skipped copy", symbol: "trash")
        onChromeChange?()
    }

    func togglePause() {
        if isPaused {
            preferences.manuallyPaused = false
            preferences.pauseUntil = nil
            notify("Recording resumed", symbol: "record.circle")
        } else {
            preferences.manuallyPaused = true
            preferences.pauseUntil = nil
            notify("Recording is paused", symbol: "pause.circle")
        }
        WidgetSnapshotPublisher.publish(from: self)
    }

    func setPresenting(_ active: Bool) {
        guard isPresenting != active else { return }
        isPresenting = active
        if active {
            cancelEditBeforePaste()
            endClipDiff()
        }
        onChromeChange?()
        WidgetSnapshotPublisher.publish(from: self)
    }

    /// Applies pause toggled from the widget or Shortcuts via the App Group bridge.
    func applyExternalPauseFromWidget() {
        let generation = WidgetPauseBridge.pauseGeneration()
        guard generation != lastWidgetPauseGeneration else { return }
        lastWidgetPauseGeneration = generation
        let paused = WidgetPauseBridge.readMirroredPaused()
        if paused {
            preferences.manuallyPaused = true
            preferences.pauseUntil = nil
        } else {
            preferences.manuallyPaused = false
            preferences.pauseUntil = nil
        }
        WidgetSnapshotPublisher.publish(from: self)
    }

    func pauseForOneHour() {
        preferences.manuallyPaused = false
        preferences.pauseUntil = Date().addingTimeInterval(60 * 60)
        notify("Recording is paused for an hour", symbol: "pause.circle")
    }

    func pauseFrontAppForOneHour() {
        guard let app = appWorthExcluding(), let bundleID = app.bundleIdentifier else {
            notify("Bring the app forward, then try again", symbol: "exclamationmark.circle")
            return
        }
        preferences.frontAppPauseBundleID = bundleID
        preferences.frontAppPauseName = app.localizedName ?? bundleID
        preferences.frontAppPauseUntil = Date().addingTimeInterval(60 * 60)
        notify("Paused \(preferences.frontAppPauseName ?? "that app") for an hour", symbol: "pause.circle")
    }

    func ignoreNextCopy() {
        preferences.ignoreNextCopy = true
        notify("The next copy will be ignored", symbol: "arrow.uturn.backward.circle")
    }

    func excludeCurrentApp() {
        guard let app = appWorthExcluding(), let bundleID = app.bundleIdentifier else {
            notify("Bring the app forward, then try again", symbol: "exclamationmark.circle")
            return
        }
        guard !preferences.excludedApps.contains(where: { $0.bundleID == bundleID }) else {
            notify("That app is already excluded", symbol: "exclamationmark.circle")
            return
        }
        preferences.excludedApps.append(
            ExcludedApp(bundleID: bundleID, name: app.localizedName ?? bundleID)
        )
        notify("\(app.localizedName ?? bundleID) won't be recorded", symbol: "nosign")
    }

    func removeExcludedApp(_ app: ExcludedApp) {
        preferences.excludedApps.removeAll { $0.bundleID == app.bundleID }
        notify("\(app.name) will be recorded again", symbol: "checkmark.circle")
    }

    func addIgnoredType(_ raw: String) {
        let type = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !type.isEmpty, !preferences.extraIgnoredPasteboardTypes.contains(type) else { return }
        preferences.extraIgnoredPasteboardTypes.append(type)
        notify("Ignoring that pasteboard type", detail: type, symbol: "nosign")
    }

    func removeIgnoredType(_ type: String) {
        preferences.extraIgnoredPasteboardTypes.removeAll { $0 == type }
        notify("Removed that pasteboard type", detail: type, symbol: "checkmark.circle")
    }

    func addIgnorePattern(_ raw: String) {
        guard let pattern = IgnorePatternPolicy.normalize(raw) else { return }
        guard !preferences.ignorePatterns.contains(pattern) else { return }
        preferences.ignorePatterns.append(pattern)
        notify("Ignoring matching copies", detail: pattern, symbol: "nosign")
    }

    func removeIgnorePattern(_ pattern: String) {
        preferences.ignorePatterns.removeAll { $0 == pattern }
        notify("Removed that ignore pattern", detail: pattern, symbol: "checkmark.circle")
    }

    func reconcileSelection() {
        switch library {
        case .history:
            // Keep ids that are still on screen as top-level rows or nested burst members.
            let visible = Set(flattenedHistory.map(\.id) + allHistoryMembers.map(\.id))
            selection.formIntersection(visible)
            refreshClipDiffIfNeeded()
            if let selectedID, containsSelection(selectedID) { return }
            selectedID = nil
            preview = nil
        case .snippets:
            selection.formIntersection(Set(visibleIDs()))
            refreshClipDiffIfNeeded()
            if let selectedID, visibleSnippets.contains(where: { $0.id == selectedID }) { return }
            selectedID = nil
            preview = nil
        }
    }

    private func refreshClipDiffIfNeeded() {
        guard let session = clipDiff else { return }
        let ids = Set([session.older.id, session.newer.id])
        guard selection == ids || selection.isSuperset(of: ids) else {
            endClipDiff()
            return
        }
    }

    func selectOnly(_ id: UUID) {
        selection = [id]
        selectionAnchor = id
        select(id)
        refreshClipDiffIfNeeded()
    }

    func toggleInSelection(_ id: UUID) {
        if selection.contains(id), selection.count > 1 {
            selection.remove(id)
            if selectedID == id {
                selectedID = selection.first
                loadPreview()
            }
        } else {
            selection.insert(id)
            select(id)
        }
        selectionAnchor = id
        refreshClipDiffIfNeeded()
    }

    func extendSelection(to id: UUID) {
        let ids = visibleIDs()
        guard let anchor = selectionAnchor ?? selectedID,
              let start = ids.firstIndex(of: anchor),
              let end = ids.firstIndex(of: id) else {
            selectOnly(id)
            return
        }
        let lower = min(start, end)
        let upper = max(start, end)
        selection = Set(ids[lower...upper])
        selectionAnchor = anchor
        select(id)
        refreshClipDiffIfNeeded()
    }

    func askJoinSeparator() {
        presentJoinPrompt?()
    }

    func pasteSelection(separator: String, oneShot: Bool? = nil) {
        let pieces = selectionTexts()
        guard !pieces.isEmpty else {
            notify("Select a clip", symbol: "arrow.down.doc")
            return
        }
        let hashes = library == .history ? selectionContentHashes() : []
        let restore = beginOneShotPaste(forced: oneShot)
        let joined = pieces.joined(separator: separator)
        PasteService.writeText(joined)
        notePasteboardWrite?()
        for hash in hashes {
            noteHistoryPaste(contentHash: hash)
        }
        clipboardOriginHash = nil
        if !hashes.isEmpty {
            refresh()
        }
        deliverToPreviousApp(
            message: pieces.count == 1 ? "Pasted" : "Pasted \(pieces.count) clips",
            restore: restore
        )
    }

    private func visibleIDs() -> [UUID] {
        library == .history ? flattenedHistory.map(\.id) : orderedSnippets.map(\.id)
    }

    private func selectionTexts() -> [String] {
        let chosen = selection.isEmpty ? Set(selectedID.map { [$0] } ?? []) : selection
        if library == .history {
            return allHistoryMembers
                .filter { chosen.contains($0.id) }
                .sorted { $0.createdAt < $1.createdAt }
                .map { clip in
                    let text = clip.text?.trimmingCharacters(in: .whitespacesAndNewlines)
                    return (text?.isEmpty == false ? text! : clip.preview)
                }
        }
        return orderedSnippets
            .filter { chosen.contains($0.id) }
            .sorted { $0.createdAt < $1.createdAt }
            .map(\.text)
    }

    private func selectionContentHashes() -> [String] {
        let chosen = selection.isEmpty ? Set(selectedID.map { [$0] } ?? []) : selection
        var seen = Set<String>()
        var hashes: [String] = []
        for clip in allHistoryMembers where chosen.contains(clip.id) {
            guard seen.insert(clip.contentHash).inserted else { continue }
            hashes.append(clip.contentHash)
        }
        return hashes
    }

    private func deliverToPreviousApp(message: String, restore: PasteboardSnapshot? = nil) {
        let keepOpen = preferences.keepPanelOpen
        if !keepOpen {
            closePanel?(false)
        }
        guard let target = previousApp else {
            notify("Copied", detail: "Switch to an app, then paste.", symbol: "doc.on.doc")
            scheduleClipboardRestore(restore)
            return
        }
        stepAside?(target, keepOpen)
        notify(message, symbol: "arrow.down.doc")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            if NSWorkspace.shared.frontmostApplication?.processIdentifier != target.processIdentifier {
                self.stepAside?(target, keepOpen)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    self.sendPasteKeystroke()
                    self.scheduleClipboardRestore(restore)
                    if keepOpen {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                            self.restorePanelAfterPaste?()
                        }
                    }
                }
            } else {
                self.sendPasteKeystroke()
                self.scheduleClipboardRestore(restore)
                if keepOpen {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        self.restorePanelAfterPaste?()
                    }
                }
            }
        }
    }

    private func sendPasteKeystroke() {
        suppressNextCommandVUse = true
        PasteService.sendCommandV()
    }

    /// Snapshot the current clipboard before Stow overwrites it for a one-shot paste.
    private func beginOneShotPaste(forced: Bool?) -> PasteboardSnapshot? {
        let enabled = forced ?? preferences.oneShotPaste
        guard enabled else { return nil }
        return PasteService.snapshot()
    }

    private func scheduleClipboardRestore(_ snapshot: PasteboardSnapshot?) {
        guard let snapshot else { return }
        // Wait until the target app has consumed ⌘V before putting the old clipboard back.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) {
            _ = PasteService.restore(snapshot)
            self.notePasteboardWrite?()
            self.clipboardOriginHash = nil
        }
    }

    func select(_ id: UUID) {
        selectedID = id
        clearPreviewPasteDraftIfSelectionChanged()
        loadPreview()
    }

    func click(_ id: UUID) {
        let flags = NSEvent.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags.contains(.command) {
            toggleInSelection(id)
        } else if flags.contains(.shift) {
            extendSelection(to: id)
        } else {
            selectOnly(id)
        }
    }

    func moveSelection(_ delta: Int) {
        switch library {
        case .history:
            let items = flattenedHistory
            guard !items.isEmpty else { return }
            let current = items.firstIndex { $0.id == selectedID } ?? 0
            let next = min(max(0, current + delta), items.count - 1)
            select(items[next].id)
        case .snippets:
            let items = orderedSnippets
            guard !items.isEmpty else { return }
            let current = items.firstIndex { $0.id == selectedID } ?? 0
            let next = min(max(0, current + delta), items.count - 1)
            select(items[next].id)
        }
    }

    func selectShortcut(_ number: Int) {
        let index = number == 0 ? 9 : number - 1
        switch library {
        case .history:
            let items = flattenedHistory
            guard items.indices.contains(index) else { return }
            select(items[index].id)
        case .snippets:
            let items = orderedSnippets
            guard items.indices.contains(index) else { return }
            select(items[index].id)
        }
    }

    func toggleExpanded(_ hash: String) {
        if expandedHashes.contains(hash) {
            expandedHashes.remove(hash)
        } else {
            expandedHashes.insert(hash)
            copiesByHash[hash] = (try? store.copies(contentHash: hash)) ?? []
        }
    }

    func toggleExpandedBurst(_ id: UUID) {
        if expandedBurstIDs.contains(id) {
            expandedBurstIDs.remove(id)
        } else {
            expandedBurstIDs.insert(id)
        }
        reconcileSelection()
    }

    func pasteBurst(_ burst: CopyBurst, separator: String = "\n") {
        selection = Set(burst.clips.map(\.id))
        selectionAnchor = burst.newest.id
        selectedID = burst.newest.id
        pasteSelection(separator: separator)
    }

    func burst(containing id: UUID) -> CopyBurst? {
        for section in historySections {
            for entry in section.entries {
                if case .burst(let burst) = entry, burst.clips.contains(where: { $0.id == id }) {
                    return burst
                }
            }
        }
        return nil
    }

    func beginEditing(_ clip: Clip) {
        cancelEditBeforePaste()
        select(clip.id)
        clipBeingEdited = materialized(clip)
    }

    func saveEditedClip(_ clip: Clip, attributed: NSAttributedString) {
        let plain = attributed.string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !plain.isEmpty else {
            notify("That clip can't be empty", symbol: "exclamationmark.circle")
            return
        }
        let range = NSRange(location: 0, length: attributed.length)
        let rtf = attributed.rtf(from: range)
        let html = htmlString(from: attributed)
        let kind = ClipClassifier.classify(
            text: plain,
            html: html,
            hasRTF: rtf != nil,
            hasImage: clip.imageRelativePath != nil,
            fileURLs: clip.fileURLs
        )
        let colorHex = ColorValue.parse(plain)?.hex
        do {
            try store.updateContent(
                contentHash: clip.contentHash,
                text: attributed.string,
                html: html,
                rtf: rtf,
                preview: ClipText.previewLine(from: plain),
                kind: kind,
                colorHex: colorHex,
                byteSize: plain.utf8.count,
                newHash: ContentHash.text(plain)
            )
            clipBeingEdited = nil
            refresh()
            notify("Updated clip", symbol: "pencil")
        } catch {
            notify("Couldn't update that clip", symbol: "exclamationmark.circle")
        }
    }

    private func htmlString(from attributed: NSAttributedString) -> String? {
        let range = NSRange(location: 0, length: attributed.length)
        let attributes: [NSAttributedString.DocumentAttributeKey: Any] = [
            .documentType: NSAttributedString.DocumentType.html,
        ]
        guard let data = try? attributed.data(from: range, documentAttributes: attributes),
              let html = String(data: data, encoding: .utf8) else { return nil }
        return html
    }

    func copySelected() {
        guard writeSelection(plain: false) else {
            notify("Nothing to copy", symbol: "exclamationmark.circle")
            return
        }
        rememberClipboardOrigin()
        notify("Copied", symbol: "doc.on.doc")
        if !preferences.keepPanelOpen {
            closePanel?(true)
        }
    }

    func pasteSelected(plain requestedPlain: Bool, oneShot: Bool? = nil) {
        if !isEditingBeforePaste,
           library == .snippets,
           let snippet = selectedSnippet() {
            let fields = snippet.templateFields
            if !fields.isEmpty {
                pendingTemplateOneShot = oneShot
                templateFill = TemplateFillRequest(
                    title: snippet.title,
                    template: snippet.text,
                    fields: fields,
                    values: SnippetTemplate.defaults(for: fields),
                    plain: requestedPlain
                )
                return
            }
        }

        guard let clip = selectedClip() else {
            notify("Select a clip", symbol: "arrow.down.doc")
            return
        }
        let full = clipForClipboard(materialized(clip))
        pasteClip(full, plain: requestedPlain, oneShot: oneShot, trackUse: library == .history)
    }

    /// Paste a history clip chosen from the menu-bar menu without opening a window.
    func pasteMenuClip(id: UUID) {
        let clip = history.first(where: { $0.id == id })
            ?? flattenedHistory.first(where: { $0.id == id })
        guard let clip else {
            notify("That clip is gone", symbol: "exclamationmark.circle")
            return
        }
        let full = (try? store.payload(id: clip.id)) ?? clip
        pasteClip(full, plain: false, trackUse: true)
    }

    /// Assign the selected history clip (or snippet text) to a named slot.
    func assignSelectionToSlot(_ index: Int) {
        guard slots.contains(where: { $0.index == index }) else { return }
        guard let clip = selectedClip() else {
            notify("Select a clip", symbol: "exclamationmark.circle")
            return
        }
        assignClipToSlot(clip, index: index)
    }

    func assignClipToSlot(_ clip: Clip, index: Int) {
        let full = (try? store.payload(id: clip.id)) ?? clip
        let image = PasteService.imageData(for: full, store: store)
        assignToSlot(full, index: index, imagePNG: image)
    }

    private func assignToSlot(_ clip: Clip, index: Int, imagePNG: Data?) {
        guard let position = slots.firstIndex(where: { $0.index == index }) else { return }
        var next = slots
        next[position].payload = SlotPayload.from(clip: clip, imagePNG: imagePNG)
        slots = next
        let name = next[position].name
        notify("Saved to \(name)", symbol: "rectangle.stack.fill")
    }

    func clearSlot(_ index: Int) {
        guard let position = slots.firstIndex(where: { $0.index == index }) else { return }
        var next = slots
        next[position].payload = nil
        slots = next
        notify("Cleared \(next[position].name)", symbol: "rectangle.stack")
    }

    /// Paste a named slot into the previous app without opening the panel.
    func pasteSlot(_ index: Int) {
        guard let slot = slots.first(where: { $0.index == index }) else { return }
        guard let payload = slot.payload else {
            notify("\(slot.name) is empty", detail: "Assign a clip from the right-click menu.", symbol: "rectangle.stack")
            return
        }
        if let front = NSWorkspace.shared.frontmostApplication,
           front.bundleIdentifier != Bundle.main.bundleIdentifier {
            notePreviousApp(front)
        }
        pasteClip(payload.asClip(), plain: false, imageData: payload.imagePNG, trackUse: false)
    }

    func completeTemplateFill(_ filled: String) {
        let plain = templateFill?.plain ?? false
        let oneShot = pendingTemplateOneShot
        pendingTemplateOneShot = nil
        templateFill = nil
        let restore = beginOneShotPaste(forced: oneShot)
        PasteService.writeText(filled)
        notePasteboardWrite?()
        clipboardOriginHash = nil
        deliverToPreviousApp(
            message: plain ? "Pasted as plain text" : "Pasted",
            restore: restore
        )
    }

    func cancelTemplateFill() {
        pendingTemplateOneShot = nil
        templateFill = nil
    }

    private func pasteClip(
        _ full: Clip,
        plain requestedPlain: Bool,
        oneShot: Bool? = nil,
        imageData: Data? = nil,
        trackUse: Bool = false
    ) {
        let target = previousApp
        let plain = ContextPasteResolver.shouldPastePlain(
            requestedPlain: requestedPlain,
            clipKind: full.kind,
            bundleID: target?.bundleIdentifier,
            appName: target?.localizedName,
            sessionMode: sessionContextPasteMode
        )

        if AccessibilityClient.isTrusted(prompt: false),
           let pid = target?.processIdentifier,
           FocusedField.isSecureTextField(pid: pid) {
            commitWrite(full, plain: true, imageData: imageData)
            notify("Copied", detail: "The focused field is secure, so Stow did not type into it.", symbol: "lock")
            return
        }

        let restore = beginOneShotPaste(forced: oneShot)
        commitWrite(full, plain: plain, imageData: imageData)
        if trackUse {
            noteHistoryPaste(contentHash: full.contentHash)
            clipboardOriginHash = full.contentHash
            refresh()
        } else {
            clipboardOriginHash = nil
        }
        deliverToPreviousApp(
            message: plain ? "Pasted as plain text" : "Pasted",
            restore: restore
        )
    }

    private func noteHistoryPaste(contentHash: String) {
        guard !contentHash.isEmpty else { return }
        try? store.recordPaste(contentHash: contentHash)
    }

    /// ⌘V in another app counts as a use when Stow put that clip on the clipboard.
    func noteCommandVPaste() {
        if suppressNextCommandVUse {
            suppressNextCommandVUse = false
            return
        }
        if NSApp.isActive { return }
        guard let clipboardOriginHash else { return }
        noteHistoryPaste(contentHash: clipboardOriginHash)
        refresh()
    }

    private func rememberClipboardOrigin() {
        if library == .history, let hash = selectedClip()?.contentHash, !hash.isEmpty {
            clipboardOriginHash = hash
        } else {
            clipboardOriginHash = nil
        }
    }

    func copyTransform(_ transform: ClipTransform, text: String, html: String?) {
        guard let output = transform.output(text: text, html: html) else { return }
        PasteService.writeText(output)
        notePasteboardWrite?()
        clipboardOriginHash = nil
        notify("Copied \(transform.title)", symbol: transform.symbolName)
    }

    func copyLineTool(_ tool: ClipLineTool, text: String) {
        guard let output = tool.output(text: text) else { return }
        PasteService.writeText(output)
        notePasteboardWrite?()
        clipboardOriginHash = nil
        notify("Copied \(tool.title)", symbol: tool.symbolName)
    }

    /// Paste `[selection](pageURL)` into the previous app. History paste counts still apply.
    func pasteAsMarkdownLink(text: String, pageURL: String, oneShot: Bool? = nil) {
        guard let markdown = PageURL.markdownLink(text: text, pageURL: pageURL) else { return }
        let restore = beginOneShotPaste(forced: oneShot)
        PasteService.writeText(markdown)
        notePasteboardWrite?()
        if library == .history, let hash = selectedHistoryClip()?.contentHash, !hash.isEmpty {
            noteHistoryPaste(contentHash: hash)
            clipboardOriginHash = hash
            refresh()
        } else {
            clipboardOriginHash = nil
        }
        deliverToPreviousApp(message: "Pasted Markdown link", restore: restore)
    }

    func performObviousAction(_ action: ObviousAction) {
        switch action {
        case .openURL, .composeEmail, .openInMaps:
            guard let url = action.urlToOpen else { return }
            NSWorkspace.shared.open(url)
            notify(action.title, symbol: action.symbolName)
        case .addToCalendar:
            guard let ics = action.calendarICS() else { return }
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("Stow-\(UUID().uuidString).ics")
            do {
                try ics.write(to: url, atomically: true, encoding: .utf8)
                NSWorkspace.shared.open(url)
                notify(action.title, symbol: action.symbolName)
            } catch {
                notify("Could not open Calendar", detail: error.localizedDescription, symbol: "exclamationmark.triangle.fill")
            }
        }
    }

    /// Turn a multi-line history clip into one new row per non-empty line. The original stays.
    var canSplitSelectedIntoLines: Bool {
        guard library == .history else { return false }
        return ClipLineOps.canSplit(splitSourceText)
    }

    func splitSelectedIntoLines() {
        guard library == .history, let clip = selectedHistoryClip() else { return }
        guard let lines = ClipLineOps.splitLines(splitSourceText) else { return }
        let now = Date()
        var recorded = 0
        var skippedSecrets = 0
        var skippedPatterns = 0
        do {
            for (index, line) in lines.enumerated() {
                if SecretDetector.detect(in: line) != nil {
                    skippedSecrets += 1
                    continue
                }
                if IgnorePatternPolicy.firstMatch(in: line, patterns: preferences.ignorePatterns) != nil {
                    skippedPatterns += 1
                    continue
                }
                let kind = ClipClassifier.classify(
                    text: line,
                    html: nil,
                    hasRTF: false,
                    hasImage: false,
                    fileURLs: []
                )
                var draft = ClipDraft(
                    sourceAppName: clip.sourceAppName,
                    sourceBundleID: clip.sourceBundleID,
                    kind: kind,
                    preview: ClipText.previewLine(from: line),
                    text: line,
                    html: nil,
                    rtf: nil,
                    imagePNG: nil,
                    thumbnailPNG: nil,
                    fileURLs: [],
                    colorHex: kind == .color ? ColorValue.parse(line)?.hex : nil,
                    contentHash: ContentHash.text(line),
                    imageWidth: nil,
                    imageHeight: nil,
                    byteSize: line.utf8.count,
                    createdAt: now.addingTimeInterval(TimeInterval(-index) * 0.001),
                    ocrText: nil
                )
                applyShortCodeExpiry(&draft)
                _ = try store.record(draft)
                recorded += 1
            }
            refresh()
            let skippedTotal = skippedSecrets + skippedPatterns
            if recorded == 0 {
                let detail: String?
                if skippedSecrets > 0, skippedPatterns > 0 {
                    detail = "Each line looked like a secret or matched an ignore pattern."
                } else if skippedSecrets > 0 {
                    detail = "Each line looked like a secret."
                } else if skippedPatterns > 0 {
                    detail = "Each line matched an ignore pattern."
                } else {
                    detail = nil
                }
                notify(
                    "Couldn't split those lines",
                    detail: detail,
                    symbol: "exclamationmark.circle"
                )
                return
            }
            var detail: String? = "The original clip stays as it is."
            if skippedTotal > 0 {
                var parts: [String] = []
                if skippedSecrets > 0 {
                    parts.append("\(skippedSecrets) secret-looking")
                }
                if skippedPatterns > 0 {
                    parts.append("\(skippedPatterns) matching an ignore pattern")
                }
                detail = "Skipped \(parts.joined(separator: " and ")) \(skippedTotal == 1 ? "line" : "lines"). The original clip stays."
            }
            notify(
                "Split into \(recorded) \(recorded == 1 ? "clip" : "clips")",
                detail: detail,
                symbol: ClipLineOps.symbolName
            )
        } catch {
            notify("Couldn't split those lines", symbol: "exclamationmark.circle")
        }
    }

    private var splitSourceText: String {
        if isEditingBeforePaste, let draft = previewPasteDraft {
            return draft
        }
        guard let clip = selectedHistoryClip() else { return "" }
        return clip.text ?? clip.preview
    }

    func copyColorFormat(_ text: String) {
        PasteService.writeText(text)
        notePasteboardWrite?()
        clipboardOriginHash = nil
        notify("Copied \(text)", symbol: "doc.on.doc")
    }

    func togglePin() {
        switch library {
        case .history:
            guard let clip = selectedHistoryClip() else { return }
            do {
                let willPin = !clip.pinned
                try store.setPinned(contentHash: clip.contentHash, pinned: willPin)
                refresh()
                notify(willPin ? "Pinned" : "Unpinned", symbol: willPin ? "pin.fill" : "pin.slash")
            } catch {
                notify("Couldn't update that pin", symbol: "exclamationmark.circle")
            }
        case .snippets:
            guard let snippet = selectedSnippet() else { return }
            do {
                let willPin = !snippet.pinned
                try store.setSnippetPinned(id: snippet.id, pinned: willPin)
                refresh()
                notify(willPin ? "Pinned" : "Unpinned", symbol: willPin ? "pin.fill" : "pin.slash")
            } catch {
                notify("Couldn't update that pin", symbol: "exclamationmark.circle")
            }
        }
    }

    func deleteSelected() {
        switch library {
        case .history:
            guard let clip = selectedHistoryClip() else { return }
            do {
                let removed = try store.delete(contentHash: clip.contentHash)
                stageUndo(clips: removed, snippets: [], message: "Deleted clip")
                refresh()
            } catch {
                notify("Couldn't delete that clip", symbol: "exclamationmark.circle")
            }
        case .snippets:
            guard let snippet = selectedSnippet() else { return }
            do {
                if let removed = try store.deleteSnippet(id: snippet.id) {
                    stageUndo(clips: [], snippets: [removed], message: "Deleted snippet")
                }
                refresh()
            } catch {
                notify("Couldn't delete that snippet", symbol: "exclamationmark.circle")
            }
        }
    }

    func deleteCopy(id: UUID) {
        do {
            if let removed = try store.delete(id: id) {
                stageUndo(clips: [removed], snippets: [], message: "Deleted one copy")
            }
            refresh()
        } catch {
            notify("Couldn't delete that copy", symbol: "exclamationmark.circle")
        }
    }

    func clearHistory(includingPinned: Bool) {
        do {
            let removed = try store.clearHistory(includingPinned: includingPinned)
            guard !removed.isEmpty else {
                notify("History is already empty", symbol: "tray")
                return
            }
            let message = includingPinned ? "Cleared history" : "Cleared unpinned history"
            stageUndo(clips: removed, snippets: [], message: message)
            refresh()
        } catch {
            notify("Couldn't clear history", symbol: "exclamationmark.circle")
        }
    }

    func exportArchive() {
        let alert = NSAlert()
        alert.messageText = "Export Stow archive"
        alert.informativeText = "Include every clip, or leave some out. Snippets and boards always export. Secret-looking clips are left out of the file."
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Export All")
        alert.addButton(withTitle: "Choose Clips…")
        alert.addButton(withTitle: "Cancel")
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            finishExport(excludingContentHashes: [])
        case .alertSecondButtonReturn:
            let candidates = (try? store.foldedHistory()) ?? history
            guard !candidates.isEmpty else {
                finishExport(excludingContentHashes: [])
                return
            }
            archiveExportPicker = ArchiveExportPickerState(clips: candidates)
        default:
            break
        }
    }

    func cancelArchiveExportPicker() {
        archiveExportPicker = nil
    }

    func confirmArchiveExportPicker(excludedContentHashes: Set<String>) {
        archiveExportPicker = nil
        finishExport(excludingContentHashes: excludedContentHashes)
    }

    /// Export the current multi-selection (history clips) as a `.stowarchive`.
    var canExportSelection: Bool {
        library == .history && !selection.isEmpty
    }

    func exportSelectedClips() {
        guard library == .history else { return }
        let hashes = Set(
            allHistoryMembers
                .filter { selection.contains($0.id) }
                .map(\.contentHash)
        )
        guard !hashes.isEmpty else {
            notify("Select clips to export", symbol: "square.and.arrow.up")
            return
        }
        finishExport(includingContentHashes: hashes)
    }

    func importArchive() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.title = "Import Stow Archive"
        if let type = UTType(filenameExtension: LocalArchive.pathExtension) {
            panel.allowedContentTypes = [type]
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let alert = NSAlert()
        alert.messageText = "Import Stow archive"
        alert.informativeText = "Add new only keeps what you already have and imports the rest. Replace clears history, snippets, and boards first. Preferences stay as they are."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Add New Only")
        alert.addButton(withTitle: "Replace Everything")
        alert.addButton(withTitle: "Cancel")
        let mode: ArchiveImportMode
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            mode = .merge
        case .alertSecondButtonReturn:
            mode = .replace
        default:
            return
        }

        do {
            let result = try LocalArchive.importArchive(from: url, into: store, mode: mode)
            selectedID = nil
            selection = []
            preview = nil
            library = .history
            collectionFilter = .all
            refresh()
            scheduleOCRIndexing()
            switch mode {
            case .merge:
                if result.addedClips == 0 && result.addedSnippets == 0 && result.addedCollections == 0 {
                    notify("Nothing new to import", symbol: "square.and.arrow.down")
                } else {
                    notify(
                        "Added from archive",
                        detail: "\(result.addedClips) clips · \(result.addedSnippets) snippets",
                        symbol: "square.and.arrow.down"
                    )
                }
            case .replace:
                notify(
                    "Imported archive",
                    detail: "\(result.manifest.counts.clips) clips · \(result.manifest.counts.snippets) snippets",
                    symbol: "square.and.arrow.down"
                )
            }
        } catch {
            let message = (error as? ArchiveError)?.description
                ?? (error as? StoreError)?.description
                ?? "Couldn't import that archive"
            notify(message, symbol: "exclamationmark.circle")
        }
    }

    private func finishExport(
        excludingContentHashes: Set<String> = [],
        includingContentHashes: Set<String>? = nil
    ) {
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.title = "Export Stow Archive"
        panel.nameFieldStringValue = "Stow Archive"
        if let type = UTType(filenameExtension: LocalArchive.pathExtension) {
            panel.allowedContentTypes = [type]
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            var options = ArchiveExportOptions.default
            options.excludingContentHashes = excludingContentHashes
            options.includingContentHashes = includingContentHashes
            options.excludeSecretClips = true
            let manifest = try LocalArchive.export(from: store, to: url, options: options)
            let detail: String?
            if includingContentHashes != nil {
                detail = "\(manifest.counts.clips) selected \(manifest.counts.clips == 1 ? "clip" : "clips") · \(manifest.counts.snippets) snippets"
            } else if excludingContentHashes.isEmpty {
                detail = "\(manifest.counts.clips) clips · \(manifest.counts.snippets) snippets"
            } else {
                detail = "Left out \(excludingContentHashes.count) \(excludingContentHashes.count == 1 ? "clip" : "clips")"
            }
            notify(
                "Exported archive",
                detail: detail,
                symbol: "square.and.arrow.up"
            )
        } catch {
            let message = (error as? ArchiveError)?.description
                ?? (error as? StoreError)?.description
                ?? "Couldn't export that archive"
            notify(message, symbol: "exclamationmark.circle")
        }
    }

    func chooseSyncFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.title = "Choose Sync Folder"
        panel.message = "Pick a folder both Macs can see, such as a folder in iCloud Drive."
        panel.prompt = "Choose"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let bookmark = try SyncFolderAccess.bookmark(for: url)
            preferences.syncFolderBookmark = bookmark
            preferences.syncFolderDisplayPath = SyncFolderAccess.displayPath(for: url)
            notify("Sync folder set", detail: preferences.syncFolderDisplayPath, symbol: "folder")
        } catch {
            notify("Couldn't use that folder", symbol: "exclamationmark.circle")
        }
    }

    func clearSyncFolder() {
        preferences.syncFolderBookmark = nil
        preferences.syncFolderDisplayPath = nil
        if preferences.syncEnabled {
            preferences.syncEnabled = false
        }
        notify("Sync folder cleared", symbol: "folder")
    }

    func setSyncPassphrase(_ passphrase: String) {
        SyncKeychain.explainAccessIfNeeded()
        do {
            try SyncKeychain.savePassphrase(passphrase)
            preferences.syncPassphraseConfigured = true
            syncEngine.apply(preferences: preferences)
            notify("Sync passphrase saved in Keychain", detail: "Used only to encrypt Sync packages.", symbol: "key.fill")
        } catch {
            let message = (error as? SyncCryptoError)?.description
                ?? "Couldn't save that passphrase"
            notify(message, symbol: "exclamationmark.circle")
        }
    }

    func clearSyncPassphrase() {
        SyncKeychain.explainAccessIfNeeded()
        SyncKeychain.clearPassphrase()
        preferences.syncPassphraseConfigured = false
        if preferences.syncEnabled {
            preferences.syncEnabled = false
        }
        syncEngine.apply(preferences: preferences)
        notify("Sync passphrase cleared", detail: "Keychain item removed. Sync stays off.", symbol: "key")
    }

    func syncNow() {
        Task { @MainActor in
            await syncEngine.syncNow(preferences: preferences)
            suppressSyncPush = true
            refresh()
            suppressSyncPush = false
            if case .error(let message) = syncStatus {
                notify(message, symbol: "exclamationmark.circle")
            } else if case .lastSynced = syncStatus {
                notify("Synced", detail: syncStatus.title, symbol: "arrow.triangle.2.circlepath")
            }
        }
    }

    /// Pulls `library.stowsync` into the local library even if the sync toggle is off.
    func restoreFromSyncFolder() {
        Task { @MainActor in
            let result = await syncEngine.restore(preferences: preferences)
            suppressSyncPush = true
            refresh()
            suppressSyncPush = false
            if case .error(let message) = syncStatus {
                notify(message, symbol: "exclamationmark.circle")
                return
            }
            guard let result else {
                notify("Couldn't restore from the sync folder", symbol: "exclamationmark.circle")
                return
            }
            if result.addedClips == 0 && result.addedSnippets == 0 && result.addedCollections == 0 {
                let detail = result.packageClips + result.packageSnippets == 0
                    ? "The sync package looks empty"
                    : "Already had everything from the package"
                notify("Nothing new to restore", detail: detail, symbol: "tray")
            } else {
                notify(
                    "Restored from sync",
                    detail: "\(result.addedClips) clips · \(result.addedSnippets) snippets",
                    symbol: "arrow.triangle.2.circlepath"
                )
            }
        }
    }

    /// Removes expired unpinned clips, orphaned image files, and compacts the database.
    func trimStorage() {
        let before = store.storageByteCount()
        do {
            let removed = try store.deleteExpired(
                textOlderThan: retentionCutoff(days: preferences.textRetentionDays),
                imageOlderThan: retentionCutoff(days: preferences.imageRetentionDays)
            )
            let orphanBytes = try store.reapOrphanedImages()
            if !removed.isEmpty {
                try store.reapImages(hashes: Set(removed.map(\.contentHash)))
            }
            try store.compactStorage()
            lastStorageEnforceAt = Date()
            refresh()
            let freed = max(0, before - storageByteCount)
            if removed.isEmpty && orphanBytes == 0 && freed == 0 {
                notify("Nothing to trim", symbol: "internaldrive")
            } else if freed > 0 {
                notify(
                    "Trimmed \(ByteFormat.string(for: freed))",
                    detail: removed.isEmpty ? nil : "Removed \(removed.count) expired \(removed.count == 1 ? "clip" : "clips")",
                    symbol: "internaldrive"
                )
            } else {
                notify(
                    removed.isEmpty ? "Storage cleaned up" : "Removed \(removed.count) expired \(removed.count == 1 ? "clip" : "clips")",
                    symbol: "internaldrive"
                )
            }
        } catch {
            notify("Couldn't trim storage", symbol: "exclamationmark.circle")
        }
    }

    @discardableResult
    func enforceStorageRules(force: Bool = false) -> Int {
        if !force, let lastStorageEnforceAt, Date().timeIntervalSince(lastStorageEnforceAt) < 60 {
            return 0
        }
        let textCutoff = retentionCutoff(days: preferences.textRetentionDays)
        let imageCutoff = retentionCutoff(days: preferences.imageRetentionDays)
        guard textCutoff != nil || imageCutoff != nil else {
            lastStorageEnforceAt = Date()
            storageByteCount = store.storageByteCount()
            return 0
        }
        do {
            let removed = try store.deleteExpired(textOlderThan: textCutoff, imageOlderThan: imageCutoff)
            if !removed.isEmpty {
                try store.reapImages(hashes: Set(removed.map(\.contentHash)))
                refresh()
            } else {
                storageByteCount = store.storageByteCount()
            }
            lastStorageEnforceAt = Date()
            return removed.count
        } catch {
            lastStorageEnforceAt = Date()
            return 0
        }
    }

    /// Indexes text inside image clips on this Mac. Runs after ingest and at launch for older screenshots.
    func scheduleOCRIndexing() {
        ocrTask?.cancel()
        ocrTask = Task { @MainActor [weak self] in
            await self?.indexPendingOCR()
        }
    }

    private func indexPendingOCR() async {
        while !Task.isCancelled {
            ocrPendingCount = (try? store.pendingOCRCount()) ?? 0
            let pending = (try? store.imageHashesNeedingOCR(limit: 8)) ?? []
            guard !pending.isEmpty else {
                ocrPendingCount = 0
                return
            }
            var updates: [String: String] = [:]
            for hash in pending {
                if Task.isCancelled { return }
                let url = store.url(forRelativePath: "images/\(hash).png")
                let imageData = try? Data(contentsOf: url)
                let recognized: String
                if let imageData {
                    recognized = await Task.detached(priority: .utility) {
                        ImageOCR.recognizeText(in: imageData) ?? ""
                    }.value
                } else {
                    recognized = ""
                }
                do {
                    try store.updateOCRText(contentHash: hash, ocrText: recognized)
                    updates[hash] = recognized
                } catch {
                    continue
                }
            }
            guard !updates.isEmpty else { continue }
            applyOCRUpdates(updates)
            ocrPendingCount = (try? store.pendingOCRCount()) ?? 0
        }
    }

    /// Patch OCR onto in-memory history without a full store reload.
    private func applyOCRUpdates(_ updates: [String: String]) {
        var changed = false
        for index in history.indices {
            let hash = history[index].contentHash
            guard let text = updates[hash] else { continue }
            history[index].ocrText = text
            changed = true
        }
        if changed, let selectedID,
           let selected = history.first(where: { $0.id == selectedID }),
           updates[selected.contentHash] != nil {
            loadPreview()
        }
        if changed {
            WidgetSnapshotPublisher.publish(from: self)
        }
    }

    func updateSlotHotkey(index: Int, keyCode: UInt32, carbonModifiers: UInt32, label: String) {
        guard let offset = slots.firstIndex(where: { $0.index == index }) else { return }
        slots[offset].hotkeyKeyCode = keyCode
        slots[offset].hotkeyCarbonModifiers = carbonModifiers
        slots[offset].hotkeyLabel = label
        notify("Slot \(index) shortcut updated", detail: label, symbol: "keyboard")
    }

    func performUndo() {
        guard let undo else { return }
        do {
            try store.restore(clips: undo.clips)
            try store.restoreSnippets(undo.snippets)
            self.undo = nil
            notify("Undone", symbol: "arrow.uturn.backward")
            refresh()
        } catch {
            notify("Couldn't undo that", symbol: "exclamationmark.circle")
        }
    }

    func saveSnippetFromSelection() {
        guard let clip = selectedClip() else { return }
        let full = materialized(clip)
        guard let text = full.text, !ClipText.isBlank(text) else {
            notify("That clip has no text to save", symbol: "exclamationmark.circle")
            return
        }
        let title = ClipText.previewLine(from: text, limit: 48)
        let kind: ClipKind = full.kind == .image || full.kind == .file ? .text : full.kind
        let board: UUID? = {
            if case .collection(let id) = collectionFilter { return id }
            return nil
        }()
        do {
            let snippet = try store.addSnippet(title: title, text: text, kind: kind, collectionID: board)
            refresh()
            notify("Saved to snippets", symbol: "text.badge.plus")
            library = .snippets
            selectedID = snippet.id
            selection = [snippet.id]
            loadPreview()
        } catch {
            notify("Couldn't save that snippet", symbol: "exclamationmark.circle")
        }
    }

    /// Selection chip: write plain text without opening the panel.
    func copyPlainTextFromSelectionChip(_ text: String) {
        guard !ClipText.isBlank(text) else { return }
        PasteService.writeText(text)
        notePasteboardWrite?()
    }

    /// Selection chip: save a snippet without switching the library or focusing Stow.
    func saveSnippetFromSelectionChip(_ text: String) {
        guard !ClipText.isBlank(text) else { return }
        let title = ClipText.previewLine(from: text, limit: 48)
        let kind = ClipClassifier.classify(
            text: text,
            html: nil,
            hasRTF: false,
            hasImage: false,
            fileURLs: []
        )
        do {
            _ = try store.addSnippet(title: title, text: text, kind: kind, collectionID: nil)
            refresh()
        } catch {
            // Chip flashes its own status; keep Stow quiet.
        }
    }

    func beginEditingSnippet(_ snippet: Snippet? = nil) {
        cancelEditBeforePaste()
        let target = snippet ?? selectedSnippet()
        guard let target else { return }
        snippetBeingEdited = target
    }

    func saveEditedSnippet(id: UUID, title: String, text: String, abbreviation: String?, note: String?) {
        do {
            let kind = ClipClassifier.classify(
                text: text,
                html: nil,
                hasRTF: false,
                hasImage: false,
                fileURLs: []
            )
            try store.updateSnippet(
                id: id,
                title: title,
                text: text,
                kind: kind,
                abbreviation: abbreviation,
                note: note
            )
            snippetBeingEdited = nil
            refresh()
            selectedID = id
            selection = [id]
            notify(
                SnippetAbbreviation.normalize(abbreviation) == nil
                    ? "Snippet updated"
                    : "Abbreviation ready",
                symbol: "textformat.abc"
            )
        } catch {
            let message = (error as? StoreError)?.description ?? "Couldn't update that snippet"
            notify(message, symbol: "exclamationmark.circle")
        }
    }

    func cancelSnippetEdit() {
        snippetBeingEdited = nil
    }

    func restoreSnippetWording(_ snippet: Snippet? = nil) {
        let target = snippet ?? selectedSnippet()
        guard let target else {
            notify("Select a snippet", symbol: "text.badge.plus")
            return
        }
        do {
            let restored = try store.restoreSnippetText(id: target.id)
            if snippetBeingEdited?.id == restored.id {
                snippetBeingEdited = restored
            }
            refresh()
            selectedID = restored.id
            selection = [restored.id]
            notify("Restored previous wording", symbol: "arrow.uturn.backward")
        } catch {
            let message = (error as? StoreError)?.description ?? "Couldn't restore that wording"
            notify(message, symbol: "exclamationmark.circle")
        }
    }

    func createCollection() {
        presentTextPrompt?(
            "New collection",
            "Snippets on this board stay when you clear history.",
            "",
            "Create"
        ) { [weak self] name in
            self?.addCollection(named: name)
        }
    }

    func renameCollection(_ id: UUID) {
        let current = collections.first { $0.id == id }?.name ?? ""
        presentTextPrompt?(
            "Rename collection",
            "The snippets on this board keep their place.",
            current,
            "Rename"
        ) { [weak self] name in
            self?.renameCollection(id, to: name)
        }
    }

    func addCollection(named name: String) {
        do {
            let collection = try store.addCollection(name: name)
            if library == .snippets, let selectedID {
                try store.setSnippetCollection(id: selectedID, collectionID: collection.id)
            }
            refresh()
            collectionFilter = .collection(collection.id)
            notify("Created \(collection.name)", symbol: "folder.badge.plus")
            relayoutQuickPanel?()
        } catch {
            notify("Couldn't create that collection", symbol: "exclamationmark.circle")
        }
    }

    func renameCollection(_ id: UUID, to name: String) {
        do {
            try store.renameCollection(id: id, name: name)
            refresh()
            notify("Renamed collection", symbol: "pencil")
        } catch {
            notify("Couldn't rename that collection", symbol: "exclamationmark.circle")
        }
    }

    func deleteCollection(_ id: UUID) {
        let name = collections.first { $0.id == id }?.name ?? "collection"
        do {
            try store.deleteCollection(id: id)
            if case .collection(let selected) = collectionFilter, selected == id {
                collectionFilter = .all
            }
            refresh()
            notify("Deleted \(name)", detail: "Snippets moved to Unfiled.", symbol: "folder")
            relayoutQuickPanel?()
        } catch {
            notify("Couldn't delete that collection", symbol: "exclamationmark.circle")
        }
    }

    func moveSnippet(_ id: UUID, to collectionID: UUID?) {
        do {
            try store.setSnippetCollection(id: id, collectionID: collectionID)
            refresh()
            if let collectionID, let name = collections.first(where: { $0.id == collectionID })?.name {
                notify("Moved to \(name)", symbol: "folder")
            } else {
                notify("Moved to Unfiled", symbol: "folder")
            }
        } catch {
            notify("Couldn't move that snippet", symbol: "exclamationmark.circle")
        }
    }

    func moveSelectedSnippet(to collectionID: UUID?) {
        guard library == .snippets, let id = selectedID else { return }
        moveSnippet(id, to: collectionID)
    }

    func reorderSelectedSnippet(by delta: Int) {
        guard library == .snippets, let id = selectedID else { return }
        reorderSnippet(id, by: delta)
    }

    func dropSnippet(_ draggedID: UUID, onto targetID: UUID) {
        guard draggedID != targetID,
              let dragged = snippets.first(where: { $0.id == draggedID }),
              let target = snippets.first(where: { $0.id == targetID }) else { return }
        do {
            if dragged.collectionID != target.collectionID {
                try store.setSnippetCollection(id: draggedID, collectionID: target.collectionID)
                refresh()
            }
            let peers = snippets
                .filter { $0.collectionID == target.collectionID }
                .sorted {
                    if $0.pinned != $1.pinned { return $0.pinned && !$1.pinned }
                    if $0.sortOrder != $1.sortOrder { return $0.sortOrder < $1.sortOrder }
                    return $0.createdAt > $1.createdAt
                }
                .map(\.id)
                .filter { $0 != draggedID }
            guard let targetIndex = peers.firstIndex(of: targetID) else { return }
            var ordered = peers
            ordered.insert(draggedID, at: targetIndex)
            try store.reorderSnippets(ids: ordered)
            refresh()
            selectOnly(draggedID)
        } catch {
            notify("Couldn't reorder that snippet", symbol: "exclamationmark.circle")
        }
    }

    private func reorderSnippet(_ id: UUID, by delta: Int) {
        guard let snippet = snippets.first(where: { $0.id == id }) else { return }
        let peers = snippets
            .filter { $0.collectionID == snippet.collectionID }
            .sorted {
                if $0.pinned != $1.pinned { return $0.pinned && !$1.pinned }
                if $0.sortOrder != $1.sortOrder { return $0.sortOrder < $1.sortOrder }
                return $0.createdAt > $1.createdAt
            }
        guard let index = peers.firstIndex(where: { $0.id == id }) else { return }
        let next = index + delta
        guard peers.indices.contains(next) else { return }
        var ordered = peers.map(\.id)
        ordered.swapAt(index, next)
        do {
            try store.reorderSnippets(ids: ordered)
            refresh()
            select(id)
        } catch {
            notify("Couldn't reorder that snippet", symbol: "exclamationmark.circle")
        }
    }

    private func matchesCollectionFilter(_ snippet: Snippet) -> Bool {
        switch collectionFilter {
        case .all: true
        case .unfiled: snippet.collectionID == nil
        case .collection(let id): snippet.collectionID == id
        }
    }

    private func sortedSnippets(_ items: [Snippet]) -> [Snippet] {
        items.sorted {
            if $0.pinned != $1.pinned { return $0.pinned && !$1.pinned }
            if $0.sortOrder != $1.sortOrder { return $0.sortOrder < $1.sortOrder }
            return $0.createdAt > $1.createdAt
        }
    }

    func finishFirstRun() {
        preferences.hasSeenFirstRun = true
        showPermission = false
        focusToken += 1
    }

    func notify(_ title: String, detail: String? = nil, symbol: String = "checkmark.circle.fill", offersUndo: Bool = false) {
        let notice = Notice(title: title, detail: detail, symbol: symbol, offersUndo: offersUndo)
        self.notice = notice
        noticeTask?.cancel()
        noticeTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(offersUndo ? 6 : 2.2))
            guard !Task.isCancelled, self.notice?.id == notice.id else { return }
            self.notice = nil
            if offersUndo, let pending = self.undo {
                let hashes = Set(pending.clips.map(\.contentHash))
                try? self.store.reapImages(hashes: hashes)
                self.undo = nil
            }
        }
    }

    func refreshAccessibilityTrust() {
        guard AccessibilityClient.isTrusted(prompt: false) else { return }
        showPermission = false
    }

    func expireTransientState() {
        let before = menuBarState
        if let undo, Date() >= undo.deadline {
            let hashes = Set(undo.clips.map(\.contentHash))
            try? store.reapImages(hashes: hashes)
            self.undo = nil
        }
        if let until = preferences.pauseUntil, Date() >= until {
            preferences.pauseUntil = nil
        }
        if let until = preferences.frontAppPauseUntil, Date() >= until {
            preferences.frontAppPauseUntil = nil
            preferences.frontAppPauseBundleID = nil
            preferences.frontAppPauseName = nil
        }
        purgeShortLivedClips()
        enforceStorageRules()
        if before != menuBarState {
            onChromeChange?()
        }
    }

    private func applyShortCodeExpiry(_ draft: inout ClipDraft) {
        guard preferences.shortCodeExpiryEnabled else { return }
        let body = draft.text ?? draft.preview
        guard ShortCodePolicy.matches(text: body, kind: draft.kind, pattern: preferences.shortCodePattern) else {
            return
        }
        draft.expiresAt = ShortCodePolicy.expiresAt(
            createdAt: draft.createdAt,
            lifetimeSeconds: preferences.shortCodeLifetimeSeconds
        )
    }

    private func purgeShortLivedClips() {
        let removed = (try? store.deleteExpiredShortLived()) ?? []
        guard !removed.isEmpty else { return }
        let hashes = Set(removed.map(\.contentHash))
        try? store.reapImages(hashes: hashes)
        refresh()
    }

    func shortcutIndex(for clip: Clip) -> Int? {
        guard let index = flattenedHistory.firstIndex(where: { $0.id == clip.id }) else { return nil }
        return index + 1
    }

    func shortcutIndex(for snippet: Snippet) -> Int? {
        guard query.isEmpty, let index = orderedSnippets.firstIndex(where: { $0.id == snippet.id }) else {
            return nil
        }
        return index + 1
    }

    func selectedHistoryClip() -> Clip? {
        allHistoryMembers.first { $0.id == selectedID }
            ?? flattenedHistory.first { $0.id == selectedID }
    }

    func selectedSnippet() -> Snippet? {
        visibleSnippets.first { $0.id == selectedID }
    }

    private func selectedClip() -> Clip? {
        if library == .snippets, let snippet = selectedSnippet() {
            return Clip(
                id: snippet.id,
                createdAt: snippet.createdAt,
                pinned: false,
                sourceAppName: "Snippet",
                sourceBundleID: "",
                kind: snippet.kind,
                preview: snippet.preview,
                text: snippet.text,
                html: nil,
                rtf: nil,
                imageRelativePath: nil,
                thumbRelativePath: nil,
                fileURLs: [],
                colorHex: ColorValue.parse(snippet.text)?.hex,
                contentHash: snippet.id.uuidString,
                imageWidth: nil,
                imageHeight: nil,
                byteSize: snippet.text.utf8.count,
                copyCount: 1,
                ocrText: nil
            )
        }
        if let selectedID,
           let match = copiesByHash.values.joined().first(where: { $0.id == selectedID }) {
            return match
        }
        return selectedHistoryClip()
    }

    private func materialized(_ clip: Clip) -> Clip {
        if library == .snippets { return clip }
        return (try? store.payload(id: clip.id)) ?? clip
    }

    private func writeSelection(plain: Bool) -> Bool {
        guard let clip = selectedClip() else { return false }
        let full = clipForClipboard(materialized(clip))
        commitWrite(full, plain: plain || full.kind == .code)
        return true
    }

    /// Applies a preview paste draft when present. Never updates the store.
    private func clipForClipboard(_ clip: Clip) -> Clip {
        guard let draft = previewPasteDraft,
              previewPasteDraftID == clip.id || previewPasteDraftID == selectedID else {
            return clip
        }
        return PreviewPasteDraft.applying(draft, to: clip)
    }

    private func commitWrite(_ clip: Clip, plain: Bool, imageData: Data? = nil) {
        let image = imageData ?? PasteService.imageData(for: clip, store: store)
        PasteService.write(clip, plain: plain, imageData: image)
        notePasteboardWrite?()
    }

    private func loadPreview() {
        guard library == .history, let clip = selectedClip() else {
            preview = selectedClip()
            return
        }
        preview = materialized(clip)
    }

    private func containsSelection(_ id: UUID) -> Bool {
        if allHistoryMembers.contains(where: { $0.id == id }) { return true }
        if visibleSnippets.contains(where: { $0.id == id }) { return true }
        return copiesByHash.values.joined().contains { $0.id == id }
    }

    private func stageUndo(clips: [Clip], snippets: [Snippet], message: String) {
        if let existing = undo {
            try? store.reapImages(hashes: Set(existing.clips.map(\.contentHash)))
        }
        undo = UndoState(clips: clips, snippets: snippets, message: message, deadline: Date().addingTimeInterval(6))
        notify(message, symbol: "trash", offersUndo: true)
    }

    private func appWorthExcluding() -> NSRunningApplication? {
        if let front = NSWorkspace.shared.frontmostApplication,
           front.bundleIdentifier != Bundle.main.bundleIdentifier {
            return front
        }
        return previousApp
    }

    private func retentionCutoff(days: Int) -> Date? {
        guard days > 0 else { return nil }
        return Calendar.current.date(byAdding: .day, value: -days, to: Date())
    }
}
