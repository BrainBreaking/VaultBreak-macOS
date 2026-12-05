import Foundation

/// Decides how to resolve push/deep-link routing by handoff id against the current inbox list.
enum InboxPendingIDRouteAction: Equatable {
    case present
    case refreshInbox
    case waitForLoad
    case abandonRoute
}

enum InboxPendingRouting {
    static func actionForPendingHandoffID(
        handoffFound: Bool,
        isLoading: Bool,
        refreshAlreadyAttempted: Bool
    ) -> InboxPendingIDRouteAction {
        if handoffFound { return .present }
        if isLoading { return .waitForLoad }
        if refreshAlreadyAttempted { return .abandonRoute }
        return .refreshInbox
    }
}