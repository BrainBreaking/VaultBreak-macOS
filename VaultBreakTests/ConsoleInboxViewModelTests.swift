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

    func testLoadingAndImportingFlagsSetThenClear() async {
        let client = GatedInboxClient()
        client.listResult = .success([sampleInboxHandoff()])
        let viewModel = ConsoleInboxViewModel(clientFactory: { client })

        let load = Task { await viewModel.loadInbox() }
        await client.waitUntilListStarted()
        XCTAssertTrue(viewModel.isLoading)
        client.releaseList()
        await load.value
        XCTAssertFalse(viewModel.isLoading)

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
        let importing = Task { _ = await viewModel.importHandoff(id: "ho-in-1") }
        await client.waitUntilImportStarted()
        XCTAssertEqual(viewModel.isImportingID, "ho-in-1")
        client.releaseImport()
        _ = await importing.value
        XCTAssertNil(viewModel.isImportingID)
        XCTAssertFalse(viewModel.isLoading)
    }

    func testImportSetsAndClearsFlagAndIgnoresDoubleSubmit() async {
        let client = GatedInboxClient()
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
        let viewModel = ConsoleInboxViewModel(clientFactory: { client })
        let first = Task { await viewModel.importHandoff(id: "ho-in-1") }
        await client.waitUntilImportStarted()
        XCTAssertEqual(viewModel.isImportingID, "ho-in-1")

        let ignored = await viewModel.importHandoff(id: "ho-in-2")
        XCTAssertFalse(ignored)
        XCTAssertEqual(client.importCallCount, 1)

        client.releaseImport()
        await client.waitUntilListStarted()
        client.releaseList()
        let ok = await first.value
        XCTAssertTrue(ok)
        XCTAssertNil(viewModel.isImportingID)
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

@MainActor
private final class GatedInboxClient: InboxAPIClient, @unchecked Sendable {
    var listResult: Result<[InboxHandoff], Error> = .success([])
    var importResult: Result<SecretMetadata, Error> = .failure(APIClientError.invalidHandoffID)
    private(set) var importCallCount = 0
    private var listGate: CheckedContinuation<Void, Never>?
    private var importGate: CheckedContinuation<Void, Never>?
    private var listStartWaiter: CheckedContinuation<Void, Never>?
    private var importStartWaiter: CheckedContinuation<Void, Never>?

    private var listSuspensionsRemaining = 1
    private var importSuspensionsRemaining = 1

    func listInboxHandoffs() async throws -> [InboxHandoff] {
        if listSuspensionsRemaining > 0 {
            listSuspensionsRemaining -= 1
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                listGate = continuation
                listStartWaiter?.resume()
                listStartWaiter = nil
            }
        }
        return try listResult.get()
    }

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

    func waitUntilListStarted() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            if listGate != nil {
                continuation.resume()
            } else {
                listStartWaiter = continuation
            }
        }
    }

    func releaseList() {
        listGate?.resume()
        listGate = nil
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
