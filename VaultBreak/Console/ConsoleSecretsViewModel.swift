import Foundation

@MainActor
final class ConsoleSecretsViewModel: ObservableObject {
    @Published private(set) var secrets: [SecretMetadata] = []
    @Published var searchText: String = ""
    @Published private(set) var loadError: String?
    @Published private(set) var isLoading = false
    @Published var actionError: String?
    @Published private(set) var copyError: String?
    @Published private(set) var copiedSecretID: String?
    @Published private(set) var copyingSecretID: String? = nil
    @Published var isSaving = false

    private let clientFactory: () -> SecretsAPIClient?
    private let clipboard: ClipboardClearService
    private var copiedIndicatorTask: Task<Void, Never>?

    var filteredSecrets: [SecretMetadata] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return secrets }
        return secrets.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    init(
        clientFactory: @escaping () -> SecretsAPIClient?,
        clipboard: ClipboardClearService = ClipboardClearService()
    ) {
        self.clientFactory = clientFactory
        self.clipboard = clipboard
    }

    func loadSecrets() async {
        guard let client = clientFactory() else {
            loadError = "Not signed in"
            secrets = []
            return
        }
        isLoading = true
        loadError = nil
        defer { isLoading = false }
        do {
            secrets = try await client.listSecrets()
        } catch APIClientError.unauthorized {
            loadError = "Session expired — sign in again"
            secrets = []
        } catch {
            loadError = error.localizedDescription
        }
    }

    func createSecret(name: String, value: String) async -> Bool {
        guard let client = clientFactory() else {
            actionError = "Not signed in"
            return false
        }
        isSaving = true
        actionError = nil
        defer { isSaving = false }
        do {
            _ = try await client.createSecret(name: name, value: value)
            await loadSecrets()
            return true
        } catch APIClientError.conflict {
            actionError = "A secret with that name already exists"
            return false
        } catch APIClientError.unauthorized {
            actionError = "Session expired — sign in again"
            return false
        } catch {
            actionError = error.localizedDescription
            return false
        }
    }

    func updateSecret(id: String, value: String) async -> Bool {
        guard let client = clientFactory() else {
            actionError = "Not signed in"
            return false
        }
        isSaving = true
        actionError = nil
        defer { isSaving = false }
        do {
            _ = try await client.updateSecret(id: id, value: value)
            await loadSecrets()
            return true
        } catch APIClientError.unauthorized {
            actionError = "Session expired — sign in again"
            return false
        } catch {
            actionError = error.localizedDescription
            return false
        }
    }

    func deleteSecret(id: String) async -> Bool {
        guard let client = clientFactory() else {
            actionError = "Not signed in"
            return false
        }
        isSaving = true
        actionError = nil
        defer { isSaving = false }
        do {
            try await client.deleteSecret(id: id)
            await loadSecrets()
            return true
        } catch APIClientError.unauthorized {
            actionError = "Session expired — sign in again"
            return false
        } catch {
            actionError = error.localizedDescription
            return false
        }
    }

    func copySecret(id: String) async {
        guard copyingSecretID == nil else { return }
        copyError = nil
        copiedIndicatorTask?.cancel()

        guard let client = clientFactory() else {
            copyError = "Not signed in"
            return
        }

        copyingSecretID = id
        defer { copyingSecretID = nil }

        do {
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
            copyError = "Session expired — sign in again"
        } catch {
            copyError = "Copy failed"
        }
    }
}
