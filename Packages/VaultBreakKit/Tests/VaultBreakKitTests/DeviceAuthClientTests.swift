import XCTest
@testable import VaultBreakKit

final class DeviceAuthClientKitTests: XCTestCase {
    func testDefaultClientIsMacOS() {
        let client = DeviceAuthClient(baseURL: URL(string: "https://vault.example.com")!)
        XCTAssertEqual(client.client, "macos")
    }

    func testIOSClientCanBeConfigured() {
        let client = DeviceAuthClient(
            baseURL: URL(string: "https://vault.example.com")!,
            client: "ios"
        )
        XCTAssertEqual(client.client, "ios")
    }

    func testHandoffDecodesOptionalDeliveryFields() throws {
        let json = """
        {
          "id": "h-1",
          "title": "Keys",
          "status": "pending",
          "expiresAt": "2026-04-01T18:30:00Z",
          "oneTime": true,
          "secretCount": 1,
          "createdAt": "2026-03-15T09:00:00Z",
          "delivery": "app",
          "recipientMatched": true
        }
        """.data(using: .utf8)!
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let handoff = try decoder.decode(Handoff.self, from: json)
        XCTAssertEqual(handoff.delivery, "app")
        XCTAssertEqual(handoff.recipientMatched, true)
    }
}
