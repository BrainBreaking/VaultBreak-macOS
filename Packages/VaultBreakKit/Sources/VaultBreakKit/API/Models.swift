import Foundation

/// Secret metadata returned by the VaultBreak API (matches CLI `api.Secret`).
public struct SecretMetadata: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let labels: [String: String]?
    public let createdAt: Date
    public let updatedAt: Date

    public init(
        id: String,
        name: String,
        labels: [String: String]?,
        createdAt: Date,
        updatedAt: Date
    ) {
        self.id = id
        self.name = name
        self.labels = labels
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public struct SecretWithValue: Equatable, Sendable {
    public let metadata: SecretMetadata
    public let value: String

    public init(metadata: SecretMetadata, value: String) {
        self.metadata = metadata
        self.value = value
    }
}

/// Handoff metadata (matches CLI `api.Handoff`; no ciphertext or retrieve token).
public struct Handoff: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let message: String?
    public let status: String
    public let expiresAt: Date
    public let oneTime: Bool
    public let secretCount: Int
    public let secretId: String?
    public let createdAt: Date
    public let viewedAt: Date?
    public let appliedAt: Date?
    /// Present when create/list includes routing metadata (`app` | `link`).
    public let delivery: String?
    public let recipientMatched: Bool?
    public let importedAt: Date?

    public init(
        id: String,
        title: String,
        message: String?,
        status: String,
        expiresAt: Date,
        oneTime: Bool,
        secretCount: Int,
        secretId: String?,
        createdAt: Date,
        viewedAt: Date?,
        appliedAt: Date?,
        delivery: String? = nil,
        recipientMatched: Bool? = nil,
        importedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.message = message
        self.status = status
        self.expiresAt = expiresAt
        self.oneTime = oneTime
        self.secretCount = secretCount
        self.secretId = secretId
        self.createdAt = createdAt
        self.viewedAt = viewedAt
        self.appliedAt = appliedAt
        self.delivery = delivery
        self.recipientMatched = recipientMatched
        self.importedAt = importedAt
    }
}

/// Inbox row from `GET /api/v1/inbox/handoffs` (metadata only).
public struct InboxHandoff: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let message: String?
    public let status: String
    public let expiresAt: Date
    public let oneTime: Bool
    public let secretCount: Int
    public let createdAt: Date
    public let delivery: String?
    public let createdByEmail: String?
    public let importedAt: Date?

    public init(
        id: String,
        title: String,
        message: String?,
        status: String,
        expiresAt: Date,
        oneTime: Bool,
        secretCount: Int,
        createdAt: Date,
        delivery: String? = nil,
        createdByEmail: String? = nil,
        importedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.message = message
        self.status = status
        self.expiresAt = expiresAt
        self.oneTime = oneTime
        self.secretCount = secretCount
        self.createdAt = createdAt
        self.delivery = delivery
        self.createdByEmail = createdByEmail
        self.importedAt = importedAt
    }
}

/// WhoAmI entitlements stub (`GET /api/v1/whoami`).
public struct WhoAmI: Codable, Equatable, Sendable {
    public let email: String
    public let memberId: String
    public let plan: String?
    public let features: [String]?

    public init(email: String, memberId: String, plan: String? = nil, features: [String]? = nil) {
        self.email = email
        self.memberId = memberId
        self.plan = plan
        self.features = features
    }
}

/// How a handoff payload is sourced when created via `POST /api/v1/handoffs`.
public enum HandoffCreateSource: String, Sendable {
    case blank
    case secret
}

/// File attached to a blank handoff (`POST /api/v1/handoffs`).
public struct HandoffAttachment: Equatable, Sendable {
    public let name: String
    public let mime: String
    public let dataBase64: String
    public let size: Int

    public init(name: String, mime: String, dataBase64: String, size: Int) {
        self.name = name
        self.mime = mime
        self.dataBase64 = dataBase64
        self.size = size
    }

    public var jsonObject: [String: Any] {
        [
            "name": name,
            "mime": mime,
            "dataBase64": dataBase64,
            "size": size,
        ]
    }
}

/// Size and type limits shared with the web handoff payload contract.
public enum HandoffPayloadLimits {
    public static let maxEntries = 10
    public static let maxSecretChars = 8_192
    public static let maxTotalSecretChars = 32_768
    public static let maxAttachmentBytes = 128 * 1_024
    public static let maxTTLHours = 168
    public static let allowedExtensions: Set<String> = [
        "pem", "crt", "cer", "key", "p12", "pfx", "env", "json", "txt", "yaml", "yml", "conf", "cfg",
    ]
    public static let allowedMimes: Set<String> = [
        "application/octet-stream",
        "text/plain",
        "application/json",
        "application/x-pem-file",
        "application/x-x509-ca-cert",
        "application/pkix-cert",
        "application/pkcs12",
        "application/x-pkcs12",
        "application/yaml",
        "application/x-yaml",
        "text/yaml",
        "text/x-yaml",
    ]

