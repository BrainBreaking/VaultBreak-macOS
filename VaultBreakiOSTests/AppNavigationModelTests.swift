import XCTest
@testable import VaultBreakiOS

final class AppNavigationModelTests: XCTestCase {
    @MainActor
    func testSelectInboxSwitchesTab() {
        let navigation = AppNavigationModel()
        XCTAssertEqual(navigation.selectedTab, .secrets)
        navigation.selectInbox()
        XCTAssertEqual(navigation.selectedTab, .inbox)
    }

    @MainActor
    func testSelectInboxWithPendingToken() {
        let navigation = AppNavigationModel()
        navigation.selectInbox(pendingHandoffToken: "tok")
        XCTAssertEqual(navigation.selectedTab, .inbox)
        XCTAssertEqual(navigation.pendingHandoffToken, "tok")
        navigation.clearPendingHandoff()
        XCTAssertNil(navigation.pendingHandoffToken)
    }

    @MainActor
    func testSelectInboxWithPendingID() {
        let navigation = AppNavigationModel()
        navigation.selectInbox(pendingHandoffID: "ho-push-1")
        XCTAssertEqual(navigation.selectedTab, .inbox)
        XCTAssertEqual(navigation.pendingHandoffID, "ho-push-1")
        navigation.clearPendingHandoff()
        XCTAssertNil(navigation.pendingHandoffID)
        XCTAssertNil(navigation.pendingHandoffToken)
    }

    @MainActor
    func testSelectInboxWithTokenAndID() {
        let navigation = AppNavigationModel()
        navigation.selectInbox(pendingHandoffToken: "t1", pendingHandoffID: "h1")
        XCTAssertEqual(navigation.pendingHandoffToken, "t1")
        XCTAssertEqual(navigation.pendingHandoffID, "h1")
    }
}
