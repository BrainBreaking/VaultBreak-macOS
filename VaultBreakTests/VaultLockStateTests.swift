import Security
import XCTest
@testable import VaultBreak

private final class MockLocalAuthentication: LocalAuthenticationEvaluating {
    var canEvaluate = true
    var evaluateResult: Result<Bool, Error> = .success(true)
    private(set) var lastReason: String?

    func canEvaluateDeviceOwnerAuthentication() -> Bool {
        canEvaluate
    }

    func evaluateDeviceOwnerAuthentication(reason: String) async throws -> Bool {
        lastReason = reason
        return try evaluateResult.get()
    }
}

@MainActor
final class VaultLockStateTests: XCTestCase {
    func testStartsLocked() {
        let lock = VaultLockState(authenticator: MockLocalAuthentication())
        XCTAssertTrue(lock.isLocked)
    }

    func testLockSetsLockedState() async {
        let auth = MockLocalAuthentication()
        let lock = VaultLockState(authenticator: auth)
        await lock.unlock()
        XCTAssertFalse(lock.isLocked)

        lock.lock()
        XCTAssertTrue(lock.isLocked)
        XCTAssertNil(lock.unlockError)
    }

    func testUnlockSuccessClearsLocked() async {
        let auth = MockLocalAuthentication()
        auth.evaluateResult = .success(true)
        let lock = VaultLockState(authenticator: auth)

        await lock.unlock()

        XCTAssertFalse(lock.isLocked)
        XCTAssertNil(lock.unlockError)
        XCTAssertNotNil(auth.lastReason)
    }

    func testUnlockFailureStaysLocked() async {
        struct FakeAuthError: Error {}
        let auth = MockLocalAuthentication()
        auth.evaluateResult = .failure(FakeAuthError())
        let lock = VaultLockState(authenticator: auth)

        await lock.unlock()

        XCTAssertTrue(lock.isLocked)
        XCTAssertEqual(lock.unlockError, "Unlock failed")
    }

    func testUnlockDeniedStaysLocked() async {
        let auth = MockLocalAuthentication()
        auth.evaluateResult = .success(false)
        let lock = VaultLockState(authenticator: auth)

        await lock.unlock()

        XCTAssertTrue(lock.isLocked)
        XCTAssertEqual(lock.unlockError, "Unlock failed")
    }

    func testCanUseDeviceOwnerAuthenticationReflectsMock() {
        let auth = MockLocalAuthentication()
        auth.canEvaluate = false
        let lock = VaultLockState(authenticator: auth)
        XCTAssertFalse(lock.canUseDeviceOwnerAuthentication)

        auth.canEvaluate = true
        XCTAssertTrue(lock.canUseDeviceOwnerAuthentication)
    }

    func testLockDoesNotClearKeychainSession() throws {
        let json = """
        {
          "version": 1,
          "apiUrl": "https://vault.example.com",
          "token": "secret-token",
          "email": "user@example.com"
        }
        """
        let mock = MockKeychainSessionDataSource()
        mock.data = Data(json.utf8)
        let session = AppSessionModel(store: KeychainSessionStore(dataSource: mock))
        let lock = VaultLockState(authenticator: MockLocalAuthentication())

        XCTAssertTrue(session.isSignedIn)
        lock.lock()
        XCTAssertTrue(lock.isLocked)
        XCTAssertTrue(session.isSignedIn)
        XCTAssertEqual(mock.deleteCallCount, 0)
    }
}

private final class MockKeychainSessionDataSource: KeychainSessionDataSource, @unchecked Sendable {
    var data: Data?
    private(set) var deleteCallCount = 0

    func loadSessionData() -> Data? { data }

    func saveSessionData(_ data: Data) -> OSStatus {
        self.data = data
        return errSecSuccess
    }

    func deleteSessionData() -> OSStatus {
        deleteCallCount += 1
        data = nil
        return errSecSuccess
    }
}
