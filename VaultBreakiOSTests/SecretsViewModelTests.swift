import XCTest
@testable import VaultBreakiOS

private func sampleHandoff(
    id: String = "ho-1",
    title: String = "Share DB creds"
) -> Handoff {
    let date = ISO8601DateFormatter().date(from: "2026-03-01T12:00:00Z")!
    return Handoff(
        id: id,
        title: title,
        message: nil,
        status: "pending",
        expiresAt: date,
        oneTime: true,
        secretCount: 1,
        secretId: "sec-1",
        createdAt: date,
        viewedAt: nil,
        appliedAt: nil
    )
}

@MainActor
private final class UnusedSecretsClient: SecretsAPIClient, @unchecked Sendable {
    func listSecrets() async throws -> [SecretMetadata] {
        throw APIClientError.unauthorized
    }

    func getSecret(id: String) async throws -> SecretWithValue {
        throw APIClientError.unauthorized
    }

    func createSecret(name: String, value: String) async throws -> SecretMetadata {
        throw APIClientError.unauthorized
    }

    func updateSecret(id: String, value: String) async throws -> SecretMetadata {
        throw APIClientError.unauthorized
    }

    func deleteSecret(id: String) async throws {
        throw APIClientError.unauthorized
    }
}

@MainActor
private final class MockHandoffsAPIClient: HandoffsAPIClient, @unchecked Sendable {
    var createResult: Result<CreateHandoffResult, Error> = .failure(APIClientError.invalidHandoffID)
    private(set) var createCallCount = 0
    private(set) var lastCreateSource: HandoffCreateSource?
    private(set) var lastCreateSecretID: String?
    private(set) var lastCreateBlankSecret: String?
    private(set) var lastCreateMessage: String?
    private(set) var lastCreateEntries: [[String: String]]?
    private(set) var lastCreateAttachment: HandoffAttachment?

    func listHandoffs() async throws -> [Handoff] {
        []
    }

    func revokeHandoff(id: String) async throws -> Handoff {
        throw APIClientError.invalidHandoffID
    }

    func createHandoff(
        title: String,
        source: HandoffCreateSource,
        secretID: String?,
        secret: String?,
        entries: [[String: String]]?,
        expiresAt: Date?,
        oneTime: Bool,
        recipientEmail: String?,
        message: String?,
        attachment: HandoffAttachment?
    ) async throws -> CreateHandoffResult {
        createCallCount += 1
        lastCreateSource = source
        lastCreateSecretID = secretID
        lastCreateBlankSecret = secret
        lastCreateMessage = message
        lastCreateEntries = entries
        lastCreateAttachment = attachment
        return try createResult.get()
    }
}

@MainActor
final class SecretsViewModelTests: XCTestCase {
    func testCreateHandoffBlankKeepsUntrimmedSecret() async {
        let client = preparedClient()
        let viewModel = makeViewModel(client: client)

        let ok = await viewModel.createHandoff(
            title: "Ephemeral",
            source: .blank,
            secretID: "sec-ignored",
            blankSecret: "  sensitive-value  ",
            recipientEmail: nil,
            oneTime: true,
            message: "note"
        )

        XCTAssertTrue(ok)
        XCTAssertEqual(client.lastCreateSource, .blank)
        XCTAssertNil(client.lastCreateSecretID)
        XCTAssertEqual(client.lastCreateBlankSecret, "  sensitive-value  ")
        XCTAssertEqual(client.lastCreateMessage, "note")
        XCTAssertNotNil(viewModel.lastHandoffURL)
    }

    func testCreateHandoffBlankMapNormalizesEntries() async {
        let client = preparedClient()
        let viewModel = makeViewModel(client: client)

        let ok = await viewModel.createHandoff(
            title: "Map",
            source: .blank,
            secretID: nil,
            blankSecret: "ignored",
            recipientEmail: "",
            oneTime: true,
            entries: [
                ["key": "  user  ", "value": "ada"],
                ["key": "empty", "value": "   "],
                ["key": "token", "value": "  secret  "],
            ]
        )

        XCTAssertTrue(ok)
        XCTAssertNil(client.lastCreateBlankSecret)
        XCTAssertEqual(
            client.lastCreateEntries,
            [
                ["key": "user", "value": "ada"],
                ["key": "token", "value": "  secret  "],
            ]
        )
    }

