import Foundation

@MainActor
final class ConsoleNavigationModel: ObservableObject {
    enum Tab: Hashable {
        case secrets
        case handoffs
        case inbox
    }

    @Published var selectedTab: Tab = .secrets
    @Published private(set) var pendingHandoffToken: String?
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
}