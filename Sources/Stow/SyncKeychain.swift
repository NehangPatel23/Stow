import AppKit
import Foundation
import Security

/// Local Keychain storage for the sync passphrase. Never written to UserDefaults.
enum SyncKeychain {
    private static let service = "com.nehangpatel.Stow.sync"
    private static let account = "passphrase"

    /// Shown in the macOS Keychain access dialog as the item name.
    static let itemLabel = "Stow sync passphrase"

    /// Short Keychain Access / dialog description.
    static let itemDescription = "Encrypts optional folder sync packages"

    /// Longer note stored on the Keychain item (visible in Keychain Access).
    static let itemComment = """
    Used only for Stow’s optional folder sync. Allow lets Stow encrypt and decrypt \
    history and snippets you chose to sync. Deny leaves local clipboard history alone; \
    Sync stays unavailable until you Allow or save the passphrase again. Ordinary copies \
    never use this item. Secrets never sync.
    """

    static let accessExplanationTitle = "Stow uses Keychain for Sync"

    static let accessExplanationBody = """
    macOS may ask whether Stow can use an item in your Keychain.

    Why it’s needed
    Stow keeps the Sync passphrase in the Keychain instead of plain preferences. That passphrase encrypts packages in the folder you chose for Sync.

    If you Allow
    Stow can read or save that passphrase so Sync can encrypt and decrypt history and snippets you turned on. Clipboard history on this Mac stays local unless Sync is enabled.

    If you Deny
    Everyday clipboard history, snippets, and pasting keep working. Sync cannot run until you Allow, or clear and save the passphrase again in Settings → Sync.

    Stow does not put ordinary copies in the Keychain. Secret-like clips never sync.
    """

    @MainActor
    private static var didExplainAccessThisLaunch = false

    /// Explain before a Keychain read/write that may show the system access dialog.
    @MainActor
    static func explainAccessIfNeeded() {
        guard !didExplainAccessThisLaunch else { return }
        didExplainAccessThisLaunch = true
        let alert = NSAlert()
        alert.messageText = accessExplanationTitle
        alert.informativeText = accessExplanationBody
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Continue")
        alert.runModal()
    }

    static func loadPassphrase() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let value = String(data: data, encoding: .utf8),
              !value.isEmpty else {
            return nil
        }
        return value
    }

    static func savePassphrase(_ passphrase: String) throws {
        let trimmed = passphrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw SyncCryptoError.emptyPassphrase }
        guard let data = trimmed.data(using: .utf8) else {
            throw SyncCryptoError.invalidFormat
        }

        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(base as CFDictionary)

        var add = base
        add[kSecValueData as String] = data
        add[kSecAttrLabel as String] = itemLabel
        add[kSecAttrDescription as String] = itemDescription
        add[kSecAttrComment as String] = itemComment
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let status = SecItemAdd(add as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw StoreError.sqlite("Couldn't save the sync passphrase.")
        }
    }

    static func clearPassphrase() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }

    /// Prefer Preferences.syncPassphraseConfigured so Settings/launch do not probe Keychain.
    static var hasPassphrase: Bool {
        loadPassphrase() != nil
    }
}
