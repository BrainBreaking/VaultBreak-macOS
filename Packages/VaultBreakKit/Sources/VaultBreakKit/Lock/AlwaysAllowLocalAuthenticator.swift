import Foundation

/// Debug/Maestro seam: unlock without LocalAuthentication UI.
/// Enable with process env `VAULTBREAK_MAESTRO_UNLOCK=1` (Debug builds only).
public final class AlwaysAllowLocalAuthenticator: LocalAuthenticationEvaluating {
    public init() {}

    public func canEvaluateDeviceOwnerAuthentication() -> Bool {
        true
    }

    public func evaluateDeviceOwnerAuthentication(reason: String) async throws -> Bool {
        _ = reason
        return true
    }
}
