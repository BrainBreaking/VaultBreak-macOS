import XCTest
@testable import VaultBreakiOS

private func sampleInboxHandoff(
    id: String = "ho-in-1",
    status: String = HandoffAttention.pendingStatus,
    importedAt: Date? = nil
) -> InboxHandoff {
    let date = ISO8601DateFormatter().date(from: "2026-03-01T12:00:00Z")!
    return InboxHandoff(
        id: id,
        title: "Shared API key",
        message: nil,
        status: status,
        expiresAt: date.addingTimeInterval(86_400),
        oneTime: true,
        secretCount: 1,
        createdAt: date,
        delivery: "app",
        createdByEmail: "sender@example.com",
        importedAt: importedAt
    )
}

@MainActor
private final class MockInboxClient: InboxAPIClient, @unchecked Sendable {
    var listResult: Result<[InboxHandoff], Error> = .success([])
    var importResult: Result<SecretMetadata, Error> = .failure(APIClientError.invalidHandoffID)
    private(set) var importCallCount = 0
    private(set) var importByTokenCallCount = 0
    var importByTokenResult: Result<SecretMetadata, Error> = .failure(APIClientError.invalidHandoffID)

    func listInboxHandoffs() async throws -> [InboxHandoff] {
        try listResult.get()
    }

    func importInboxHandoff(id: String) async throws -> SecretMetadata {
        importCallCount += 1
        return try importResult.get()
    }

    func importInboxHandoffByToken(retrieveToken: String, name: String?) async throws -> SecretMetadata {
        importByTokenCallCount += 1
        return try importByTokenResult.get()
    }
}

@MainActor
final class InboxViewModelTests: XCTestCase {
    func testLoadSuccess() async {
        let client = MockInboxClient()
        client.listResult = .success([sampleInboxHandoff()])
        let viewModel = InboxViewModel(clientFactory: { client })

        await viewModel.load()

        XCTAssertEqual(viewModel.handoffs.count, 1)
        XCTAssertEqual(viewModel.handoffs[0].id, "ho-in-1")
        XCTAssertNil(viewModel.loadError)
    }

    func testImportSuccess() async {
        let client = MockInboxClient()
        let pending = sampleInboxHandoff()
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
        let viewModel = InboxViewModel(clientFactory: { client })
        await viewModel.load()
        client.listResult = .success([sampleInboxHandoff(status: "imported")])

        let ok = await viewModel.importHandoff(id: pending.id)

        XCTAssertTrue(ok)
        XCTAssertEqual(viewModel.lastImportedSecretName, "API key")
        XCTAssertEqual(client.importCallCount, 1)
    }

    func testCanImport() {
        let viewModel = InboxViewModel(clientFactory: { MockInboxClient() })
        XCTAssertTrue(viewModel.canImport(sampleInboxHandoff()))
        XCTAssertFalse(viewModel.canImport(sampleInboxHandoff(status: "imported")))
        XCTAssertFalse(viewModel.canImport(sampleInboxHandoff(importedAt: Date())))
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
        let viewModel = InboxViewModel(clientFactory: { client })

        let ok = await viewModel.importHandoffByToken("ul-token-1")

        XCTAssertTrue(ok)
        XCTAssertEqual(viewModel.lastImportedSecretName, "From link")
        XCTAssertEqual(client.importByTokenCallCount, 1)
    }

    func testImportSetsAndClearsFlagAndIgnoresDoubleSubmit() async {
        let client = GatedIOSInboxClient()
        let date = ISO8601DateFormatter().date(from: "2026-03-01T12:00:00Z")!
        client.importResult = .success(
            SecretMetadata(
                id: "sec-imported",
                name: "API key",
                labels: nil,
                createdAt: date,
                updatedAt: date
            )
        )
        let viewModel = InboxViewModel(clientFactory: { client })
        let first = Task { await viewModel.importHandoff(id: "ho-in-1") }
        await client.waitUntilImportStarted()
        XCTAssertEqual(viewModel.isImportingID, "ho-in-1")

        let ignored = await viewModel.importHandoff(id: "ho-in-2")
        XCTAssertFalse(ignored)
        XCTAssertEqual(client.importCallCount, 1)

        client.releaseImport()
        let ok = await first.value
        XCTAssertTrue(ok)
        XCTAssertNil(viewModel.isImportingID)
    }

    func testHandoffLookupByID() async {
        let client = MockInboxClient()
        client.listResult = .success([sampleInboxHandoff(id: "ho-99")])
        let viewModel = InboxViewModel(clientFactory: { client })
        await viewModel.load()
        XCTAssertEqual(viewModel.handoff(id: "ho-99")?.title, "Shared API key")
        XCTAssertNil(viewModel.handoff(id: "missing"))
    }
}

@MainActor
private final class GatedIOSInboxClient: InboxAPIClient, @unchecked Sendable {
    var importResult: Result<SecretMetadata, Error> = .failure(APIClientError.invalidHandoffID)
    private(set) var importCallCount = 0
    private var importGate: CheckedContinuation<Void, Never>?
    private var importStartWaiter: CheckedContinuation<Void, Never>?
    private var importSuspensionsRemaining = 1

    func listInboxHandoffs() async throws -> [InboxHandoff] { [] }

    func importInboxHandoff(id: String) async throws -> SecretMetadata {
        importCallCount += 1
        if importSuspensionsRemaining > 0 {
            importSuspensionsRemaining -= 1
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                importGate = continuation
                importStartWaiter?.resume()
                importStartWaiter = nil
            }
        }
        return try importResult.get()
    }

    func importInboxHandoffByToken(retrieveToken: String, name: String?) async throws -> SecretMetadata {
        throw APIClientError.invalidHandoffID
    }

    func waitUntilImportStarted() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            if importGate != nil {
                continuation.resume()
            } else {
                importStartWaiter = continuation
            }
        }
    }

    func releaseImport() {
        importGate?.resume()
        importGate = nil
    }
}
