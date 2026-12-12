import Foundation

public struct APICredentials: Sendable {
    public let baseURL: URL
    public let token: String

    public init(session: Session) throws {
        let trimmed = session.apiUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), url.scheme != nil, url.host != nil else {
            throw APIClientError.invalidBaseURL
        }
        baseURL = url
        token = session.token
    }
}

/// HTTP client for VaultBreak secret endpoints.
public struct APIClient: Sendable {
    public let credentials: APICredentials
    public let urlSession: URLSession
    public let onUnauthorized: (@Sendable () -> Void)?

    public init(
        session: Session,
        urlSession: URLSession = .shared,
        onUnauthorized: (@Sendable () -> Void)? = nil
    ) throws {
        credentials = try APICredentials(session: session)
        self.urlSession = urlSession
        self.onUnauthorized = onUnauthorized
    }

    public init(
        credentials: APICredentials,
        urlSession: URLSession,
        onUnauthorized: (@Sendable () -> Void)? = nil
    ) {
        self.credentials = credentials
        self.urlSession = urlSession
        self.onUnauthorized = onUnauthorized
    }

    public func listSecrets() async throws -> [SecretMetadata] {
        let data = try await performGET(path: "/api/v1/secrets")
        let decoder = Self.makeJSONDecoder()
        do {
            let response = try decoder.decode(ListSecretsResponse.self, from: data)
            return response.secrets
        } catch {
            throw APIClientError.decodingFailed
        }
    }

