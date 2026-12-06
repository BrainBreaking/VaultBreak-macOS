import AppKit
import Foundation

@MainActor
final class ConsoleHandoffsViewModel: ObservableObject {
    @Published private(set) var handoffs: [Handoff] = []
    @Published private(set) var loadError: String?
    @Published private(set) var isLoading = false
    @Published var actionError: String?
    @Published var createError: String?
    @Published private(set) var isCreating = false
    @Published private(set) var lastCreatedRetrieveURL: URL?
    @Published private(set) var lastCreatedEmailNote: String?
    @Published private(set) var lastCreatedDeliveryBadge: String?

    private let clientFactory: () -> (any HandoffsAPIClient)?

    init(clientFactory: @escaping () -> (any HandoffsAPIClient)?) {
        self.clientFactory = clientFactory
    }

    func loadHandoffs() async {
        guard let client = clientFactory() else {
            loadError = "Not signed in"
            handoffs = []
            return
        }
        isLoading = true
        loadError = nil
        defer { isLoading = false }
        do {
            let list = try await client.listHandoffs()
            handoffs = list.sorted { $0.expiresAt < $1.expiresAt }
        } catch APIClientError.unauthorized {
            loadError = "Session expired — sign in again"
            handoffs = []
        } catch {
            loadError = error.localizedDescription
        }
    }

    func createHandoff(
        title: String,
        mode: SheetSourceMode,
        secretID: String,
        blankSecret: String,
        expiresAt: Date?,
        oneTime: Bool,
        recipientEmail: String
    ) async -> Bool {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else {
            createError = "Title is required."
            return false
        }

        let kitSource: HandoffCreateSource
        let kitSecretID: String?
        let kitSecret: String?

        switch mode {
        case .blank:
            let value = blankSecret.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty else {
                createError = "Enter a secret value."
                return false
            }
            kitSource = .blank
            kitSecretID = nil
            kitSecret = blankSecret
        case .secret:
            let trimmedSecret = secretID.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedSecret.isEmpty else {
                createError = "Select a secret."
                return false
            }
            kitSource = .secret
            kitSecretID = trimmedSecret
            kitSecret = nil
        }

        let trimmedEmail = recipientEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        let emailToSend: String?
        if trimmedEmail.isEmpty {
            emailToSend = nil
        } else if Self.isValidEmail(trimmedEmail) {
            emailToSend = trimmedEmail
        } else {
            createError = "Enter a valid email address."
            return false
        }

        guard let client = clientFactory() else {
            createError = "Sign in to create a handoff."
            return false
        }

        isCreating = true
        createError = nil
        defer { isCreating = false }
        do {
            let result = try await client.createHandoff(
                title: trimmedTitle,
                source: kitSource,
                secretID: kitSecretID,
                secret: kitSecret,
                entries: nil,
                expiresAt: expiresAt,
                oneTime: oneTime,
                recipientEmail: emailToSend,
                message: nil
            )
            lastCreatedRetrieveURL = result.retrieveURL
            lastCreatedDeliveryBadge = result.deliveryBadge
            lastCreatedEmailNote = Self.emailNote(
                recipientEmail: emailToSend,
                emailSent: result.emailSent,
                emailReason: result.emailReason,
                delivery: result.delivery
            )
            await loadHandoffs()
            return true
        } catch APIClientError.unauthorized {
            createError = "Session expired — sign in again"
            return false
        } catch {
            createError = error.localizedDescription
            return false
        }
    }

    func acknowledgeCreatedHandoff() {
        lastCreatedRetrieveURL = nil
        lastCreatedEmailNote = nil
        lastCreatedDeliveryBadge = nil
        createError = nil
    }

    func revokeHandoff(id: String) async {
        guard let client = clientFactory() else {
            actionError = "Not signed in"
            return
        }
        actionError = nil
        do {
            _ = try await client.revokeHandoff(id: id)
            await loadHandoffs()
        } catch APIClientError.unauthorized {
            actionError = "Session expired — sign in again"
        } catch {
            actionError = "Revoke failed"
        }
    }

    func openHandoffsInBrowser() {
        NSWorkspace.shared.open(HandoffAttention.handoffsWebURL)
    }

    func isPending(_ handoff: Handoff) -> Bool {
        handoff.status == HandoffAttention.pendingStatus
    }

    func copyRetrieveURL() {
        guard let url = lastCreatedRetrieveURL else { return }
        SystemPasteboard().setString(url.absoluteString)
    }

    private static func isValidEmail(_ value: String) -> Bool {
        let parts = value.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2,
              !parts[0].isEmpty,
              parts[1].contains("."),
              !parts[1].hasPrefix("."),
              !parts[1].hasSuffix(".")
        else {
            return false
        }
        return true
    }

    private static func emailNote(
        recipientEmail: String?,
        emailSent: Bool?,
        emailReason: String?,
        delivery: String?
    ) -> String? {
        guard let recipientEmail else { return nil }
        if emailSent == true {
            return "Link emailed to \(recipientEmail)."
        }
        // App delivery intentionally skips link email — badge covers that case.
        if delivery?.lowercased() == "app" {
            return nil
        }
        if emailSent == false {
            let reason = emailReason?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if reason.isEmpty {
                return "Couldn’t email \(recipientEmail)"
            }
            return "Couldn’t email \(recipientEmail): \(reason)"
        }
        return nil
    }
}
