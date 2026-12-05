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
