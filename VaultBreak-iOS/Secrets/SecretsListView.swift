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
            .sheet(isPresented: $showBlankHandoff) {
                CreateHandoffSheet(viewModel: viewModel, secret: nil)
            }
            .sheet(item: $handoffSecret) { secret in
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
            Button("Unlock") {
                Task { await lockState.unlock() }
            }
            .buttonStyle(AccentButtonStyle())
            .accessibilityIdentifier("secrets.unlock")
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
                    Button("Copy") {
                        Task { await viewModel.copySecret(id: secret.id) }
                    }
                    .tint(BrainBreakingTheme.accent)
                    Button("Handoff") {
                        handoffSecret = secret
                    }
                    .tint(.orange)
                }
                .contextMenu {
                    Button("Copy") {
                        Task { await viewModel.copySecret(id: secret.id) }
                    }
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
                    Button("Save") {
                        Task {
                            if await viewModel.createSecret(name: name, value: value) {
                                dismiss()
                            }
                        }
                    }
                    .disabled(viewModel.isCreating)
                }
            }
        }
    }
}

private struct CreateHandoffSheet: View {
    @ObservedObject var viewModel: SecretsViewModel
    let secret: SecretMetadata?
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var blankSecret = ""
    @State private var recipientEmail = ""
    @State private var oneTime = true
    @State private var expiresInHours = 24

    private var isBlankMode: Bool { secret == nil }

    private var canCreate: Bool {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty, !viewModel.isCreatingHandoff else { return false }
        if isBlankMode {
            return !blankSecret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return secret != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Title", text: $title)
                if isBlankMode {
                    Section {
                        SecureField("Secret value", text: $blankSecret)
                    } header: {
                        Text("Secret value")
                    } footer: {
                        Text("Shared once — not saved to your vault.")
                            .foregroundStyle(BrainBreakingTheme.muted)
                    }
                } else if let secret {
                    Section("Stored secret") {
                        LabeledContent("Secret", value: secret.name)
                    }
                }
                TextField("Recipient email (optional)", text: $recipientEmail)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.emailAddress)
                Toggle("One-time", isOn: $oneTime)
                Stepper("Expires in \(expiresInHours) hours", value: $expiresInHours, in: 1 ... 168)
                if let badge = viewModel.lastHandoffDeliveryBadge {
                    Text(badge).foregroundStyle(BrainBreakingTheme.muted)
                }
                if let url = viewModel.lastHandoffURL {
                    ShareLink(item: url) {
                        Label("Share link", systemImage: "square.and.arrow.up")
                    }
                }
                if let handoffError = viewModel.handoffError {
                    Text(handoffError).foregroundStyle(BrainBreakingTheme.accent)
                }
            }
            .navigationTitle("New handoff")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        viewModel.acknowledgeHandoff()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        Task { await submitCreate() }
                    }
                    .disabled(!canCreate)
                }
            }
            .onAppear {
                if title.isEmpty, let secret {
                    title = secret.name
                }
            }
        }
    }

    private func submitCreate() async {
        let resolvedTitle: String = {
            let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
            return secret?.name ?? "Handoff"
        }()
        let expiresAt = Calendar.current.date(byAdding: .hour, value: expiresInHours, to: Date())
        let source: HandoffCreateSource = isBlankMode ? .blank : .secret
        _ = await viewModel.createHandoff(
            title: resolvedTitle,
            source: source,
            secretID: secret?.id,
            blankSecret: blankSecret,
            recipientEmail: recipientEmail,
            oneTime: oneTime,
            expiresAt: expiresAt
        )
    }
}