    func testCreateHandoffBlankAttachmentOnly() async {
        let client = preparedClient()
        let file = HandoffAttachment(name: "note.txt", mime: "text/plain", dataBase64: "aGk=", size: 2)
        let viewModel = makeViewModel(client: client)

        let ok = await viewModel.createHandoff(
            title: "File",
            source: .blank,
            secretID: nil,
            blankSecret: "   ",
            recipientEmail: nil,
            oneTime: true,
            attachment: file
        )

        XCTAssertTrue(ok)
        XCTAssertNil(client.lastCreateBlankSecret)
        XCTAssertEqual(client.lastCreateAttachment, file)
    }

    func testCreateHandoffSecretDropsInlinePayload() async {
        let client = preparedClient()
        let viewModel = makeViewModel(client: client)

        let ok = await viewModel.createHandoff(
            title: "Stored",
            source: .secret,
            secretID: "sec-1",
            blankSecret: "nope",
            recipientEmail: "",
            oneTime: true,
            message: "note",
            entries: [["key": "user", "value": "ada"]],
            attachment: HandoffAttachment(name: "note.txt", mime: "text/plain", dataBase64: "aGk=", size: 2)
        )

        XCTAssertTrue(ok)
        XCTAssertEqual(client.lastCreateSource, .secret)
        XCTAssertEqual(client.lastCreateSecretID, "sec-1")
        XCTAssertEqual(client.lastCreateMessage, "note")
        XCTAssertNil(client.lastCreateBlankSecret)
        XCTAssertNil(client.lastCreateEntries)
        XCTAssertNil(client.lastCreateAttachment)
    }

    func testCreateHandoffRejectsOversizedSecretBeforeRequest() async {
        let client = preparedClient()
        let viewModel = makeViewModel(client: client)

        let ok = await viewModel.createHandoff(
            title: "Too long",
            source: .blank,
            secretID: nil,
            blankSecret: String(repeating: "a", count: 8193),
            recipientEmail: nil,
            oneTime: true
        )

        XCTAssertFalse(ok)
        XCTAssertEqual(viewModel.handoffError, "Each value must be 8192 characters or fewer.")
        XCTAssertEqual(client.createCallCount, 0)
    }

    func testCreateHandoffBlankWhitespaceStillRequiresAValue() async {
        let client = preparedClient()
        let viewModel = makeViewModel(client: client)

        let ok = await viewModel.createHandoff(
            title: "Empty",
            source: .blank,
            secretID: nil,
            blankSecret: "   ",
            recipientEmail: nil,
            oneTime: true
        )

        XCTAssertFalse(ok)
        XCTAssertEqual(viewModel.handoffError, "Enter a secret value.")
        XCTAssertEqual(client.createCallCount, 0)
    }

    func testLoadSetsIsLoadingAndClearsOnFailure() async {
        let secrets = GatedSecretsClient()
        secrets.listError = APIClientError.decodingFailed
        let viewModel = SecretsViewModel(
            secretsFactory: { secrets },
            handoffsFactory: { MockHandoffsAPIClient() }
        )
        let task = Task { await viewModel.load() }
        await secrets.waitUntilListStarted()
        XCTAssertTrue(viewModel.isLoading)
        secrets.releaseList()
        await task.value
        XCTAssertFalse(viewModel.isLoading)
        XCTAssertEqual(viewModel.loadError, "Could not load secrets")
    }

    func testCopySetsCopyingIDAndClearsOnFailure() async {
        let secrets = GatedSecretsClient()
        secrets.getError = APIClientError.decodingFailed
        let viewModel = SecretsViewModel(
            secretsFactory: { secrets },
            handoffsFactory: { MockHandoffsAPIClient() }
        )
        let task = Task { await viewModel.copySecret(id: "secret-1") }
        await secrets.waitUntilGetStarted()
        XCTAssertEqual(viewModel.copyingSecretID, "secret-1")
        await viewModel.copySecret(id: "secret-1")
        XCTAssertEqual(secrets.getCount, 1)
        secrets.releaseGet()
        await task.value
        XCTAssertNil(viewModel.copyingSecretID)
        XCTAssertEqual(viewModel.actionError, "Copy failed")
    }