    /// Reads at most maxAttachmentBytes + 1 bytes so an oversized file is rejected without loading it.
    public static func readBoundedFile(at url: URL) throws -> Data {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        return try handle.read(upToCount: maxAttachmentBytes + 1) ?? Data()
    }

    /// Drops empty values, trims keys, and enforces count and character caps.
    public static func normalizedEntries(_ entries: [[String: String]]?) throws -> [[String: String]] {
        guard let entries else { return [] }
        var normalized: [[String: String]] = []
        var total = 0
        for row in entries {
            let rawValue = row["value"] ?? ""
            let trimmedValue = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedValue.isEmpty else { continue }
            if rawValue.count > maxSecretChars {
                throw APIClientError.httpError(
                    statusCode: -1,
                    message: "Each value must be 8192 characters or fewer."
                )
            }
            total += rawValue.count
            if total > maxTotalSecretChars {
                throw APIClientError.httpError(
                    statusCode: -1,
                    message: "Combined secret text must be 32768 characters or fewer."
                )
            }
            var next: [String: String] = ["value": rawValue]
            let key = (row["key"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !key.isEmpty {
                next["key"] = key
            }
            normalized.append(next)
            if normalized.count > maxEntries {
                throw APIClientError.httpError(statusCode: -1, message: "At most 10 fields.")
            }
        }
        return normalized
    }

    /// Returns nil for a missing or whitespace secret; otherwise the original string.
    public static func validatedSecret(_ secret: String?) throws -> String? {
        guard let secret else { return nil }
        let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if secret.count > maxSecretChars {
            throw APIClientError.httpError(
                statusCode: -1,
                message: "Each value must be 8192 characters or fewer."
            )
        }
        return secret
    }

    /// Checks size, name, and extension, and coerces an unknown MIME type.
    public static func validatedAttachment(_ attachment: HandoffAttachment?) throws -> HandoffAttachment? {
        guard let attachment else { return nil }
        if attachment.size > maxAttachmentBytes || attachment.dataBase64.isEmpty {
            throw APIClientError.httpError(
                statusCode: -1,
                message: "Attachment must be 128 KB or smaller."
            )
        }
        let name = attachment.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let ext = (name as NSString).pathExtension.lowercased()
        if name.count < 1 || name.count > 255 || !allowedExtensions.contains(ext) {
            throw APIClientError.httpError(
                statusCode: -1,
                message: "That file type isn’t allowed."
            )
        }
        let mime = allowedMimes.contains(attachment.mime) ? attachment.mime : "application/octet-stream"
        return HandoffAttachment(
            name: name,
            mime: mime,
            dataBase64: attachment.dataBase64,
            size: attachment.size
        )
    }
}

/// Result of creating a handoff (metadata + optional one-time retrieve URL).
public struct CreateHandoffResult: Equatable, Sendable {
    public let handoff: Handoff
    public let retrieveToken: String?
    public let retrieveURL: URL?
    public let delivery: String?
    public let recipientMatched: Bool?
    public let emailSent: Bool?
    public let emailReason: String?

    public init(
        handoff: Handoff,
        retrieveToken: String? = nil,
        retrieveURL: URL? = nil,
        delivery: String? = nil,
        recipientMatched: Bool? = nil,
        emailSent: Bool? = nil,
        emailReason: String? = nil
    ) {
        self.handoff = handoff
        self.retrieveToken = retrieveToken
        self.retrieveURL = retrieveURL
        self.delivery = delivery
        self.recipientMatched = recipientMatched
        self.emailSent = emailSent
        self.emailReason = emailReason
    }

    /// Friendly label for UI delivery badge (`app` | `link`).
    public var deliveryBadge: String? {
        switch delivery?.lowercased() {
        case "app": return "Delivered in app"
        case "link": return "Link / email"
        default: return delivery
        }
    }
}

public enum HandoffAttention {
    public static let pendingStatus = "pending"
    public static var handoffsWebURL: URL { VaultBreakWeb.handoffsURL }

    public static func needsAttention(handoffs: [Handoff]) -> Bool {
        handoffs.contains { $0.status == pendingStatus }
    }

    public static func pendingHandoffs(from handoffs: [Handoff]) -> [Handoff] {
        handoffs.filter { $0.status == pendingStatus }
    }
}

public enum APIClientError: Error, Equatable {
    case invalidBaseURL
    case invalidSecretID
    case invalidHandoffID
    case unauthorized
    case conflict
    case httpError(statusCode: Int, message: String?)
    case decodingFailed
}
