import Foundation

public struct DeviceCodeResponse: Codable, Equatable, Sendable {
    public var deviceCode: String
    public var userCode: String
    public var verificationUri: String
    public var verificationUriComplete: String?
    public var interval: Int
    public var expiresIn: Int

    public init(
        deviceCode: String,
        userCode: String,
        verificationUri: String,
        verificationUriComplete: String? = nil,
        interval: Int,
        expiresIn: Int
    ) {
        self.deviceCode = deviceCode
        self.userCode = userCode
        self.verificationUri = verificationUri
        self.verificationUriComplete = verificationUriComplete
        self.interval = interval
        self.expiresIn = expiresIn
    }
}

public struct DeviceTokenResponse: Codable, Equatable, Sendable {
    public var accessToken: String
    public var tokenType: String

    public init(accessToken: String, tokenType: String) {
        self.accessToken = accessToken
        self.tokenType = tokenType
    }
}

public enum DeviceAuthError: Error, Equatable {
    case authorizationPending
    case slowDown
    case accessDenied
    case expired
    case invalidGrant
    case invalidResponse
    case http(status: Int, message: String?)
}
