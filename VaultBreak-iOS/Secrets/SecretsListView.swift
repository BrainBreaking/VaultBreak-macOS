import SwiftUI

struct SecretsListView: View {
    @ObservedObject var lockState: VaultLockState
    @StateObject private var viewModel: SecretsViewModel
    @State private var showCreate = false
    @State private var showBlankHandoff = false
    @State private var handoffSecret: SecretMetadata?

    init(sessionModel: AppSessionModel, lockState: VaultLockState) {
        self.lockState = lockState
        _viewModel = StateObject(wrappedValue: SecretsViewModel(clientFactory: {
            try sessionModel.makeAPIClient()
        }))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                BrainBreakingTheme.ink.ignoresSafeArea()
                Group {
                    if lockState.isLocked {
                        lockedPlaceholder
                    } else {
                        listContent
                    }
                }
            }
            .navigationTitle("Secrets")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            showCreate = true
                        } label: {
                            Label("New secret", systemImage: "key.fill")
                        }
                        Button {
                            showBlankHandoff = true
                        } label: {
                            Label("New handoff", systemImage: "paperplane.fill")
                        }
                    } label: {
                        Image(systemName: "plus")
                    }
                    .disabled(lockState.isLocked)
                    .tint(BrainBreakingTheme.accent)
                    .accessibilityLabel("Add")
                }
            }
            .searchable(text: $viewModel.searchText, prompt: "Search secrets")
            .sheet(isPresented: $showCreate) {
                CreateSecretSheet(viewModel: viewModel)
            }
            .sheet(isPresented: $showBlankHandoff, onDismiss: {
                viewModel.acknowledgeHandoff()
            }) {
                CreateHandoffSheet(viewModel: viewModel, secret: nil)
            }
            .sheet(item: $handoffSecret, onDismiss: {
                viewModel.acknowledgeHandoff()
            }) { secret in
                CreateHandoffSheet(viewModel: viewModel, secret: secret)
            }
            .task {
                if !lockState.isLocked {
                    await viewModel.load()
                }
            }
            .onChange(of: lockState.isLocked) { _, locked in
                if locked {
                    viewModel.clearLoaded()
                } else {
                    Task { await viewModel.load() }
                }
            }
        }
    }

    private var lockedPlaceholder: some View {
        VStack(spacing: 12) {
            Text("Vault locked")
                .font(.title3.weight(.semibold))
                .foregroundStyle(BrainBreakingTheme.sand)
                .accessibilityIdentifier("secrets.locked")
            Text("Unlock with Face ID to view secrets.")
                .foregroundStyle(BrainBreakingTheme.muted)
            Button {
                Task { await lockState.unlock() }
            } label: {
                if lockState.isUnlocking {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("Unlocking…")
                    }
                } else {
                    Text("Unlock")
                }
            }
            .buttonStyle(AccentButtonStyle())
            .disabled(lockState.isUnlocking)
            .accessibilityIdentifier("secrets.unlock")
            .accessibilityLabel(lockState.isUnlocking ? "Unlocking vault" : "Unlock")
        }
        .accessibilityElement(children: .contain)
    }

    private var listContent: some View {
        List {
            if let loadError = viewModel.loadError {
                Text(loadError).foregroundStyle(BrainBreakingTheme.accent)
            }
            if let actionError = viewModel.actionError {
                Text(actionError).foregroundStyle(BrainBreakingTheme.accent)
            }
            if viewModel.isLoading && viewModel.secrets.isEmpty {
                ProgressView()
                    .tint(BrainBreakingTheme.accent)
                    .frame(maxWidth: .infinity)
            }
            ForEach(viewModel.filteredSecrets, id: \.id) { secret in
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(secret.name)
                            .foregroundStyle(BrainBreakingTheme.sand)
                        Text(secret.id)
                            .font(.caption2.monospaced())
                            .foregroundStyle(BrainBreakingTheme.muted)
                            .lineLimit(1)
                    }
                    Spacer()
                    if viewModel.copiedSecretID == secret.id {
                        Text("Copied")
                            .font(.caption)
                            .foregroundStyle(BrainBreakingTheme.muted)
                    }
                }
                .listRowBackground(BrainBreakingTheme.surface)
                .swipeActions(edge: .trailing) {
                    Button(viewModel.copyingSecretID == secret.id ? "Copying…" : "Copy") {
                        Task { await viewModel.copySecret(id: secret.id) }
                    }
                    .tint(BrainBreakingTheme.accent)
                    .disabled(viewModel.copyingSecretID == secret.id)
                    Button("Handoff") {
                        handoffSecret = secret
                    }
                    .tint(.orange)
                }
                .contextMenu {
                    Button(viewModel.copyingSecretID == secret.id ? "Copying…" : "Copy") {
                        Task { await viewModel.copySecret(id: secret.id) }
                    }
                    .disabled(viewModel.copyingSecretID == secret.id)
                    Button("Handoff…") {
                        handoffSecret = secret
                    }
                }
            }
        }
        .accessibilityIdentifier("secrets.list")
        .scrollContentBackground(.hidden)
        .refreshable { await viewModel.load() }
    }
}

private struct CreateSecretSheet: View {
    @ObservedObject var viewModel: SecretsViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var value = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                SecureField("Value", text: $value)
                if let createError = viewModel.createError {
                    Text(createError).foregroundStyle(BrainBreakingTheme.accent)
                }
            }
            .navigationTitle("New secret")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task {
                            if await viewModel.createSecret(name: name, value: value) {
                                dismiss()
                            }
                        }
                    } label: {
                        if viewModel.isCreating {
                            HStack(spacing: 6) {
                                ProgressView()
                                Text("Saving…")
                            }
                        } else {
                            Text("Save")
                        }
                    }
                    .disabled(viewModel.isCreating)
                    .accessibilityLabel(viewModel.isCreating ? "Saving…" : "Save")
                }
            }
        }
    }
}