    func testCreateHandoffSetsBusyFlagAndClearsOnFailure() async {
        let handoffs = GatedHandoffCreateClient()
        let viewModel = SecretsViewModel(
            secretsFactory: { UnusedSecretsClient() },
            handoffsFactory: { handoffs }
        )
        let task = Task {
            await viewModel.createHandoff(
                title: "Share",
                source: .secret,
                secretID: "sec-1",
                blankSecret: "",
                recipientEmail: nil,
                oneTime: true
            )
        }
        await handoffs.waitUntilStarted()
        XCTAssertTrue(viewModel.isCreatingHandoff)
        handoffs.release(error: APIClientError.invalidHandoffID)
        let ok = await task.value
        XCTAssertFalse(ok)
        XCTAssertFalse(viewModel.isCreatingHandoff)
        XCTAssertEqual(viewModel.handoffError, "Couldn’t create the handoff.")
    }

    private func preparedClient() -> MockHandoffsAPIClient {
        let client = MockHandoffsAPIClient()
        client.createResult = .success(
            CreateHandoffResult(
                handoff: sampleHandoff(),
                retrieveToken: "tok",
                retrieveURL: URL(string: "https://vault.example.com/h/tok")!
            )
        )
        return client
    }

    private func makeViewModel(client: MockHandoffsAPIClient) -> SecretsViewModel {
        SecretsViewModel(
            secretsFactory: { UnusedSecretsClient() },
            handoffsFactory: { client }
        )
    }
}

@MainActor
private final class GatedSecretsClient: SecretsAPIClient, @unchecked Sendable {
    var listError: Error?
    var getError: Error?
    private(set) var getCount = 0
    private var listGate: CheckedContinuation<Void, Never>?
    private var getGate: CheckedContinuation<Void, Never>?
    private var listStartWaiter: CheckedContinuation<Void, Never>?
    private var getStartWaiter: CheckedContinuation<Void, Never>?

    func listSecrets() async throws -> [SecretMetadata] {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            listGate = continuation
            listStartWaiter?.resume()
            listStartWaiter = nil
        }
        if let listError { throw listError }
        return []
    }

    func getSecret(id: String) async throws -> SecretWithValue {
        getCount += 1
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            getGate = continuation
            getStartWaiter?.resume()
            getStartWaiter = nil
        }
        if let getError { throw getError }
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let metadata = SecretMetadata(id: id, name: "Key", labels: nil, createdAt: date, updatedAt: date)
        return SecretWithValue(metadata: metadata, value: "value")
    }

    func createSecret(name: String, value: String) async throws -> SecretMetadata {
        throw APIClientError.unauthorized
    }

    func updateSecret(id: String, value: String) async throws -> SecretMetadata {
        throw APIClientError.unauthorized
    }

    func deleteSecret(id: String) async throws {
        throw APIClientError.unauthorized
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

    func waitUntilGetStarted() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            if getGate != nil {
                continuation.resume()
            } else {
                getStartWaiter = continuation
            }
        }
    }

    func releaseGet() {
        getGate?.resume()
        getGate = nil
    }
}

@MainActor
private final class GatedHandoffCreateClient: HandoffsAPIClient, @unchecked Sendable {
    private var gate: CheckedContinuation<Error?, Never>?
    private var startWaiter: CheckedContinuation<Void, Never>?

    func listHandoffs() async throws -> [Handoff] { [] }

    func revokeHandoff(id: String) async throws -> Handoff {
        throw APIClientError.invalidHandoffID
    }

    func createHandoff(
        title: String,
        source: HandoffCreateSource,
        secretID: String?,
        secret: String?,
        entries: [[String: String]]?,
        expiresAt: Date?,
        oneTime: Bool,
        recipientEmail: String?,
        message: String?,
        attachment: HandoffAttachment?
    ) async throws -> CreateHandoffResult {
        let error = await withCheckedContinuation { (continuation: CheckedContinuation<Error?, Never>) in
            gate = continuation
            startWaiter?.resume()
            startWaiter = nil
        }
        if let error { throw error }
        throw APIClientError.invalidHandoffID
    }

    func waitUntilStarted() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            if gate != nil {
                continuation.resume()
            } else {
                startWaiter = continuation
            }
        }
    }

    func release(error: Error?) {
        gate?.resume(returning: error)
        gate = nil
    }
}
