import XCTest
@testable import VaultBreakiOS

final class VaultBreakURLParserTests: XCTestCase {
    func testSessionUpdatedAction() {
        let url = URL(string: "vaultbreak://session-updated?result=approved")!
        XCTAssertEqual(VaultBreakURLParser.action(for: url), .sessionUpdated)
        XCTAssertEqual(VaultBreakURLParser.authenticationResult(for: url), .approved)
    }

    func testExactAccountDeletedCallback() {
        let exact = URL(string: "vaultbreak://account-deleted")!
        XCTAssertTrue(VaultBreakURLParser.isExactAccountDeletedCallback(exact))
        let withQuery = URL(string: "vaultbreak://account-deleted?x=1")!
        XCTAssertFalse(VaultBreakURLParser.isExactAccountDeletedCallback(withQuery))
    }

    func testHandoffUniversalLink() {
        let url = URL(string: "https://vault.brainbreaking.com/h/token-abc")!
        XCTAssertEqual(VaultBreakURLParser.action(for: url), .handoffLink(token: "token-abc"))
        XCTAssertEqual(VaultBreakURLParser.handoffRetrieveToken(from: url), "token-abc")
    }

    func testNonVaultHostIgnored() {
        let url = URL(string: "https://example.com/h/token-abc")!
        XCTAssertNil(VaultBreakURLParser.action(for: url))
    }

    func testInboxHandoffDeepLink() {
        let url = URL(string: "vaultbreak://inbox/handoff/ho-42")!
        XCTAssertEqual(VaultBreakURLParser.action(for: url), .handoffInboxID(id: "ho-42"))
        XCTAssertEqual(VaultBreakURLParser.inboxHandoffID(from: url), "ho-42")
    }

    func testInboxHandoffDeepLinkInvalidPath() {
        let url = URL(string: "vaultbreak://inbox/other/ho-42")!
        XCTAssertNil(VaultBreakURLParser.inboxHandoffID(from: url))
    }
}
