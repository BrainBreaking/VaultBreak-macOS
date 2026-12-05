import Foundation

enum VaultBreakURLParser {
    static let callbackScheme = "vaultbreak"

    enum Action: Equatable {
        case open
        case sessionUpdated
        case accountDeleted
        /// Universal Link / HTTPS path `/h/{token}` (best-effort → Inbox).
        case handoffLink(token: String)
        /// Custom scheme `vaultbreak://inbox/handoff/{id}`.
        case handoffInboxID(id: String)
    }

    enum AuthenticationResult: String {
        case approved
        case denied
    }

    static func action(for url: URL) -> Action? {
        if let token = handoffRetrieveToken(from: url) {
            return .handoffLink(token: token)
        }
        guard url.scheme?.lowercased() == callbackScheme else { return nil }
        if let id = inboxHandoffID(from: url) {
            return .handoffInboxID(id: id)
        }
        guard let host = url.host?.lowercased() else { return nil }
        switch host {
        case "open": return .open
        case "session-updated": return .sessionUpdated
        case "account-deleted": return .accountDeleted
        default: return nil
        }
    }

    /// `vaultbreak://inbox/handoff/{id}` (host `inbox`, path `/handoff/{id}`).
    static func inboxHandoffID(from url: URL) -> String? {
        guard url.scheme?.lowercased() == callbackScheme,
              url.host?.lowercased() == "inbox"
        else { return nil }
        let parts = url.path.split(separator: "/").map(String.init)
        guard parts.count >= 2, parts[0].lowercased() == "handoff" else { return nil }
        let id = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
        return id.isEmpty ? nil : id
    }

    /// Parses `https://vault.brainbreaking.com/h/{token}` (and matching VaultBreakWeb host).
    static func handoffRetrieveToken(from url: URL) -> String? {
        let scheme = url.scheme?.lowercased()
        guard scheme == "https" || scheme == "http" else { return nil }
        guard let host = url.host?.lowercased() else { return nil }
        var allowedHosts = Set<String>()
        if let productionHost = VaultBreakWeb.productionBaseURL.host?.lowercased() {
            allowedHosts.insert(productionHost)
        }
        if let baseHost = VaultBreakWeb.baseURL.host?.lowercased() {
            allowedHosts.insert(baseHost)
        }
        if allowedHosts.isEmpty {
            allowedHosts.insert("vault.brainbreaking.com")
        }
        guard allowedHosts.contains(host) else { return nil }
        let parts = url.path.split(separator: "/").map(String.init)
        guard parts.count >= 2, parts[0].lowercased() == "h" else { return nil }
        let token = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
        return token.isEmpty ? nil : token
    }

    static func authenticationResult(for url: URL) -> AuthenticationResult? {
        guard action(for: url) == .sessionUpdated else { return nil }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard let raw = items.first(where: { $0.name.lowercased() == "result" })?.value?.lowercased(),
              let result = AuthenticationResult(rawValue: raw)
        else { return nil }
        return result
    }

    static func isExactAccountDeletedCallback(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == callbackScheme,
              url.host?.lowercased() == "account-deleted"
        else { return false }
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        return (components?.path ?? "").isEmpty
            && (components?.queryItems?.isEmpty ?? true)
            && components?.fragment == nil
    }
}
