import XCTest
@testable import VaultBreakiOS

final class InboxPendingRoutingTests: XCTestCase {
    func testPendingIDFoundPresents() {
        XCTAssertEqual(
            InboxPendingRouting.actionForPendingHandoffID(
                handoffFound: true,
                isLoading: false,
                refreshAlreadyAttempted: false
            ),
            .present
        )
    }

    func testPendingIDMissingWhileLoadingWaits() {
        XCTAssertEqual(
            InboxPendingRouting.actionForPendingHandoffID(
                handoffFound: false,
                isLoading: true,
                refreshAlreadyAttempted: false
            ),
            .waitForLoad
        )
    }

    func testPendingIDMissingTriggersRefreshBeforeAbandon() {
        XCTAssertEqual(
            InboxPendingRouting.actionForPendingHandoffID(
                handoffFound: false,
                isLoading: false,
                refreshAlreadyAttempted: false
            ),
            .refreshInbox
        )
        XCTAssertEqual(
            InboxPendingRouting.actionForPendingHandoffID(
                handoffFound: false,
                isLoading: false,
                refreshAlreadyAttempted: true
            ),
            .abandonRoute
        )
    }
}