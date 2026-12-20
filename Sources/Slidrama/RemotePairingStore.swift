import Foundation

/// Persists trusted phone-remote tokens in the app's UserDefaults.
/// (Ad-hoc signed builds change identity on every rebuild, which makes
/// Keychain ACL prompts reappear; low-sensitivity LAN pairing tokens are
/// stored with the app's preferences instead.)
enum RemotePairingStore {
    private static let fallbackKey = "slidrama.remoteTokens"
    private static let rolesKey = "slidrama.remoteRoles"

    static func loadTokens() -> [String] {
        UserDefaults.standard.stringArray(forKey: fallbackKey) ?? []
    }

    static func saveTokens(_ tokens: [String]) {
        UserDefaults.standard.set(tokens, forKey: fallbackKey)
    }

    static func loadRoles() -> [String: String] {
        UserDefaults.standard.dictionary(forKey: rolesKey) as? [String: String] ?? [:]
    }

    static func saveRoles(_ roles: [String: String]) {
        UserDefaults.standard.set(roles, forKey: rolesKey)
    }

    static func removeRole(_ token: String) {
        var roles = loadRoles()
        roles.removeValue(forKey: token)
        saveRoles(roles)
    }

    static func addToken(_ token: String, to existing: [String]) -> [String] {
        var tokens = existing
        if !tokens.contains(token) { tokens.append(token) }
        saveTokens(tokens)
        return tokens
    }

    static func removeToken(_ token: String, from existing: [String]) -> [String] {
        let tokens = existing.filter { $0 != token }
        saveTokens(tokens)
        return tokens
    }
}
