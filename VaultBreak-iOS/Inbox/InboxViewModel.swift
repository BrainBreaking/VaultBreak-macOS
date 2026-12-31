import Foundation

@MainActor
final class InboxViewModel: ObservableObject {
    @Published private(set) var handoffs: [InboxHandoff] = []
    @Published private(set) var loadError: String?
    @Published private(set) var isLoading = false
    @Published var actionError: String?
    @Published private(set) var isImportingID: String?
    @Published private(set) var lastImportedSecretName: String?

    private let clientFactory: () throws -> any InboxAPIClient

    init(clientFactory: @escaping () throws -> any InboxAPIClient) {
        self.clientFactory = clientFactory
    }

    func load() async {
        isLoading = true
        loadError = nil
        defer { isLoading = false }
        do {
            let client = try clientFactory()
            handoffs = try await client.listInboxHandoffs().sorted { $0.createdAt > $1.createdAt }
        } catch APIClientError.unauthorized {
            handoffs = []
            loadError = "Session expired — sign in again"
        } catch {
            handoffs = []
            loadError = error.localizedDescription
        }
    }

    func importHandoff(id: String) async -> Bool {
        guard isImportingID == nil else { return false }
        isImportingID = id
        actionError = nil
        defer { isImportingID = nil }
        do {
            let client = try clientFactory()
            let secret = try await client.importInboxHandoff(id: id)
            lastImportedSecretName = secret.name
            await load()
            return true
        } catch APIClientError.unauthorized {
            actionError = "Session expired — sign in again"
            return false
        } catch APIClientError.conflict {
            actionError = "Already imported or no longer available"
            await load()
            return false
        } catch {
            actionError = error.localizedDescription
            return false
        }
    }

    func importHandoffByToken(_ token: String) async -> Bool {
        guard isImportingID == nil else { return false }
        isImportingID = "token:\(token)"
        actionError = nil
        defer { isImportingID = nil }
        do {
            let client = try clientFactory()
            let secret = try await client.importInboxHandoffByToken(retrieveToken: token, name: nil)
            lastImportedSecretName = secret.name
            await load()
            return true
        } catch APIClientError.unauthorized {
            actionError = "Session expired — sign in again"
            return false
        } catch APIClientError.conflict {
            actionError = "Already imported or no longer available"
            await load()
            return false
        } catch {
            actionError = error.localizedDescription
            return false
        }
    }

    func handoff(id: String) -> InboxHandoff? {
        handoffs.first { $0.id == id }
    }

    func canImport(_ handoff: InboxHandoff) -> Bool {
        handoff.status == HandoffAttention.pendingStatus && handoff.importedAt == nil
    }
}
