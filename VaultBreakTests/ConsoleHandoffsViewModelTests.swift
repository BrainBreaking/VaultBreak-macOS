import XCTest
@testable import VaultBreak

private func sampleHandoff(
    id: String = "ho-1",
    title: String = "Share DB creds",
    status: String = HandoffAttention.pendingStatus
) -> Handoff {
    let date = ISO8601DateFormatter().date(from: "2026-03-01T12:00:00Z")!
    return Handoff(
        id: id,
        title: title,
        message: nil,
        status: status,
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
private final class CreateMockHandoffsClient: HandoffsAPIClient, @unchecked Sendable {
    var listResult: Result<[Handoff], Error> = .success([])
    var createResult: Result<CreateHandoffResult, Error> = .failure(APIClientError.invalidHandoffID)
    private(set) var createCallCount = 0
    private(set) var lastCreateTitle: String?
    private(set) var lastCreateSource: HandoffCreateSource?
    private(set) var lastCreateSecretID: String?
    private(set) var lastCreateBlankSecretProvided = false
    private(set) var lastCreateBlankSecret: String?
    private(set) var lastCreateRecipientEmail: String?
    private(set) var lastCreateMessage: String?
    private(set) var lastCreateEntries: [[String: String]]?
    private(set) var lastCreateAttachment: HandoffAttachment?

    func listHandoffs() async throws -> [Handoff] {
        try listResult.get()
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
        lastCreateTitle = title
        lastCreateSource = source
        lastCreateSecretID = secretID
        lastCreateBlankSecretProvided = source == .blank && secret != nil && !(secret?.isEmpty ?? true)
        lastCreateBlankSecret = secret
        lastCreateRecipientEmail = recipientEmail
        lastCreateMessage = message
        lastCreateEntries = entries
        lastCreateAttachment = attachment
        return try createResult.get()
    }
}

@MainActor
final class ConsoleHandoffsViewModelTests: XCTestCase {
    func testCreateHandoffSuccessSetsRetrieveURLAndRefreshesList() async {
        let client = CreateMockHandoffsClient()
        let created = sampleHandoff(id: "ho-new", title: "Prod share")
        let retrieveURL = URL(string: "https://vault.example.com/h/token-abc")!
        client.createResult = .success(
            CreateHandoffResult(
                handoff: created,
                retrieveToken: "token-abc",
                retrieveURL: retrieveURL
            )
        )
        client.listResult = .success([created])

        let viewModel = ConsoleHandoffsViewModel(clientFactory: { client })
        let ok = await viewModel.createHandoff(
            title: "Prod share",
            mode: .secret,
            secretID: "sec-1",
            blankSecret: "",
            expiresAt: nil,
            oneTime: true,
            recipientEmail: ""
        )

        XCTAssertTrue(ok)
        XCTAssertEqual(viewModel.lastCreatedRetrieveURL, retrieveURL)
        XCTAssertEqual(viewModel.handoffs.count, 1)
        XCTAssertEqual(viewModel.handoffs[0].id, "ho-new")
        XCTAssertEqual(client.createCallCount, 1)
        XCTAssertNil(viewModel.createError)
    }

    func testCreateHandoffEmptyTitleDoesNotCallAPI() async {
        let client = CreateMockHandoffsClient()
        let viewModel = ConsoleHandoffsViewModel(clientFactory: { client })

        let ok = await viewModel.createHandoff(
            title: "   ",
            mode: .secret,
            secretID: "sec-1",
            blankSecret: "",
            expiresAt: nil,
            oneTime: true,
            recipientEmail: ""
        )

        XCTAssertFalse(ok)
        XCTAssertEqual(viewModel.createError, "Title is required.")
        XCTAssertEqual(client.createCallCount, 0)
        XCTAssertNil(viewModel.lastCreatedRetrieveURL)
    }

    func testCreateHandoffMissingClientSetsError() async {
        let viewModel = ConsoleHandoffsViewModel(clientFactory: { nil })

        let ok = await viewModel.createHandoff(
            title: "Share",
            mode: .secret,
            secretID: "sec-1",
            blankSecret: "",
            expiresAt: nil,
            oneTime: true,
            recipientEmail: ""
        )

        XCTAssertFalse(ok)
        XCTAssertEqual(viewModel.createError, "Sign in to create a handoff.")
        XCTAssertNil(viewModel.lastCreatedRetrieveURL)
    }

    func testAcknowledgeCreatedHandoffClearsURL() async {
        let client = CreateMockHandoffsClient()
        let retrieveURL = URL(string: "https://vault.example.com/h/tok")!
        client.createResult = .success(
            CreateHandoffResult(
                handoff: sampleHandoff(),
                retrieveToken: "tok",
                retrieveURL: retrieveURL
            )
        )
        client.listResult = .success([sampleHandoff()])

        let viewModel = ConsoleHandoffsViewModel(clientFactory: { client })
        _ = await viewModel.createHandoff(
            title: "Share",
            mode: .secret,
            secretID: "sec-1",
            blankSecret: "",
            expiresAt: nil,
            oneTime: true,
            recipientEmail: ""
        )
        XCTAssertEqual(viewModel.lastCreatedRetrieveURL, retrieveURL)

        viewModel.acknowledgeCreatedHandoff()
        XCTAssertNil(viewModel.lastCreatedRetrieveURL)
        XCTAssertNil(viewModel.lastCreatedEmailNote)
        XCTAssertNil(viewModel.createError)
    }

    func testCreateHandoffWithRecipientEmailSetsEmailedNote() async {
        let client = CreateMockHandoffsClient()
        let retrieveURL = URL(string: "https://vault.example.com/h/tok")!
        client.createResult = .success(
            CreateHandoffResult(
                handoff: sampleHandoff(),
                retrieveToken: "tok",
                retrieveURL: retrieveURL,
                delivery: "link",
                emailSent: true
            )
        )
        client.listResult = .success([sampleHandoff()])

        let viewModel = ConsoleHandoffsViewModel(clientFactory: { client })
        let ok = await viewModel.createHandoff(
            title: "Share",
            mode: .secret,
            secretID: "sec-1",
            blankSecret: "",
            expiresAt: nil,
            oneTime: true,
            recipientEmail: "partner@example.com"
        )

        XCTAssertTrue(ok)
        XCTAssertEqual(client.lastCreateRecipientEmail, "partner@example.com")
        XCTAssertEqual(viewModel.lastCreatedEmailNote, "Link emailed to partner@example.com.")
        XCTAssertEqual(viewModel.lastCreatedDeliveryBadge, "Link / email")
    }

    func testCreateHandoffAppDeliverySetsBadge() async {
        let client = CreateMockHandoffsClient()
        client.createResult = .success(
            CreateHandoffResult(
                handoff: sampleHandoff(),
                retrieveToken: "tok",
                retrieveURL: URL(string: "https://vault.example.com/h/tok")!,
                delivery: "app",
                recipientMatched: true,
                emailSent: false,
                emailReason: "app delivery"
            )
        )
        client.listResult = .success([sampleHandoff()])

        let viewModel = ConsoleHandoffsViewModel(clientFactory: { client })
        let ok = await viewModel.createHandoff(
            title: "Share",
            mode: .secret,
            secretID: "sec-1",
            blankSecret: "",
            expiresAt: nil,
            oneTime: true,
            recipientEmail: "member@example.com"
        )

        XCTAssertTrue(ok)
        XCTAssertEqual(viewModel.lastCreatedDeliveryBadge, "Delivered in app")
    }

    func testCreateHandoffInvalidEmailDoesNotCallAPI() async {
        let client = CreateMockHandoffsClient()
        let viewModel = ConsoleHandoffsViewModel(clientFactory: { client })

        let ok = await viewModel.createHandoff(
            title: "Share",
            mode: .secret,
            secretID: "sec-1",
            blankSecret: "",
            expiresAt: nil,
            oneTime: true,
            recipientEmail: "not-an-email"
        )

        XCTAssertFalse(ok)
        XCTAssertEqual(viewModel.createError, "Enter a valid email address.")
        XCTAssertEqual(client.createCallCount, 0)
    }

    func testCreateHandoffEmailNotSentSetsFailureNote() async {
        let client = CreateMockHandoffsClient()
        let retrieveURL = URL(string: "https://vault.example.com/h/tok")!
        client.createResult = .success(
            CreateHandoffResult(
                handoff: sampleHandoff(),
                retrieveToken: "tok",
                retrieveURL: retrieveURL,
                emailSent: false,
                emailReason: "provider off"
            )
        )
        client.listResult = .success([sampleHandoff()])

        let viewModel = ConsoleHandoffsViewModel(clientFactory: { client })
        let ok = await viewModel.createHandoff(
            title: "Share",
            mode: .secret,
            secretID: "sec-1",
            blankSecret: "",
            expiresAt: nil,
            oneTime: true,
            recipientEmail: "partner@example.com"
        )

        XCTAssertTrue(ok)
        XCTAssertEqual(
            viewModel.lastCreatedEmailNote,
            "Couldn’t email partner@example.com: provider off"
        )
    }

    func testCreateHandoffBlankModeUsesBlankSourceWithoutStoredSecretID() async {
        let client = CreateMockHandoffsClient()
        client.createResult = .success(
            CreateHandoffResult(
                handoff: sampleHandoff(),
                retrieveToken: "tok",
                retrieveURL: URL(string: "https://vault.example.com/h/tok")!
            )
        )
        client.listResult = .success([sampleHandoff()])

        let viewModel = ConsoleHandoffsViewModel(clientFactory: { client })
        let ok = await viewModel.createHandoff(
            title: "Ephemeral",
            mode: .blank,
            secretID: "",
            blankSecret: "  sensitive-value  ",
            expiresAt: nil,
            oneTime: true,
            recipientEmail: ""
        )

        XCTAssertTrue(ok)
        XCTAssertEqual(client.lastCreateSource, .blank)
        XCTAssertNil(client.lastCreateSecretID)
        XCTAssertTrue(client.lastCreateBlankSecretProvided)
        XCTAssertEqual(client.lastCreateBlankSecret, "  sensitive-value  ")
    }

    func testCreateHandoffBlankMapNormalizesEntries() async {
        let client = preparedCreateClient()
        let viewModel = ConsoleHandoffsViewModel(clientFactory: { client })
        let ok = await viewModel.createHandoff(
            title: "Map",
            mode: .blank,
            secretID: "",
            blankSecret: "ignored",
            expiresAt: nil,
            oneTime: true,
            recipientEmail: "",
            entries: [
                ["key": "  user  ", "value": "ada"],
                ["key": "empty", "value": "   "],
                ["key": "token", "value": "  secret  "],
            ]
        )

        XCTAssertTrue(ok)
        XCTAssertNil(client.lastCreateBlankSecret)
        XCTAssertFalse(client.lastCreateBlankSecretProvided)
        XCTAssertEqual(
            client.lastCreateEntries,
            [
                ["key": "user", "value": "ada"],
                ["key": "token", "value": "  secret  "],
            ]
        )
    }

    func testCreateHandoffBlankAttachmentOnly() async {
        let client = preparedCreateClient()
        let file = HandoffAttachment(name: "note.txt", mime: "text/plain", dataBase64: "aGk=", size: 2)
        let viewModel = ConsoleHandoffsViewModel(clientFactory: { client })
        let ok = await viewModel.createHandoff(
            title: "File",
            mode: .blank,
            secretID: "",
            blankSecret: "   ",
            expiresAt: nil,
            oneTime: true,
            recipientEmail: "",
            attachment: file
        )

        XCTAssertTrue(ok)
        XCTAssertNil(client.lastCreateBlankSecret)
        XCTAssertFalse(client.lastCreateBlankSecretProvided)
        XCTAssertEqual(client.lastCreateAttachment, file)
    }

    func testCreateHandoffSecretDropsInlinePayload() async {
        let client = preparedCreateClient()
        let viewModel = ConsoleHandoffsViewModel(clientFactory: { client })
        let ok = await viewModel.createHandoff(
            title: "Stored",
            mode: .secret,
            secretID: "sec-1",
            blankSecret: "nope",
            expiresAt: nil,
            oneTime: true,
            recipientEmail: "",
            message: "note",
            entries: [["key": "user", "value": "ada"]],
            attachment: HandoffAttachment(name: "note.txt", mime: "text/plain", dataBase64: "aGk=", size: 2)
        )

        XCTAssertTrue(ok)
        XCTAssertEqual(client.lastCreateSource, .secret)
        XCTAssertEqual(client.lastCreateMessage, "note")
        XCTAssertNil(client.lastCreateEntries)
        XCTAssertNil(client.lastCreateAttachment)
    }

    func testCreateHandoffRejectsOversizedSecretBeforeRequest() async {
        let client = preparedCreateClient()
        let viewModel = ConsoleHandoffsViewModel(clientFactory: { client })
        let ok = await viewModel.createHandoff(
            title: "Too long",
            mode: .blank,
            secretID: "",
            blankSecret: String(repeating: "a", count: 8193),
            expiresAt: nil,
            oneTime: true,
            recipientEmail: ""
        )

        XCTAssertFalse(ok)
        XCTAssertEqual(viewModel.createError, "Each value must be 8192 characters or fewer.")
        XCTAssertEqual(client.createCallCount, 0)
    }

    func testCreateHandoffBlankWhitespaceStillRequiresAValue() async {
        let client = preparedCreateClient()
        let viewModel = ConsoleHandoffsViewModel(clientFactory: { client })
        let ok = await viewModel.createHandoff(
            title: "Empty",
            mode: .blank,
            secretID: "",
            blankSecret: "   ",
            expiresAt: nil,
            oneTime: true,
            recipientEmail: ""
        )

        XCTAssertFalse(ok)
        XCTAssertEqual(viewModel.createError, "Enter a secret value.")
        XCTAssertEqual(client.createCallCount, 0)
    }

    func testRevokeSetsRevokingIDAndClearsOnSuccess() async {
        let client = GatedRevokeHandoffsClient()
        let viewModel = ConsoleHandoffsViewModel(clientFactory: { client })
        let task = Task { await viewModel.revokeHandoff(id: "ho-1") }
        await client.waitUntilStarted("ho-1")

        XCTAssertTrue(viewModel.revokingIDs.contains("ho-1"))
        await viewModel.revokeHandoff(id: "ho-1")
        XCTAssertEqual(client.revokeCallCount, 1)

        client.release("ho-1")
        await task.value
        XCTAssertFalse(viewModel.revokingIDs.contains("ho-1"))
        XCTAssertNil(viewModel.actionError)
    }

    func testOtherHandoffCanRevokeWhileOneIsInFlight() async {
        let client = GatedRevokeHandoffsClient()
        let viewModel = ConsoleHandoffsViewModel(clientFactory: { client })
        let first = Task { await viewModel.revokeHandoff(id: "ho-1") }
        await client.waitUntilStarted("ho-1")
        let second = Task { await viewModel.revokeHandoff(id: "ho-2") }
        await client.waitUntilStarted("ho-2")

        XCTAssertEqual(viewModel.revokingIDs, ["ho-1", "ho-2"])
        XCTAssertEqual(client.revokeCallCount, 2)

        client.release("ho-1")
        client.release("ho-2")
        await first.value
        await second.value
        XCTAssertTrue(viewModel.revokingIDs.isEmpty)
    }

    func testRevokeFailureClearsFlagAndKeepsRevokeFailed() async {
        let client = GatedRevokeHandoffsClient()
        client.revokeError = APIClientError.invalidHandoffID
        let viewModel = ConsoleHandoffsViewModel(clientFactory: { client })
        let task = Task { await viewModel.revokeHandoff(id: "ho-1") }
        await client.waitUntilStarted("ho-1")
        XCTAssertTrue(viewModel.revokingIDs.contains("ho-1"))

        client.release("ho-1")
        await task.value
        XCTAssertTrue(viewModel.revokingIDs.isEmpty)
        XCTAssertEqual(viewModel.actionError, "Revoke failed")
    }

    private func preparedCreateClient() -> CreateMockHandoffsClient {
        let client = CreateMockHandoffsClient()
        client.createResult = .success(
            CreateHandoffResult(
                handoff: sampleHandoff(),
                retrieveToken: "tok",
                retrieveURL: URL(string: "https://vault.example.com/h/tok")!
            )
        )
        client.listResult = .success([sampleHandoff()])
        return client
    }
}

@MainActor
private final class GatedRevokeHandoffsClient: HandoffsAPIClient, @unchecked Sendable {
    private(set) var revokeCallCount = 0
    var revokeError: Error?
    private var gates: [String: CheckedContinuation<Void, Never>] = [:]
    private var startWaiters: [String: CheckedContinuation<Void, Never>] = [:]

    func listHandoffs() async throws -> [Handoff] { [] }

    func revokeHandoff(id: String) async throws -> Handoff {
        revokeCallCount += 1
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            gates[id] = continuation
            startWaiters.removeValue(forKey: id)?.resume()
        }
        if let revokeError { throw revokeError }
        return sampleHandoff(id: id, status: "revoked")
    }

    func waitUntilStarted(_ id: String) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            if gates[id] != nil {
                continuation.resume()
            } else {
                startWaiters[id] = continuation
            }
        }
    }

    func release(_ id: String) {
        gates.removeValue(forKey: id)?.resume()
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
        throw APIClientError.invalidHandoffID
    }
}
