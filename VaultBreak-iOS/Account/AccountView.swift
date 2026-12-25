import SwiftUI

struct AccountView: View {
    @ObservedObject var sessionModel: AppSessionModel
    @ObservedObject var lockState: VaultLockState
    @ObservedObject var pushModel: PushRegistrationModel
    @StateObject private var viewModel: AccountViewModel
    @StateObject private var deleteAccount = DeleteAccountModel()
    @State private var confirmSignOut = false

    init(
        sessionModel: AppSessionModel,
        lockState: VaultLockState,
        pushModel: PushRegistrationModel
    ) {
        self.sessionModel = sessionModel
        self.lockState = lockState
        self.pushModel = pushModel
        _viewModel = StateObject(wrappedValue: AccountViewModel(clientFactory: {
            try sessionModel.makeAPIClient()
        }))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                BrainBreakingTheme.ink.ignoresSafeArea()
                List {
                    Section {
                        LabeledContent("Email") {
                            Text(viewModel.email ?? sessionModel.accountLabel ?? "—")
                                .foregroundStyle(BrainBreakingTheme.sand)
                        }
                        LabeledContent("Plan") {
                            Text(viewModel.plan)
                                .foregroundStyle(BrainBreakingTheme.sand)
                        }
                        if let loadError = viewModel.loadError {
                            Text(loadError).foregroundStyle(BrainBreakingTheme.accent)
                        }
                    }
                    .listRowBackground(BrainBreakingTheme.surface)

                    Section {
                        VaultLockSwitch(lockState: lockState)
                    } header: {
                        Text("Security")
                    }
                    .listRowBackground(BrainBreakingTheme.surface)

                    Section {
                        if let pushError = pushModel.lastError {
                            Text(pushError)
                                .font(.caption)
                                .foregroundStyle(BrainBreakingTheme.accent)
                        }
                        Button("Enable notifications") {
                            pushModel.requestAndRegister()
                        }
                        .foregroundStyle(BrainBreakingTheme.sand)
                    } header: {
                        Text("Push")
                    }
                    .listRowBackground(BrainBreakingTheme.surface)

                    Section {
                        Button("Manage on web") {
                            sessionModel.openManageOnWeb()
                        }
                        .foregroundStyle(BrainBreakingTheme.sand)

                        Button("Sign out", role: .destructive) {
                            confirmSignOut = true
                        }

                        Button(role: .destructive) {
                            startAccountDeletion()
                        } label: {
                            if deleteAccount.state == .authorizing || deleteAccount.state == .presenting {
                                HStack(spacing: 8) {
                                    ProgressView()
                                    Text("Deleting…")
                                }
                            } else {
                                Text("Delete account…")
                            }
                        }
                        .disabled(
                            deleteAccount.state == .authorizing || deleteAccount.state == .presenting
                        )
                        .accessibilityLabel(
                            deleteAccount.state == .authorizing || deleteAccount.state == .presenting
                                ? "Deleting…"
                                : "Delete account…"
                        )

                        if case .failed(let message) = deleteAccount.state {
                            Text(message)
                                .font(.caption)
                                .foregroundStyle(BrainBreakingTheme.accent)
                        }
                    }
                    .listRowBackground(BrainBreakingTheme.surface)
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Account")
            .task { await viewModel.load() }
            .confirmationDialog("Sign out?", isPresented: $confirmSignOut, titleVisibility: .visible) {
                Button("Sign out", role: .destructive) {
                    try? sessionModel.clearSession()
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    private func startAccountDeletion() {
        deleteAccount.start(
            authorizing: {
                let client = try sessionModel.makeAPIClient()
                return try await client.accountDeletionAuthorizationURL()
            },
            clearingSession: {
                try sessionModel.clearSession()
            }
        )
    }
}
