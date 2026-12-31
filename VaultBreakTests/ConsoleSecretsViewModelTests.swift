import XCTest
@testable import VaultBreak

private struct ConsoleMockSecretsAPIClient: SecretsAPIClient {
    var listResult: Result<[SecretMetadata], Error> = .success([])
    var getResult: Result<SecretWithValue, Error> = .failure(APIClientError.decodingFailed)

    func listSecrets() async throws -> [SecretMetadata] {
        try listResult.get()
    }

    func getSecret(id: String) async throws -> SecretWithValue {
        try getResult.get()
    }

    func createSecret(name: String, value: String) async throws -> SecretMetadata {
        SecretMetadata(
            id: UUID().uuidString,
            name: name,
            labels: nil,
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            updatedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
    }

    func updateSecret(id: String, value: String) async throws -> SecretMetadata {
        SecretMetadata(
            id: id,
            name: "updated",
            labels: nil,
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            updatedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
    }

    func deleteSecret(id: String) async throws {}
}

private final class ConsoleMockPasteboard: PasteboardProviding {
    var string: String?

    func setString(_ value: String) { string = value }
    func clearString() { string = nil }
    func currentString() -> String? { string }
}

private final class ConsoleMockClipboardScheduler: ClipboardClearScheduling {
    func schedule(after delay: TimeInterval, block: @escaping () -> Void) {}
    func cancelScheduled() {}
}

@MainActor
final class ConsoleSecretsViewModelTests: XCTestCase {
    private let sampleDate = Date(timeIntervalSince1970: 1_700_000_000)

    private func metadata(name: String, id: String = UUID().uuidString) -> SecretMetadata {
        SecretMetadata(id: id, name: name, labels: nil, createdAt: sampleDate, updatedAt: sampleDate)
    }

    private func makeVM(
        client: ConsoleMockSecretsAPIClient?,
        clipboard: ClipboardClearService? = nil
    ) -> ConsoleSecretsViewModel {
        let clip = clipboard
            ?? ClipboardClearService(pasteboard: ConsoleMockPasteboard(), scheduler: ConsoleMockClipboardScheduler())
        return ConsoleSecretsViewModel(
            clientFactory: { client },
            clipboard: clip
        )
    }

    func testEmptySearchReturnsAllSecrets() async {
        let a = metadata(name: "Alpha", id: "a")
        let b = metadata(name: "Beta", id: "b")
        let client = ConsoleMockSecretsAPIClient(listResult: .success([a, b]))
        let vm = makeVM(client: client)
        await vm.loadSecrets()

        vm.searchText = ""
        XCTAssertEqual(vm.filteredSecrets.map(\.id), ["a", "b"])

        vm.searchText = "   "
        XCTAssertEqual(vm.filteredSecrets.map(\.id), ["a", "b"])
    }

    func testSearchFiltersCaseInsensitive() async {
        let a = metadata(name: "Production-DB", id: "a")
        let b = metadata(name: "Staging", id: "b")
        let client = ConsoleMockSecretsAPIClient(listResult: .success([a, b]))
        let vm = makeVM(client: client)
        await vm.loadSecrets()

        vm.searchText = "prod"
        XCTAssertEqual(vm.filteredSecrets.map(\.id), ["a"])

        vm.searchText = "STAGING"
        XCTAssertEqual(vm.filteredSecrets.map(\.id), ["b"])
    }

    func testCopyFailureShowsGenericErrorWithoutPlaintext() async {
        let meta = metadata(name: "Key", id: "secret-1")
        let leakedValue = "super-secret-plaintext-xyzzy"
        let client = ConsoleMockSecretsAPIClient(
            listResult: .success([meta]),
            getResult: .failure(NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "Reveal failed: \(leakedValue)"]))
        )
        let vm = makeVM(client: client)

        await vm.copySecret(id: "secret-1")

        XCTAssertEqual(vm.copyError, "Copy failed")
        XCTAssertFalse(vm.copyError?.contains(leakedValue) ?? true)
        XCTAssertNil(vm.copiedSecretID)
    }

    func testCopySecretWhenNotSignedIn() async {
        let vm = makeVM(client: nil)
        await vm.copySecret(id: "any")
        XCTAssertEqual(vm.copyError, "Not signed in")
        XCTAssertNil(vm.copyingSecretID)
    }

    func testCopySetsCopyingIDAndClearsOnSuccess() async {
        let meta = metadata(name: "Key", id: "secret-1")
        let client = GatedConsoleSecretsClient(value: SecretWithValue(metadata: meta, value: "hunter2"))
        let vm = ConsoleSecretsViewModel(
            clientFactory: { client },
            clipboard: ClipboardClearService(pasteboard: ConsoleMockPasteboard(), scheduler: ConsoleMockClipboardScheduler())
        )
        let task = Task { await vm.copySecret(id: "secret-1") }
        await client.waitUntilStarted()
        XCTAssertEqual(vm.copyingSecretID, "secret-1")
        await vm.copySecret(id: "secret-1")
        XCTAssertEqual(client.getCount, 1)
        client.release()
        await task.value
        XCTAssertNil(vm.copyingSecretID)
        XCTAssertEqual(vm.copiedSecretID, "secret-1")
    }

    func testCopyFailureClearsCopyingID() async {
        let client = GatedConsoleSecretsClient(error: APIClientError.decodingFailed)
        let vm = ConsoleSecretsViewModel(
            clientFactory: { client },
            clipboard: ClipboardClearService(pasteboard: ConsoleMockPasteboard(), scheduler: ConsoleMockClipboardScheduler())
        )
        let task = Task { await vm.copySecret(id: "secret-1") }
        await client.waitUntilStarted()
        XCTAssertEqual(vm.copyingSecretID, "secret-1")
        client.release()
        await task.value
        XCTAssertNil(vm.copyingSecretID)
        XCTAssertEqual(vm.copyError, "Copy failed")
        XCTAssertNil(vm.copiedSecretID)
    }
}

@MainActor
private final class GatedConsoleSecretsClient: SecretsAPIClient, @unchecked Sendable {
    var value: SecretWithValue?
    var error: Error?
    private(set) var getCount = 0
    private var gate: CheckedContinuation<Void, Never>?
    private var startWaiter: CheckedContinuation<Void, Never>?

    init(value: SecretWithValue? = nil, error: Error? = nil) {
        self.value = value
        self.error = error
    }

    func listSecrets() async throws -> [SecretMetadata] { [] }

    func getSecret(id: String) async throws -> SecretWithValue {
        getCount += 1
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            gate = continuation
            startWaiter?.resume()
            startWaiter = nil
        }
        if let error { throw error }
        return value!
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

    func release() {
        gate?.resume()
        gate = nil
    }

    func createSecret(name: String, value: String) async throws -> SecretMetadata {
        throw APIClientError.decodingFailed
    }

    func updateSecret(id: String, value: String) async throws -> SecretMetadata {
        throw APIClientError.decodingFailed
    }

    func deleteSecret(id: String) async throws {}
}