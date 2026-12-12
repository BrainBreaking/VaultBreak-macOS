import Security
import XCTest
@testable import VaultBreak

private final class MockKeychainSessionDataSource: KeychainSessionDataSource, @unchecked Sendable {
    var data: Data?
    private(set) var deleteCallCount = 0

    func loadSessionData() -> Data? {
        data
    }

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

final class MockSecretsURLProtocol: URLProtocol {
    nonisolated(unsafe) static var requestHandler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let handler = Self.requestHandler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

private func makeMockURLSession() -> URLSession {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [MockSecretsURLProtocol.self]
    return URLSession(configuration: config)
}

/// URLSession may deliver POST bodies via `httpBodyStream` instead of `httpBody` to URLProtocol.
private func urlRequestBodyData(_ request: URLRequest) -> Data? {
    if let body = request.httpBody, !body.isEmpty {
        return body
    }
    guard let stream = request.httpBodyStream else { return nil }
    stream.open()
    defer { stream.close() }
    var data = Data()
    var buffer = [UInt8](repeating: 0, count: 4096)
    while stream.hasBytesAvailable {
        let read = stream.read(&buffer, maxLength: buffer.count)
        if read <= 0 { break }
        data.append(buffer, count: read)
    }
    return data.isEmpty ? nil : data
}

private func sampleSession() -> Session {
    Session(apiUrl: "https://vault.example.com", token: "test-bearer-token", email: "u@example.com")
}

@MainActor
final class APIClientTests: XCTestCase {
    override func tearDown() {
        MockSecretsURLProtocol.requestHandler = nil
        super.tearDown()
    }

    func testListSecrets200() async throws {
        let listJSON = """
        {
          "secrets": [
            {
              "id": "sec-1",
              "name": "prod-db",
              "labels": { "env": "prod" },
              "createdAt": "2026-01-15T10:00:00Z",
              "updatedAt": "2026-01-16T12:00:00Z"
            }
          ]
        }
        """
        MockSecretsURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertEqual(request.url?.path, "/api/v1/secrets")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-bearer-token")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "application/json")
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, Data(listJSON.utf8))
        }

        let client = try APIClient(session: sampleSession(), urlSession: makeMockURLSession())
        let secrets = try await client.listSecrets()

        XCTAssertEqual(secrets.count, 1)
        XCTAssertEqual(secrets[0].id, "sec-1")
        XCTAssertEqual(secrets[0].name, "prod-db")
        XCTAssertEqual(secrets[0].labels?["env"], "prod")
    }

