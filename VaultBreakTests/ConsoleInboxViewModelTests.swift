import XCTest
@testable import VaultBreak

private func sampleInboxHandoff(
    id: String = "ho-in-1",
    title: String = "Shared API key",
    status: String = HandoffAttention.pendingStatus
) -> InboxHandoff {
    let date = ISO8601DateFormatter().date(from: "2026-03-01T12:00:00Z")!
    return InboxHandoff(
        id: id,
        title: title,
        message: nil,
        status: status,
        expiresAt: date.addingTimeInterval(86_400),
        oneTime: true,
        secretCount: 1,
        createdAt: date,
        delivery: "app",
        createdByEmail: "sender@example.com",
        importedAt: nil
    )
}

@MainActor
private final class MockInboxClient: InboxAPIClient, @unchecked Sendable {
    var listResult: Result<[InboxHandoff], Error> = .success([])
    var importResult: Result<SecretMetadata, Error> = .failure(APIClientError.invalidHandoffID)
    private(set) var importCallCount = 0
    private(set) var lastImportID: String?
    var importByTokenResult: Result<SecretMetadata, Error> = .failure(APIClientError.httpError(statusCode: 501, message: "unused"))
    private(set) var importByTokenCallCount = 0
    private(set) var lastRetrieveToken: String?

    func listInboxHandoffs() async throws -> [InboxHandoff] {
        try listResult.get()
    }

    func importInboxHandoff(id: String) async throws -> SecretMetadata {
        importCallCount += 1
        lastImportID = id
        return try importResult.get()
    }

    func importInboxHandoffByToken(retrieveToken: String, name: String?) async throws -> SecretMetadata {
        importByTokenCallCount += 1
        lastRetrieveToken = retrieveToken
        return try importByTokenResult.get()
    }
}

@MainActor
final class ConsoleInboxViewModelTests: XCTestCase {
    func testLoadInboxSuccess() async {
        let client = MockInboxClient()
        let item = sampleInboxHandoff()
        client.listResult = .success([item])
        let viewModel = ConsoleInboxViewModel(clientFactory: { client })

        await viewModel.loadInbox()

        XCTAssertEqual(viewModel.handoffs.count, 1)
        XCTAssertEqual(viewModel.handoffs[0].id, "ho-in-1")
        XCTAssertNil(viewModel.loadError)
    }

    func testImportSuccessSetsSecretNameAndRefreshes() async {
        let client = MockInboxClient()
        let pending = sampleInboxHandoff()
        let imported = sampleInboxHandoff(status: "imported")
        let date = ISO8601DateFormatter().date(from: "2026-03-01T12:00:00Z")!
        client.listResult = .success([pending])
        client.importResult = .success(
            SecretMetadata(
                id: "sec-imported",
                name: "API key",
                labels: nil,
                createdAt: date,
                updatedAt: date
            )
        )

        let viewModel = ConsoleInboxViewModel(clientFactory: { client })
        await viewModel.loadInbox()
        client.listResult = .success([imported])

        let ok = await viewModel.importHandoff(id: pending.id)

        XCTAssertTrue(ok)
        XCTAssertEqual(client.importCallCount, 1)
        XCTAssertEqual(client.lastImportID, pending.id)
        XCTAssertEqual(viewModel.lastImportedSecretName, "API key")
        XCTAssertEqual(viewModel.handoffs[0].status, "imported")
    }

    func testImportMissingClientSetsError() async {
        let viewModel = ConsoleInboxViewModel(clientFactory: { nil })
        let ok = await viewModel.importHandoff(id: "ho-1")
        XCTAssertFalse(ok)
        XCTAssertEqual(viewModel.actionError, "Not signed in")
    }

    func testCanImportOnlyPending() {
        let viewModel = ConsoleInboxViewModel(clientFactory: { nil })
        XCTAssertTrue(viewModel.canImport(sampleInboxHandoff()))
        XCTAssertFalse(viewModel.canImport(sampleInboxHandoff(status: "imported")))
    }

    func testImportByTokenSuccess() async {
        let client = MockInboxClient()
        let date = ISO8601DateFormatter().date(from: "2026-03-01T12:00:00Z")!
        client.importByTokenResult = .success(
            SecretMetadata(
                id: "sec-tok",
                name: "From link",
                labels: nil,
                createdAt: date,
                updatedAt: date
            )
        )
        let viewModel = ConsoleInboxViewModel(clientFactory: { client })

        let ok = await viewModel.importHandoffByToken("ul-token-1")

        XCTAssertTrue(ok)
        XCTAssertEqual(viewModel.lastImportedSecretName, "From link")
        XCTAssertEqual(client.importByTokenCallCount, 1)
        XCTAssertEqual(client.lastRetrieveToken, "ul-token-1")
    }

    func testHandoffLookupByID() async {
        let client = MockInboxClient()
        client.listResult = .success([sampleInboxHandoff(id: "ho-99")])
        let viewModel = ConsoleInboxViewModel(clientFactory: { client })
        await viewModel.loadInbox()
        XCTAssertEqual(viewModel.handoff(id: "ho-99")?.title, "Shared API key")
        XCTAssertNil(viewModel.handoff(id: "missing"))
    }
}
