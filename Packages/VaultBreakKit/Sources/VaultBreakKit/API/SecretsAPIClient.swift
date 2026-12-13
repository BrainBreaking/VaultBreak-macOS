import Foundation

/// Test seam for secret CRUD operations.
public protocol SecretsAPIClient: Sendable {
    func listSecrets() async throws -> [SecretMetadata]
    func getSecret(id: String) async throws -> SecretWithValue
    func createSecret(name: String, value: String) async throws -> SecretMetadata
    func updateSecret(id: String, value: String) async throws -> SecretMetadata
    func deleteSecret(id: String) async throws
}

/// Test seam for handoff list/create/revoke operations.
public protocol HandoffsAPIClient: Sendable {
    func listHandoffs() async throws -> [Handoff]
    func revokeHandoff(id: String) async throws -> Handoff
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
    ) async throws -> CreateHandoffResult
}

extension HandoffsAPIClient {
    /// Creates a handoff from an existing stored secret (`source: .secret`).
    public func createHandoff(
        title: String,
        secretID: String,
        expiresAt: Date?,
        oneTime: Bool,
        recipientEmail: String?
    ) async throws -> CreateHandoffResult {
        try await createHandoff(
            title: title,
            source: .secret,
            secretID: secretID,
            secret: nil,
            entries: nil,
            expiresAt: expiresAt,
            oneTime: oneTime,
            recipientEmail: recipientEmail,
            message: nil,
            attachment: nil
        )
    }
}

/// Inbox list/import for app-delivery handoffs.
public protocol InboxAPIClient: Sendable {
    func listInboxHandoffs() async throws -> [InboxHandoff]
    func importInboxHandoff(id: String) async throws -> SecretMetadata
    func importInboxHandoffByToken(retrieveToken: String, name: String?) async throws -> SecretMetadata
}

extension APIClient: SecretsAPIClient {}
extension APIClient: HandoffsAPIClient {}
extension APIClient: InboxAPIClient {}