    func testGetSecret200() async throws {
        let getJSON = """
        {
          "secret": {
            "id": "sec-42",
            "name": "api-key",
            "createdAt": "2026-02-01T08:00:00Z",
            "updatedAt": "2026-02-01T08:00:00Z"
          },
          "value": "super-secret-value"
        }
        """
        MockSecretsURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertEqual(request.url?.path, "/api/v1/secrets/sec-42")
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, Data(getJSON.utf8))
        }

        let client = try APIClient(session: sampleSession(), urlSession: makeMockURLSession())
        let secret = try await client.getSecret(id: "sec-42")

        XCTAssertEqual(secret.metadata.id, "sec-42")
        XCTAssertEqual(secret.metadata.name, "api-key")
        XCTAssertEqual(secret.value, "super-secret-value")
    }

    func testUnauthorized401InvokesClearCallback() async throws {
        let unauthorizedCalled = expectation(description: "onUnauthorized")
        MockSecretsURLProtocol.requestHandler = { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 401,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, Data())
        }

        let client = try APIClient(
            session: sampleSession(),
            urlSession: makeMockURLSession(),
            onUnauthorized: { unauthorizedCalled.fulfill() }
        )

        do {
            _ = try await client.listSecrets()
            XCTFail("Expected unauthorized error")
        } catch let error as APIClientError {
            XCTAssertEqual(error, .unauthorized)
        }

        await fulfillment(of: [unauthorizedCalled], timeout: 2)
    }

    func testMakeAPIClientClearsSessionOn401() async throws {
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
        let model = AppSessionModel(store: KeychainSessionStore(dataSource: mock))
        XCTAssertTrue(model.isSignedIn)

        MockSecretsURLProtocol.requestHandler = { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 403,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, Data())
        }

        let client = try model.makeAPIClient(urlSession: makeMockURLSession())
        do {
            _ = try await client.listSecrets()
            XCTFail("Expected unauthorized")
        } catch let error as APIClientError {
            XCTAssertEqual(error, .unauthorized)
        }

        let deadline = Date().addingTimeInterval(2)
        while model.isSignedIn, Date() < deadline {
            await Task.yield()
        }

        XCTAssertFalse(model.isSignedIn)
        XCTAssertEqual(mock.deleteCallCount, 1)
    }

    func testListHandoffs200() async throws {
        let listJSON = """
        {
          "handoffs": [
            {
              "id": "ho-1",
              "title": "Deploy keys",
              "status": "pending",
              "expiresAt": "2026-05-01T00:00:00Z",
              "oneTime": true,
              "secretCount": 1,
              "secretId": "sec-1",
              "createdAt": "2026-04-01T00:00:00Z"
            }
          ]
        }
        """
        MockSecretsURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertEqual(request.url?.path, "/api/v1/handoffs")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-bearer-token")
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, Data(listJSON.utf8))
        }

        let client = try APIClient(session: sampleSession(), urlSession: makeMockURLSession())
        let handoffs = try await client.listHandoffs()

        XCTAssertEqual(handoffs.count, 1)
        XCTAssertEqual(handoffs[0].id, "ho-1")
        XCTAssertEqual(handoffs[0].status, "pending")
    }

    private static let sampleCreateHandoffJSON = """
        {
          "handoff": {
            "id": "ho-new",
            "title": "New share",
            "status": "pending",
            "expiresAt": "2026-05-01T00:00:00Z",
            "oneTime": true,
            "secretCount": 1,
            "createdAt": "2026-04-01T00:00:00Z"
          }
        }
        """

    func testCreateHandoffBlankIncludesSourceAndSecret() async throws {
        MockSecretsURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.url?.path, "/api/v1/handoffs")
            let bodyData = try XCTUnwrap(urlRequestBodyData(request))
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
            XCTAssertEqual(json["source"] as? String, "blank")
            XCTAssertEqual(json["title"] as? String, "Quick share")
            XCTAssertEqual(json["secret"] as? String, "  inline-placeholder  ")
            XCTAssertNil(json["secretId"])
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 201,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, Data(Self.sampleCreateHandoffJSON.utf8))
        }

        let client = try APIClient(session: sampleSession(), urlSession: makeMockURLSession())
        let result = try await client.createHandoff(
            title: "Quick share",
            source: .blank,
            secretID: nil,
            secret: "  inline-placeholder  ",
            entries: nil,
            expiresAt: nil,
            oneTime: true,
            recipientEmail: nil,
            message: nil,
            attachment: nil
        )
        XCTAssertEqual(result.handoff.id, "ho-new")
    }

    func testCreateHandoffSecretIncludesSourceAndSecretId() async throws {
        MockSecretsURLProtocol.requestHandler = { request in
            let bodyData = try XCTUnwrap(urlRequestBodyData(request))
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
            XCTAssertEqual(json["source"] as? String, "secret")
            XCTAssertEqual(json["secretId"] as? String, "sec-42")
            XCTAssertNil(json["secret"])
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 201,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, Data(Self.sampleCreateHandoffJSON.utf8))
        }

        let client = try APIClient(session: sampleSession(), urlSession: makeMockURLSession())
        _ = try await client.createHandoff(
            title: "Vault item",
            secretID: "sec-42",
            expiresAt: nil,
            oneTime: false,
            recipientEmail: nil
        )
    }

    func testCreateHandoffBlankEmptySecretThrows() async throws {
        let client = try APIClient(session: sampleSession(), urlSession: makeMockURLSession())
        do {
            _ = try await client.createHandoff(
                title: "Title",
                source: .blank,
                secretID: nil,
                secret: "   ",
                entries: nil,
                expiresAt: nil,
                oneTime: true,
                recipientEmail: nil,
                message: nil,
                attachment: nil
            )
            XCTFail("expected validation error")
        } catch let error as APIClientError {
            if case let .httpError(code, message) = error {
                XCTAssertEqual(code, -1)
                XCTAssertEqual(message, "secret required")
            } else {
                XCTFail("unexpected APIClientError: \(error)")
            }
        }
    }

    func testCreateHandoffBlankEntriesOmitSecret() async throws {
        MockSecretsURLProtocol.requestHandler = { request in
            let bodyData = try XCTUnwrap(urlRequestBodyData(request))
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
            XCTAssertEqual(json["source"] as? String, "blank")
            XCTAssertNil(json["secret"])
            XCTAssertNil(json["attachment"])
            let entries = try XCTUnwrap(json["entries"] as? [[String: Any]])
            XCTAssertEqual(entries.count, 1)
            XCTAssertEqual(entries[0]["key"] as? String, "user")
            XCTAssertEqual(entries[0]["value"] as? String, "ada")
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 201,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, Data(Self.sampleCreateHandoffJSON.utf8))
        }

        let client = try APIClient(session: sampleSession(), urlSession: makeMockURLSession())
        _ = try await client.createHandoff(
            title: "Map",
            source: .blank,
            secretID: nil,
            secret: "unused",
            entries: [
                ["key": "  user  ", "value": "ada"],
                ["key": "drop", "value": "   "],
            ],
            expiresAt: nil,
            oneTime: true,
            recipientEmail: nil,
            message: nil,
            attachment: nil
        )
    }

    func testCreateHandoffBlankAttachmentOnly() async throws {
        MockSecretsURLProtocol.requestHandler = { request in
            let bodyData = try XCTUnwrap(urlRequestBodyData(request))
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
            XCTAssertNil(json["secret"])
            XCTAssertNil(json["entries"])
            let attachment = try XCTUnwrap(json["attachment"] as? [String: Any])
            XCTAssertEqual(attachment["name"] as? String, "note.txt")
            XCTAssertEqual(attachment["mime"] as? String, "text/plain")
            XCTAssertEqual(attachment["dataBase64"] as? String, "aGk=")
            XCTAssertEqual(attachment["size"] as? Int, 2)
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 201,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, Data(Self.sampleCreateHandoffJSON.utf8))
        }

        let client = try APIClient(session: sampleSession(), urlSession: makeMockURLSession())
        _ = try await client.createHandoff(
            title: "File",
            source: .blank,
            secretID: nil,
            secret: nil,
            entries: nil,
            expiresAt: nil,
            oneTime: true,
            recipientEmail: nil,
            message: nil,
            attachment: HandoffAttachment(
                name: "note.txt",
                mime: "text/plain",
                dataBase64: "aGk=",
                size: 2
            )
        )
    }

    func testCreateHandoffSecretOmitsInlinePayload() async throws {
        MockSecretsURLProtocol.requestHandler = { request in
            let bodyData = try XCTUnwrap(urlRequestBodyData(request))
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
            XCTAssertEqual(json["source"] as? String, "secret")
            XCTAssertEqual(json["secretId"] as? String, "sec-42")
            XCTAssertNil(json["secret"])
            XCTAssertNil(json["entries"])
            XCTAssertNil(json["attachment"])
            XCTAssertEqual(json["message"] as? String, "note")
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 201,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, Data(Self.sampleCreateHandoffJSON.utf8))
        }

        let client = try APIClient(session: sampleSession(), urlSession: makeMockURLSession())
        _ = try await client.createHandoff(
            title: "Vault item",
            source: .secret,
            secretID: "sec-42",
            secret: "should-not-send",
            entries: [["key": "user", "value": "ada"]],
            expiresAt: nil,
            oneTime: true,
            recipientEmail: nil,
            message: "  note  ",
            attachment: HandoffAttachment(
                name: "note.txt",
                mime: "text/plain",
                dataBase64: "aGk=",
                size: 2
            )
        )
    }

    func testRevokeHandoff200() async throws {
        let revokeJSON = """
        {
          "handoff": {
            "id": "ho-revoke",
            "title": "Old share",
            "status": "revoked",
            "expiresAt": "2026-05-01T00:00:00Z",
            "oneTime": false,
            "secretCount": 0,
            "createdAt": "2026-04-01T00:00:00Z"
          }
        }
        """
        MockSecretsURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.url?.path, "/api/v1/handoffs/ho-revoke")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
            let bodyData = urlRequestBodyData(request)
            let json = try XCTUnwrap(bodyData.flatMap { try JSONSerialization.jsonObject(with: $0) as? [String: String] })
            XCTAssertEqual(json["action"], "revoke")
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, Data(revokeJSON.utf8))
        }

        let client = try APIClient(session: sampleSession(), urlSession: makeMockURLSession())
        let handoff = try await client.revokeHandoff(id: "ho-revoke")

        XCTAssertEqual(handoff.id, "ho-revoke")
        XCTAssertEqual(handoff.status, "revoked")
    }

    func testCreateSecret201() async throws {
        let createJSON = """
        {
          "secret": {
            "id": "sec-new",
            "name": "new-key",
            "createdAt": "2026-02-01T08:00:00Z",
            "updatedAt": "2026-02-01T08:00:00Z"
          }
        }
        """
        MockSecretsURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.url?.path, "/api/v1/secrets")
            let bodyData = urlRequestBodyData(request)
            let json = try XCTUnwrap(bodyData.flatMap { try JSONSerialization.jsonObject(with: $0) as? [String: String] })
            XCTAssertEqual(json["name"], "new-key")
            XCTAssertEqual(json["value"], "secret-value")
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 201,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, Data(createJSON.utf8))
        }

        let client = try APIClient(session: sampleSession(), urlSession: makeMockURLSession())
        let meta = try await client.createSecret(name: "new-key", value: "secret-value")
        XCTAssertEqual(meta.id, "sec-new")
        XCTAssertEqual(meta.name, "new-key")
    }

    func testUpdateSecret200() async throws {
        let updateJSON = """
        {
          "secret": {
            "id": "sec-42",
            "name": "api-key",
            "createdAt": "2026-02-01T08:00:00Z",
            "updatedAt": "2026-03-01T08:00:00Z"
          }
        }
        """
        MockSecretsURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.httpMethod, "PUT")
            XCTAssertEqual(request.url?.path, "/api/v1/secrets/sec-42")
            let bodyData = urlRequestBodyData(request)
            let json = try XCTUnwrap(bodyData.flatMap { try JSONSerialization.jsonObject(with: $0) as? [String: String] })
            XCTAssertEqual(json["value"], "rotated")
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, Data(updateJSON.utf8))
        }

        let client = try APIClient(session: sampleSession(), urlSession: makeMockURLSession())
        let meta = try await client.updateSecret(id: "sec-42", value: "rotated")
        XCTAssertEqual(meta.id, "sec-42")
    }

    func testDeleteSecret204() async throws {
        MockSecretsURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.httpMethod, "DELETE")
            XCTAssertEqual(request.url?.path, "/api/v1/secrets/sec-del")
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 204,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, Data())
        }

        let client = try APIClient(session: sampleSession(), urlSession: makeMockURLSession())
        try await client.deleteSecret(id: "sec-del")
    }

    func testAccountDeletionAuthorizationUsesBearerAndReturnsSameOriginURL() async throws {
        let payload = """
        {"deletionUrl":"https://vault.example.com/account/delete?authorization=opaque","expiresIn":300,"account":{"email":"u@example.com"}}
        """
        MockSecretsURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.url?.path, "/api/v1/account/deletion-authorization")
            XCTAssertEqual(
                request.value(forHTTPHeaderField: "Authorization"),
                "Bearer test-bearer-token"
            )
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, Data(payload.utf8))
        }

        let client = try APIClient(session: sampleSession(), urlSession: makeMockURLSession())
        let url = try await client.accountDeletionAuthorizationURL()

        XCTAssertEqual(url.host, "vault.example.com")
        XCTAssertEqual(url.path, "/account/delete")
    }

    func testAccountDeletionAuthorizationRejectsCrossOriginURL() async throws {
        let payload = """
        {"deletionUrl":"https://attacker.example/account/delete?authorization=opaque"}
        """
        MockSecretsURLProtocol.requestHandler = { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, Data(payload.utf8))
        }

        let client = try APIClient(session: sampleSession(), urlSession: makeMockURLSession())
        do {
            _ = try await client.accountDeletionAuthorizationURL()
            XCTFail("Expected decoding failure")
        } catch let error as APIClientError {
            XCTAssertEqual(error, .decodingFailed)
        }
    }

    func testCreateSecret409Conflict() async throws {
        MockSecretsURLProtocol.requestHandler = { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 409,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, Data())
        }

        let client = try APIClient(session: sampleSession(), urlSession: makeMockURLSession())
        do {
            _ = try await client.createSecret(name: "dup", value: "x")
            XCTFail("Expected conflict")
        } catch let error as APIClientError {
            XCTAssertEqual(error, .conflict)
        }
    }

    func testReadBoundedFileCapsOversizedAttachments() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("handoff-bounded-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let empty = dir.appendingPathComponent("empty.txt")
        FileManager.default.createFile(atPath: empty.path, contents: Data())
        XCTAssertTrue(try HandoffPayloadLimits.readBoundedFile(at: empty).isEmpty)

        let small = dir.appendingPathComponent("small.txt")
        let payload = Data("hello".utf8)
        try payload.write(to: small)
        XCTAssertEqual(try HandoffPayloadLimits.readBoundedFile(at: small), payload)

        let huge = dir.appendingPathComponent("huge.txt")
        try Data(count: HandoffPayloadLimits.maxAttachmentBytes + 8).write(to: huge)
        let bounded = try HandoffPayloadLimits.readBoundedFile(at: huge)
        XCTAssertEqual(bounded.count, HandoffPayloadLimits.maxAttachmentBytes + 1)
    }

    func testRevokeHandoffEmptyIDThrows() async throws {
        let client = try APIClient(session: sampleSession(), urlSession: makeMockURLSession())
        do {
            _ = try await client.revokeHandoff(id: "   ")
            XCTFail("Expected invalidHandoffID")
        } catch let error as APIClientError {
            XCTAssertEqual(error, .invalidHandoffID)
        }
    }
}
