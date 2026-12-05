import Combine
import Foundation
import LocalAuthentication

/// Test seam for `LAContext` device-owner authentication.
public protocol LocalAuthenticationEvaluating: AnyObject {
    func canEvaluateDeviceOwnerAuthentication() -> Bool
    func evaluateDeviceOwnerAuthentication(reason: String) async throws -> Bool
}

public final class LAContextEvaluator: LocalAuthenticationEvaluating {
    private let context: LAContext

    public init(context: LAContext = LAContext()) {
        self.context = context
    }

    public func canEvaluateDeviceOwnerAuthentication() -> Bool {
        var error: NSError?
        return context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
    }

    public func evaluateDeviceOwnerAuthentication(reason: String) async throws -> Bool {
        try await withCheckedThrowingContinuation { continuation in
            context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: success)
                }
            }
        }
    }
}

@MainActor
public final class VaultLockState: ObservableObject {
    @Published public private(set) var isLocked = true
    @Published public private(set) var unlockError: String?
    @Published public private(set) var isUnlocking = false

    private let authenticator: LocalAuthenticationEvaluating

    public init(authenticator: LocalAuthenticationEvaluating = LAContextEvaluator()) {
        self.authenticator = authenticator
    }

    /// Whether LocalAuthentication can prompt (Touch ID, Apple Watch, or device password).
    public var canUseDeviceOwnerAuthentication: Bool {
        authenticator.canEvaluateDeviceOwnerAuthentication()
    }

    public func lock() {
        isLocked = true
        unlockError = nil
    }

    /// UI lock only — does not clear Keychain session tokens.
    public func unlock() async {
        guard isLocked else { return }
        isUnlocking = true
        unlockError = nil
        defer { isUnlocking = false }

        do {
            let success = try await authenticator.evaluateDeviceOwnerAuthentication(
                reason: "Unlock VaultBreak to view and copy secrets"
            )
            if success {
                isLocked = false
            } else {
                unlockError = "Unlock failed"
            }
        } catch {
            unlockError = "Unlock failed"
        }
    }
}
