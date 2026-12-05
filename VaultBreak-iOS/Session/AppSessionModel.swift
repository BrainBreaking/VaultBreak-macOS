import Foundation
import UIKit

@MainActor
final class AppSessionModel: ObservableObject {
    @Published private(set) var session: Session?

    private let store: KeychainSessionStore
    /// Last registered APNs token (hex) for unregister on sign-out.
    var lastApnsToken: String?

    var isSignedIn: Bool { session != nil }

    var accountLabel: String? {
        guard let session else { return nil }
        if let email = session.email?.trimmingCharacters(in: .whitespacesAndNewlines), !email.isEmpty {
            return email
        }
        return "Signed in"
    }

    init(store: KeychainSessionStore = KeychainSessionStore()) {
        self.store = store
        reload()
    }

    func makeAPIClient(urlSession: URLSession = .shared) throws -> APIClient {
        guard let session else {
            throw APIClientError.unauthorized
        }
        return try APIClient(session: session, urlSession: urlSession) { [weak self] in
            Task { @MainActor in
                try? self?.clearSession()
            }
        }
    }

    func reload() {
        session = store.load()
    }

    func clearSession() throws {
        if let token = lastApnsToken, let client = try? makeAPIClient() {
            Task {
                try? await client.unregisterApnsDevice(token: token, platform: "ios")
            }
        }
        try store.clear()
        session = nil
        lastApnsToken = nil
    }

    func applySession(_ session: Session) throws {
        try store.save(session)
        self.session = session
    }

    func openManageOnWeb() {
        UIApplication.shared.open(VaultBreakWeb.overviewURL)
    }

    func handleOpenURL(_ url: URL) -> VaultBreakURLParser.Action? {
        let action = VaultBreakURLParser.action(for: url)
        switch action {
        case .sessionUpdated:
            reload()
        case .open, .accountDeleted, .handoffLink, .handoffInboxID, nil:
            break
        }
        return action
    }
}