    public func getSecret(id: String) async throws -> SecretWithValue {
        let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw APIClientError.invalidSecretID
        }
        let path = "/api/v1/secrets/\(Self.pathEscaped(trimmed))"
        let data = try await performGET(path: path)
        let decoder = Self.makeJSONDecoder()
        do {
            let response = try decoder.decode(GetSecretResponse.self, from: data)
            return SecretWithValue(metadata: response.secret, value: response.value)
        } catch {
            throw APIClientError.decodingFailed
        }
    }

    public func createSecret(name: String, value: String) async throws -> SecretMetadata {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            throw APIClientError.httpError(statusCode: -1, message: "name required")
        }
        let body = try JSONSerialization.data(withJSONObject: ["name": trimmedName, "value": value])
        let data = try await performPOST(path: "/api/v1/secrets", body: body)
        return try Self.decodeSecretEnvelope(from: data)
    }

    public func updateSecret(id: String, value: String) async throws -> SecretMetadata {
        let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw APIClientError.invalidSecretID
        }
        let path = "/api/v1/secrets/\(Self.pathEscaped(trimmed))"
        let body = try JSONSerialization.data(withJSONObject: ["value": value])
        let data = try await performPUT(path: path, body: body)
        return try Self.decodeSecretEnvelope(from: data)
    }

    public func deleteSecret(id: String) async throws {
        let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw APIClientError.invalidSecretID
        }
        let path = "/api/v1/secrets/\(Self.pathEscaped(trimmed))"
        try await performDELETE(path: path)
    }

    /// Creates a short-lived, single-use web deletion flow bound to the
    /// bearer-token member. The bearer token is never placed in the URL.
    public func accountDeletionAuthorizationURL() async throws -> URL {
        let data = try await performPOST(
            path: "/api/v1/account/deletion-authorization",
            body: Data("{}".utf8)
        )
        struct Response: Decodable { let deletionUrl: String }
        guard let response = try? JSONDecoder().decode(Response.self, from: data),
              let url = URL(string: response.deletionUrl),
              url.scheme?.lowercased() == "https",
              url.host?.lowercased() == credentials.baseURL.host?.lowercased(),
              url.path == "/account/delete"
        else {
            throw APIClientError.decodingFailed
        }
        return url
    }

    public func listHandoffs() async throws -> [Handoff] {
        let data = try await performGET(path: "/api/v1/handoffs")
        let decoder = Self.makeJSONDecoder()
        do {
            let response = try decoder.decode(ListHandoffsResponse.self, from: data)
            return response.handoffs
        } catch {
            throw APIClientError.decodingFailed
        }
    }

    public func revokeHandoff(id: String) async throws -> Handoff {
        let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw APIClientError.invalidHandoffID
        }
        let path = "/api/v1/handoffs/\(Self.pathEscaped(trimmed))"
        let body = try JSONSerialization.data(withJSONObject: ["action": "revoke"])
        let data = try await performPOST(path: path, body: body)
        let decoder = Self.makeJSONDecoder()
        do {
            let response = try decoder.decode(RevokeHandoffResponse.self, from: data)
            return response.handoff
        } catch {
            throw APIClientError.decodingFailed
        }
    }

    /// Creates a handoff from a stored secret or blank inline secret payload.
    public func createHandoff(
        title: String,
        source: HandoffCreateSource,
        secretID: String?,
        secret: String?,
        entries: [[String: String]]?,
        expiresAt: Date?,
        oneTime: Bool,
        recipientEmail: String?,
        message: String?,
        attachment: HandoffAttachment? = nil
    ) async throws -> CreateHandoffResult {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else {
            throw APIClientError.httpError(statusCode: -1, message: "title required")
        }
        var payload: [String: Any] = [
            "title": trimmedTitle,
            "oneTime": oneTime,
            "source": source.rawValue,
        ]
        switch source {
        case .secret:
            let trimmedSecretId = (secretID ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedSecretId.isEmpty else {
                throw APIClientError.invalidSecretID
            }
            payload["secretId"] = trimmedSecretId
        case .blank:
            let normalized = try HandoffPayloadLimits.normalizedEntries(entries)
            let checkedAttachment = try HandoffPayloadLimits.validatedAttachment(attachment)
            if !normalized.isEmpty {
                payload["entries"] = normalized
            } else if let checkedSecret = try HandoffPayloadLimits.validatedSecret(secret) {
                payload["secret"] = checkedSecret
            } else if checkedAttachment == nil {
                throw APIClientError.httpError(statusCode: -1, message: "secret required")
            }
            if let checkedAttachment {
                payload["attachment"] = checkedAttachment.jsonObject
            }
        }
        if let expiresAt {
            payload["expiresAt"] = ISO8601DateFormatter().string(from: expiresAt)
        } else {
            payload["ttlHours"] = 24
        }
        if let recipientEmail {
            let email = recipientEmail.trimmingCharacters(in: .whitespacesAndNewlines)
            if !email.isEmpty {
                payload["recipientEmail"] = email
            }
        }
        if let message {
            let trimmedMessage = message.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedMessage.isEmpty {
                payload["message"] = trimmedMessage
            }
        }
        let body = try JSONSerialization.data(withJSONObject: payload)
        let data = try await performPOST(path: "/api/v1/handoffs", body: body)
        let decoder = Self.makeJSONDecoder()
        do {
            let response = try decoder.decode(CreateHandoffResponse.self, from: data)
            let url = response.retrieveUrl.flatMap(URL.init(string:))
            return CreateHandoffResult(
                handoff: response.handoff,
                retrieveToken: response.retrieveToken,
                retrieveURL: url,
                delivery: response.delivery,
                recipientMatched: response.recipientMatched,
                emailSent: response.email?.sent,
                emailReason: response.email?.reason
            )
        } catch {
            throw APIClientError.decodingFailed
        }
    }

    public func listInboxHandoffs() async throws -> [InboxHandoff] {
        let data = try await performGET(path: "/api/v1/inbox/handoffs")
        let decoder = Self.makeJSONDecoder()
        do {
            let response = try decoder.decode(ListInboxResponse.self, from: data)
            return response.handoffs
        } catch {
            throw APIClientError.decodingFailed
        }
    }

    @discardableResult
    public func importInboxHandoff(id: String) async throws -> SecretMetadata {
        let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw APIClientError.invalidHandoffID
        }
        let path = "/api/v1/inbox/handoffs/\(Self.pathEscaped(trimmed))/import"
        let data = try await performPOST(path: path, body: Data("{}".utf8))
        let decoder = Self.makeJSONDecoder()
        do {
            let response = try decoder.decode(ImportHandoffResponse.self, from: data)
            return response.secret
        } catch {
            throw APIClientError.decodingFailed
        }
    }

    @discardableResult
    public func importInboxHandoffByToken(retrieveToken: String, name: String? = nil) async throws -> SecretMetadata {
        let trimmed = retrieveToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw APIClientError.invalidHandoffID
        }
        var payload: [String: Any] = ["retrieveToken": trimmed]
        if let name, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            payload["name"] = name
        }
        let body = try JSONSerialization.data(withJSONObject: payload)
        let data = try await performPOST(path: "/api/v1/inbox/handoffs/import-by-token", body: body)
        let decoder = Self.makeJSONDecoder()
        do {
            let response = try decoder.decode(ImportHandoffResponse.self, from: data)
            return response.secret
        } catch {
            throw APIClientError.decodingFailed
        }
    }

    public func whoAmI() async throws -> WhoAmI {
        let data = try await performGET(path: "/api/v1/whoami")
        let decoder = Self.makeJSONDecoder()
        do {
            return try decoder.decode(WhoAmI.self, from: data)
        } catch {
            throw APIClientError.decodingFailed
        }
    }

    /// Registers an APNs device token (`POST /api/v1/devices/apns`).
    public func registerApnsDevice(token: String, platform: String = "ios") async throws {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw APIClientError.httpError(statusCode: -1, message: "token required")
        }
        let payload: [String: Any] = ["token": trimmed, "platform": platform]
        let body = try JSONSerialization.data(withJSONObject: payload)
        _ = try await performPOST(path: "/api/v1/devices/apns", body: body)
    }

    /// Unregisters an APNs device token on sign-out.
    public func unregisterApnsDevice(token: String, platform: String = "ios") async throws {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw APIClientError.httpError(statusCode: -1, message: "token required")
        }
        let payload: [String: Any] = ["token": trimmed, "platform": platform]
        let body = try JSONSerialization.data(withJSONObject: payload)
        try await performDELETE(path: "/api/v1/devices/apns", body: body)
    }

    // MARK: - Private

    private struct ListSecretsResponse: Decodable {
        let secrets: [SecretMetadata]
    }

    private struct GetSecretResponse: Decodable {
        let secret: SecretMetadata
        let value: String
    }

    private struct SecretEnvelopeResponse: Decodable {
        let secret: SecretMetadata
    }

    private struct ListHandoffsResponse: Decodable {
        let handoffs: [Handoff]
    }

    private struct RevokeHandoffResponse: Decodable {
        let handoff: Handoff
    }

    private struct CreateHandoffResponse: Decodable {
        struct EmailInfo: Decodable {
            let sent: Bool?
            let reason: String?
        }

        let handoff: Handoff
        let retrieveToken: String?
        let retrieveUrl: String?
        let delivery: String?
        let recipientMatched: Bool?
        let email: EmailInfo?
    }

    private struct ListInboxResponse: Decodable {
        let handoffs: [InboxHandoff]
    }

    private struct ImportHandoffResponse: Decodable {
        let secret: SecretMetadata
    }

    private func performGET(path: String) async throws -> Data {
        try await performRequest(method: "GET", path: path, body: nil)
    }

    private func performPOST(path: String, body: Data) async throws -> Data {
        try await performRequest(method: "POST", path: path, body: body)
    }

    private func performPUT(path: String, body: Data) async throws -> Data {
        try await performRequest(method: "PUT", path: path, body: body)
    }

    private func performDELETE(path: String, body: Data? = nil) async throws {
        _ = try await performRequest(method: "DELETE", path: path, body: body, allowEmptyBody: true)
    }

    private static func decodeSecretEnvelope(from data: Data) throws -> SecretMetadata {
        let decoder = makeJSONDecoder()
        do {
            let response = try decoder.decode(SecretEnvelopeResponse.self, from: data)
            return response.secret
        } catch {
            throw APIClientError.decodingFailed
        }
    }

    private func performRequest(
        method: String,
        path: String,
        body: Data?,
        allowEmptyBody: Bool = false
    ) async throws -> Data {
        let url = try Self.endpointURL(base: credentials.baseURL, path: path)
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("Bearer \(credentials.token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
        }

        let (data, response) = try await urlSession.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw APIClientError.httpError(statusCode: -1, message: nil)
        }

        if http.statusCode == 401 || http.statusCode == 403 {
            onUnauthorized?()
            throw APIClientError.unauthorized
        }

        guard (200 ... 299).contains(http.statusCode) else {
            let message = Self.parseErrorMessage(from: data)
            if http.statusCode == 409 {
                throw APIClientError.conflict
            }
            throw APIClientError.httpError(statusCode: http.statusCode, message: message)
        }

        if allowEmptyBody, data.isEmpty {
            return Data()
        }
        return data
    }

    private static func endpointURL(base: URL, path: String) throws -> URL {
        guard path.hasPrefix("/") else {
            throw APIClientError.httpError(statusCode: -1, message: nil)
        }
        guard let url = URL(string: path, relativeTo: base)?.absoluteURL else {
            throw APIClientError.invalidBaseURL
        }
        return url
    }

    private static func pathEscaped(_ segment: String) -> String {
        segment.addingPercentEncoding(withAllowedCharacters: Self.pathAllowed) ?? segment
    }

    private static let pathAllowed: CharacterSet = {
        var set = CharacterSet.urlPathAllowed
        set.remove(charactersIn: "/")
        return set
    }()

    private static func parseErrorMessage(from data: Data) -> String? {
        struct APIErrorBody: Decodable {
            let error: String?
        }
        guard let body = try? JSONDecoder().decode(APIErrorBody.self, from: data) else {
            return nil
        }
        return body.error
    }

    private static func makeJSONDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
