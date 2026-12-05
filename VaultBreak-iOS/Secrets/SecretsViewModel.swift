import Foundation

@MainActor
final class SecretsViewModel: ObservableObject {
    @Published private(set) var secrets: [SecretMetadata] = []
    @Published var searchText = ""
    @Published private(set) var isLoading = false
    @Published private(set) var loadError: String?
    @Published private(set) var actionError: String?
    @Published private(set) var copiedSecretID: String?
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
    }

    func copySecret(id: String) async {
        actionError = nil
        copiedIndicatorTask?.cancel()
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
        secretID: String,
        recipientEmail: String?,
        oneTime: Bool
    ) async -> Bool {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else {
            handoffError = "Title is required."
            return false
        }
        let email = recipientEmail?.trimmingCharacters(in: .whitespacesAndNewlines)
        isCreatingHandoff = true
        handoffError = nil
        defer { isCreatingHandoff = false }
        do {
            let client = try handoffsFactory()
            let result = try await client.createHandoff(
                title: trimmedTitle,
                secretID: secretID,
                expiresAt: nil,
                oneTime: oneTime,
                recipientEmail: (email?.isEmpty == false) ? email : nil
            )
            lastHandoffURL = result.retrieveURL
            lastHandoffDeliveryBadge = result.deliveryBadge
            return true
        } catch APIClientError.unauthorized {
            handoffError = "Session expired — sign in again"
            return false
        } catch {
            handoffError = error.localizedDescription
            return false
        }
    }

    func acknowledgeHandoff() {
        lastHandoffURL = nil
        lastHandoffDeliveryBadge = nil
        handoffError = nil
    }
}
