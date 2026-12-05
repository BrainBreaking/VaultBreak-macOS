import SwiftUI

struct HandoffsListView: View {
    @ObservedObject var viewModel: ConsoleHandoffsViewModel
    @ObservedObject var lockState: VaultLockState
    @ObservedObject var secretsViewModel: ConsoleSecretsViewModel

    @State private var showCreateSheet = false

    private static let expiresFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f
    }()

    var body: some View {
        Group {
            if lockState.isLocked {
                lockedContent
            } else {
                unlockedContent
            }
        }
        .frame(minWidth: 400, minHeight: 280)
        .task(id: lockState.isLocked) {
            guard !lockState.isLocked else { return }
            await viewModel.loadHandoffs()
            await secretsViewModel.loadSecrets()
        }
        .sheet(isPresented: $showCreateSheet) {
            CreateHandoffSheet(
                viewModel: viewModel,
                secrets: secretsViewModel.secrets,
                isPresented: $showCreateSheet
            )
        }
    }

    @ViewBuilder
    private var lockedContent: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock.fill")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text("Unlock the vault to view handoffs")
                .font(.headline)
            if lockState.isUnlocking {
                ProgressView()
            } else {
                Button("Unlock") {
                    Task { await lockState.unlock() }
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    @ViewBuilder
    private var unlockedContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Handoffs")
                    .font(.title2.bold())
                Spacer()
                Button {
                    showCreateSheet = true
                } label: {
                    Label("New Handoff", systemImage: "plus")
                }
                .disabled(secretsViewModel.secrets.isEmpty || viewModel.isCreating)
                Button("Open in browser") {
                    viewModel.openHandoffsInBrowser()
                }
            }

            if let loadError = viewModel.loadError {
                Text(loadError)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let actionError = viewModel.actionError {
                Text(actionError)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            if let createError = viewModel.createError {
                Text(createError)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            if let badge = viewModel.lastCreatedDeliveryBadge {
                Label(badge, systemImage: badge.contains("app") ? "iphone" : "link")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            if let note = viewModel.lastCreatedEmailNote {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let url = viewModel.lastCreatedRetrieveURL {
                HStack(spacing: 8) {
                    Text(url.absoluteString)
                        .font(.caption)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Button("Copy link") {
                        viewModel.copyRetrieveURL()
                    }
                    Button("Dismiss") {
                        viewModel.acknowledgeCreatedHandoff()
                    }
                }
            }

            if viewModel.isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if viewModel.handoffs.isEmpty {
                Text("No handoffs")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(viewModel.handoffs) { handoff in
                    HStack(alignment: .top, spacing: 8) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(handoff.title)
                                .lineLimit(2)
                            HStack(spacing: 6) {
                                Text(handoff.status)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                if let delivery = handoff.delivery {
                                    Text("·")
                                        .foregroundStyle(.tertiary)
                                    Text(deliveryBadgeLabel(delivery))
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Text("Expires \(Self.expiresFormatter.string(from: handoff.expiresAt))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 4)
                        if viewModel.isPending(handoff) {
                            Button("Revoke") {
                                Task { await viewModel.revokeHandoff(id: handoff.id) }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .padding()
    }

    private func deliveryBadgeLabel(_ delivery: String) -> String {
        switch delivery.lowercased() {
        case "app": return "In app"
        case "link": return "Link"
        default: return delivery
        }
    }
}

private struct CreateHandoffSheet: View {
    @ObservedObject var viewModel: ConsoleHandoffsViewModel
    let secrets: [SecretMetadata]
    @Binding var isPresented: Bool

    @State private var title = ""
    @State private var selectedSecretID = ""
    @State private var recipientEmail = ""
    @State private var oneTime = true
    @State private var expiresInHours = 24
    @FocusState private var titleFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("New handoff")
                .font(.headline)

            TextField("Title", text: $title)
                .textFieldStyle(.roundedBorder)
                .focused($titleFocused)

            Picker("Secret", selection: $selectedSecretID) {
                Text("Select a secret").tag("")
                ForEach(secrets) { secret in
                    Text(secret.name).tag(secret.id)
                }
            }

            TextField("Recipient email (optional)", text: $recipientEmail)
                .textFieldStyle(.roundedBorder)
                .help("partner@example.com")

            Toggle("One-time retrieve", isOn: $oneTime)

            Stepper("Expires in \(expiresInHours) hours", value: $expiresInHours, in: 1 ... 168)

            if let createError = viewModel.createError {
                Text(createError)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button("Cancel") {
                    isPresented = false
                    viewModel.createError = nil
                }
                .keyboardShortcut(.cancelAction)
                Button("Create") {
                    Task {
                        let expiresAt = Calendar.current.date(
                            byAdding: .hour,
                            value: expiresInHours,
                            to: Date()
                        )
                        let ok = await viewModel.createHandoff(
                            title: title,
                            secretID: selectedSecretID,
                            expiresAt: expiresAt,
                            oneTime: oneTime,
                            recipientEmail: recipientEmail
                        )
                        if ok {
                            isPresented = false
                        }
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(viewModel.isCreating || selectedSecretID.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 420)
        .onAppear {
            titleFocused = true
            if selectedSecretID.isEmpty, let first = secrets.first {
                selectedSecretID = first.id
            }
        }
    }
}
