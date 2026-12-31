import Foundation

@MainActor
final class SecretsViewModel: ObservableObject {
    @Published private(set) var secrets: [SecretMetadata] = []
    @Published var searchText = ""
    @Published private(set) var isLoading = false
    @Published private(set) var loadError: String?
    @Published private(set) var actionError: String?
    @Published private(set) var copiedSecretID: String?
    @Published private(set) var copyingSecretID: String? = nil
    @Published var createError: String?
    @Published private(set) var isCreating = false

    @Published var handoffError: String?
    @Published private(set) var isCreatingHandoff = false
    @Published private(set) var lastHandoffURL: URL?
    @Published private(set) var lastHandoffDeliveryBadge: String?

    private let secretsFactory: () throws -> any SecretsAPIClient
    private let handoffsFactory: () throws -> any HandoffsAPIClient
    private let clipboard: ClipboardClearService
    private var copiedIndicatorTask: Task<Void, Never>?

    var filteredSecrets: [SecretMetadata] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return secrets }
        return secrets.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    init(
        secretsFactory: @escaping () throws -> any SecretsAPIClient,
        handoffsFactory: @escaping () throws -> any HandoffsAPIClient,
        clipboard: ClipboardClearService = ClipboardClearService()
    ) {
        self.secretsFactory = secretsFactory
        self.handoffsFactory = handoffsFactory
        self.clipboard = clipboard
    }

    convenience init(
        clientFactory: @escaping () throws -> APIClient,
        clipboard: ClipboardClearService = ClipboardClearService()
    ) {
        self.init(
            secretsFactory: { try clientFactory() },
            handoffsFactory: { try clientFactory() },
            clipboard: clipboard
        )
    }

    func load() async {
        isLoading = true
        loadError = nil
        defer { isLoading = false }
        do {
            let client = try secretsFactory()
            secrets = try await client.listSecrets()
        } catch APIClientError.unauthorized {
            secrets = []
            loadError = "Session expired — sign in again"
        } catch {
            secrets = []
            loadError = "Could not load secrets"
        }
    }

    func clearLoaded() {
        secrets = []
        searchText = ""
        loadError = nil
        actionError = nil
        copiedSecretID = nil
        copyingSecretID = nil
    }

    func copySecret(id: String) async {
        guard copyingSecretID == nil else { return }
        actionError = nil
        copiedIndicatorTask?.cancel()
        copyingSecretID = id
        defer { copyingSecretID = nil }
        do {
            let client = try secretsFactory()
            let secret = try await client.getSecret(id: id)
            clipboard.copyWithTimedClear(secret.value)
            copiedSecretID = id
            copiedIndicatorTask = Task {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                if !Task.isCancelled, copiedSecretID == id {
                    copiedSecretID = nil
                }
            }
        } catch APIClientError.unauthorized {
            actionError = "Session expired — sign in again"
        } catch {
            actionError = "Copy failed"
        }
    }

    func createSecret(name: String, value: String) async -> Bool {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            createError = "Name is required."
            return false
        }
        guard !value.isEmpty else {
            createError = "Value is required."
            return false
        }
        isCreating = true
        createError = nil
        defer { isCreating = false }
        do {
            let client = try secretsFactory()
            _ = try await client.createSecret(name: trimmedName, value: value)
            await load()
            return true
        } catch APIClientError.unauthorized {
            createError = "Session expired — sign in again"
            return false
        } catch {
            createError = error.localizedDescription
            return false
        }
    }

    func createHandoff(
        title: String,
        source: HandoffCreateSource,
        secretID: String?,
        blankSecret: String,
        recipientEmail: String?,
        oneTime: Bool,
        expiresAt: Date? = nil,
        message: String = "",
        entries: [[String: String]]? = nil,
        attachment: HandoffAttachment? = nil
    ) async -> Bool {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else {
            handoffError = "Title is required."
            return false
        }

        let kitSource: HandoffCreateSource
        let kitSecretID: String?
        let kitSecret: String?
        let kitEntries: [[String: String]]?
        let kitAttachment: HandoffAttachment?

        switch source {
        case .blank:
            do {
                let normalized = try HandoffPayloadLimits.normalizedEntries(entries)
                let checkedAttachment = try HandoffPayloadLimits.validatedAttachment(attachment)
                let checkedSecret = try HandoffPayloadLimits.validatedSecret(blankSecret)
                kitSource = .blank
                kitSecretID = nil
                kitAttachment = checkedAttachment
                if !normalized.isEmpty {
                    kitEntries = normalized
                    kitSecret = nil
                } else if let checkedSecret {
                    kitEntries = nil
                    kitSecret = checkedSecret
                } else if checkedAttachment == nil {
                    handoffError = "Enter a secret value."
                    return false
                } else {
                    kitEntries = nil
                    kitSecret = nil
                }
            } catch let error as APIClientError {
                handoffError = Self.message(for: error)
                return false
            } catch {
                handoffError = "Couldn’t create the handoff."
                return false
            }
        case .secret:
            let trimmedSecret = secretID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !trimmedSecret.isEmpty else {
                handoffError = "Select a secret."
                return false
            }
            kitSource = .secret
            kitSecretID = trimmedSecret
            kitSecret = nil
            kitEntries = nil
            kitAttachment = nil
        }

        let trimmedEmail = recipientEmail?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !trimmedEmail.isEmpty, !Self.isValidEmail(trimmedEmail) {
            handoffError = "Enter a valid recipient email or leave blank."
            return false
        }

        isCreatingHandoff = true
        handoffError = nil
        defer { isCreatingHandoff = false }

        do {
            let client = try handoffsFactory()
            let result = try await client.createHandoff(
                title: trimmedTitle,
                source: kitSource,
                secretID: kitSecretID,
                secret: kitSecret,
                entries: kitEntries,
                expiresAt: expiresAt,
                oneTime: oneTime,
                recipientEmail: trimmedEmail.isEmpty ? nil : trimmedEmail,
                message: message,
                attachment: kitAttachment
            )
            lastHandoffURL = result.retrieveURL
            lastHandoffDeliveryBadge = result.deliveryBadge
            return true
        } catch let error as APIClientError {
            handoffError = Self.message(for: error)
            return false
        } catch {
            handoffError = error.localizedDescription
            return false
        }
    }

    private static func message(for error: APIClientError) -> String {
        switch error {
        case .unauthorized:
            return "Session expired — sign in again"
        case let .httpError(_, message):
            return message ?? "Couldn’t create the handoff."
        default:
            return "Couldn’t create the handoff."
        }
    }

    private static func isValidEmail(_ email: String) -> Bool {
        let pattern = #"^[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$"#
        return email.range(of: pattern, options: .regularExpression) != nil
    }

    func acknowledgeHandoff() {
        lastHandoffURL = nil
        lastHandoffDeliveryBadge = nil
        handoffError = nil
    }
}
