import Foundation

@MainActor
final class AccountViewModel: ObservableObject {
    @Published private(set) var email: String?
    @Published private(set) var plan: String = "Free"
    @Published private(set) var loadError: String?
    @Published private(set) var isLoading = false

    private let clientFactory: () throws -> APIClient

    init(clientFactory: @escaping () throws -> APIClient) {
        self.clientFactory = clientFactory
    }

    func load() async {
        isLoading = true
        loadError = nil
        defer { isLoading = false }
        do {
            let client = try clientFactory()
            let who = try await client.whoAmI()
            email = who.email
            let raw = who.plan?.trimmingCharacters(in: .whitespacesAndNewlines)
            if let raw, !raw.isEmpty {
                plan = raw.localizedCapitalized
            } else {
                plan = "Free"
            }
        } catch APIClientError.unauthorized {
            loadError = "Session expired — sign in again"
        } catch {
            loadError = "Could not load account"
            plan = "Free"
        }
    }
}
