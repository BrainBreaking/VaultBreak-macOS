import XCTest
@testable import VaultBreak

private struct MockSecretsAPIClient: SecretsAPIClient {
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

private final class MockPasteboard: PasteboardProviding {
    var string: String?

    func setString(_ value: String) { string = value }
    func clearString() { string = nil }
    func currentString() -> String? { string }
}

private final class MockClipboardScheduler: ClipboardClearScheduling {
    func schedule(after delay: TimeInterval, block: @escaping () -> Void) {}
    func cancelScheduled() {}
}

@MainActor
final class PopoverSecretsViewModelTests: XCTestCase {
    private let sampleDate = Date(timeIntervalSince1970: 1_700_000_000)

    private func metadata(name: String, id: String = UUID().uuidString) -> SecretMetadata {
        SecretMetadata(id: id, name: name, labels: nil, createdAt: sampleDate, updatedAt: sampleDate)
    }

    func testLoadSecretsPopulatesList() async {
        let items = [metadata(name: "Alpha"), metadata(name: "Beta")]
        let client = MockSecretsAPIClient(listResult: .success(items))
        let vm = PopoverSecretsViewModel(
            clientFactory: { client },
            clipboard: ClipboardClearService(pasteboard: MockPasteboard(), scheduler: MockClipboardScheduler())
        )

        await vm.loadSecrets()

        XCTAssertEqual(vm.secrets.count, 2)
        XCTAssertNil(vm.loadError)
    }

    func testSearchFiltersCaseInsensitive() async {
        let a = metadata(name: "Production-DB", id: "a")
        let b = metadata(name: "Staging", id: "b")
        let client = MockSecretsAPIClient(listResult: .success([a, b]))
        let vm = PopoverSecretsViewModel(
            clientFactory: { client },
            clipboard: ClipboardClearService(pasteboard: MockPasteboard(), scheduler: MockClipboardScheduler())
        )
        await vm.loadSecrets()

        vm.searchText = "prod"
        XCTAssertEqual(vm.filteredSecrets.map(\.id), ["a"])

        vm.searchText = "STAGING"
        XCTAssertEqual(vm.filteredSecrets.map(\.id), ["b"])
    }

    func testEmptySearchReturnsAllSecrets() async {
        let a = metadata(name: "Alpha", id: "a")
        let b = metadata(name: "Beta", id: "b")
        let client = MockSecretsAPIClient(listResult: .success([a, b]))
        let vm = PopoverSecretsViewModel(
            clientFactory: { client },
            clipboard: ClipboardClearService(pasteboard: MockPasteboard(), scheduler: MockClipboardScheduler())
        )
        await vm.loadSecrets()

        vm.searchText = ""
        XCTAssertEqual(vm.filteredSecrets.map(\.id), ["a", "b"])
        vm.searchText = "  \n  "
        XCTAssertEqual(vm.filteredSecrets.map(\.id), ["a", "b"])
    }

    func testCopyFailureShowsGenericErrorWithoutPlaintext() async {
        let meta = metadata(name: "Key", id: "secret-1")
        let leakedValue = "super-secret-plaintext-xyzzy"
        let client = MockSecretsAPIClient(
            listResult: .success([meta]),
            getResult: .failure(NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "Reveal failed: \(leakedValue)"]))
        )
        let vm = PopoverSecretsViewModel(
            clientFactory: { client },
            clipboard: ClipboardClearService(pasteboard: MockPasteboard(), scheduler: MockClipboardScheduler())
        )

        await vm.copySecret(id: "secret-1")

        XCTAssertEqual(vm.copyError, "Copy failed")
        XCTAssertFalse(vm.copyError?.contains(leakedValue) ?? true)
        XCTAssertNil(vm.copiedSecretID)
    }

    func testCopySecretWritesClipboardAndSetsCopiedID() async {
        let meta = metadata(name: "Key", id: "secret-1")
        let secret = SecretWithValue(metadata: meta, value: "hunter2")
        let client = MockSecretsAPIClient(
            listResult: .success([meta]),
            getResult: .success(secret)
        )
        let pasteboard = MockPasteboard()
        let vm = PopoverSecretsViewModel(
            clientFactory: { client },
            clipboard: ClipboardClearService(pasteboard: pasteboard, scheduler: MockClipboardScheduler(), clearAfterSeconds: 30)
        )

        await vm.copySecret(id: "secret-1")

        XCTAssertEqual(pasteboard.string, "hunter2")
        XCTAssertEqual(vm.copiedSecretID, "secret-1")
        XCTAssertNil(vm.copyError)
    }

    func testLoadUnauthorizedSetsError() async {
        let client = MockSecretsAPIClient(listResult: .failure(APIClientError.unauthorized))
        let vm = PopoverSecretsViewModel(
            clientFactory: { client },
            clipboard: ClipboardClearService(pasteboard: MockPasteboard(), scheduler: MockClipboardScheduler())
        )

        await vm.loadSecrets()

        XCTAssertTrue(vm.secrets.isEmpty)
        XCTAssertEqual(vm.loadError, "Session expired — sign in again")
    }

    func testClearLoadedSecretsClearsNames() async {
        let meta = metadata(name: "Sensitive", id: "s1")
        let client = MockSecretsAPIClient(listResult: .success([meta]))
        let vm = PopoverSecretsViewModel(
            clientFactory: { client },
            clipboard: ClipboardClearService(pasteboard: MockPasteboard(), scheduler: MockClipboardScheduler())
        )
        await vm.loadSecrets()
        XCTAssertEqual(vm.secrets.count, 1)

        vm.clearLoadedSecrets()

        XCTAssertTrue(vm.secrets.isEmpty)
        XCTAssertTrue(vm.searchText.isEmpty)
        XCTAssertNil(vm.loadError)
    }

    func testCopySetsCopyingIDAndClearsOnSuccess() async {
        let meta = metadata(name: "Key", id: "secret-1")
        let client = GatedPopoverSecretsClient(value: SecretWithValue(metadata: meta, value: "hunter2"))
        let vm = PopoverSecretsViewModel(
            clientFactory: { client },
            clipboard: ClipboardClearService(pasteboard: MockPasteboard(), scheduler: MockClipboardScheduler())
        )
        let task = Task { await vm.copySecret(id: "secret-1") }
        await client.waitUntilStarted()
        XCTAssertEqual(vm.copyingSecretID, "secret-1")
        await vm.copySecret(id: "secret-2")
        XCTAssertEqual(client.getCount, 1)
        client.release()
        await task.value
        XCTAssertNil(vm.copyingSecretID)
        XCTAssertEqual(vm.copiedSecretID, "secret-1")
    }

    func testCopyFailureClearsCopyingID() async {
        let client = GatedPopoverSecretsClient(error: APIClientError.decodingFailed)
        let vm = PopoverSecretsViewModel(
            clientFactory: { client },
            clipboard: ClipboardClearService(pasteboard: MockPasteboard(), scheduler: MockClipboardScheduler())
        )
        let task = Task { await vm.copySecret(id: "secret-1") }
        await client.waitUntilStarted()
        XCTAssertEqual(vm.copyingSecretID, "secret-1")
        client.release()
        await task.value
        XCTAssertNil(vm.copyingSecretID)
        XCTAssertEqual(vm.copyError, "Copy failed")
    }
}

@MainActor
private final class GatedPopoverSecretsClient: SecretsAPIClient, @unchecked Sendable {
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
