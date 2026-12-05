import Foundation

@MainActor
final class AppNavigationModel: ObservableObject {
    enum Tab: Hashable {
        case secrets
        case inbox
        case account
    }

    @Published var selectedTab: Tab = .secrets
    /// Token from Universal Link `/h/{token}` — opens inbox detail for token import.
    @Published private(set) var pendingHandoffToken: String?
    /// Inbox handoff id from push or `vaultbreak://inbox/handoff/{id}`.
    @Published private(set) var pendingHandoffID: String?

    func selectInbox(pendingHandoffToken: String? = nil, pendingHandoffID: String? = nil) {
        if let pendingHandoffToken {
            self.pendingHandoffToken = pendingHandoffToken
        }
        if let pendingHandoffID {
            self.pendingHandoffID = pendingHandoffID
        }
        selectedTab = .inbox
    }

    func clearPendingHandoff() {
        pendingHandoffToken = nil
        pendingHandoffID = nil
    }

    func clearPendingHandoffToken() {
        clearPendingHandoff()
    }
}
