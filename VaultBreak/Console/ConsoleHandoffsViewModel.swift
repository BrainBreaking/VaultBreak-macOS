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
    @Published private(set) var revokingIDs: Set<String> = []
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
        recipientEmail: String,
        message: String = "",
        entries: [[String: String]]? = nil,
        attachment: HandoffAttachment? = nil
    ) async -> Bool {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else {
            createError = "Title is required."
            return false
        }

        let kitSource: HandoffCreateSource
        let kitSecretID: String?
        let kitSecret: String?
        let kitEntries: [[String: String]]?
        let kitAttachment: HandoffAttachment?

        switch mode {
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
                    createError = "Enter a secret value."
                    return false
                } else {
                    kitEntries = nil
                    kitSecret = nil
                }
            } catch let error as APIClientError {
                createError = Self.message(for: error)
                return false
            } catch {
                createError = "Couldn’t create the handoff."
                return false
            }
        case .secret:
            let trimmedSecret = secretID.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedSecret.isEmpty else {
                createError = "Select a secret."
                return false
            }
            kitSource = .secret
            kitSecretID = trimmedSecret
            kitSecret = nil
            kitEntries = nil
            kitAttachment = nil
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
                entries: kitEntries,
                expiresAt: expiresAt,
                oneTime: oneTime,
                recipientEmail: emailToSend,
                message: message,
                attachment: kitAttachment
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
        } catch let error as APIClientError {
            createError = Self.message(for: error)
            return false
        } catch {
            createError = error.localizedDescription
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

    func acknowledgeCreatedHandoff() {
        lastCreatedRetrieveURL = nil
        lastCreatedEmailNote = nil
        lastCreatedDeliveryBadge = nil
        createError = nil
    }

    func revokeHandoff(id: String) async {
        guard !revokingIDs.contains(id) else { return }
        guard let client = clientFactory() else {
            actionError = "Not signed in"
            return
        }
        revokingIDs.insert(id)
        defer { revokingIDs.remove(id) }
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
