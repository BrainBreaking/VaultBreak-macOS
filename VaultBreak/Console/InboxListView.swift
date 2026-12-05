import SwiftUI

struct InboxListView: View {
    @ObservedObject var viewModel: ConsoleInboxViewModel
    @ObservedObject var lockState: VaultLockState
    @ObservedObject var navigation: ConsoleNavigationModel
    @State private var detailPresentation: InboxDetailPresentation?
    /// Prevents infinite reload when pending handoff id is absent from server after one refresh.
    @State private var pendingIDRefreshAttempted: String?

    private static let dateFormatter: DateFormatter = {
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
            await viewModel.loadInbox()
            consumePendingRouting()
        }
        .onChange(of: lockState.isLocked) { locked in
            if !locked {
                Task {
                    await viewModel.loadInbox()
                    consumePendingRouting()
                }
            }
        }
        .onChange(of: navigation.pendingHandoffToken) { _ in
            consumePendingRouting()
        }
        .onChange(of: navigation.pendingHandoffID) { newID in
            if newID != pendingIDRefreshAttempted {
                pendingIDRefreshAttempted = nil
            }
            consumePendingRouting()
        }
        .onChange(of: viewModel.handoffs.map(\.id)) { _ in
            consumePendingRouting()
        }
        .sheet(item: $detailPresentation) { presentation in
            InboxDetailView(viewModel: viewModel, presentation: presentation) {
                navigation.clearPendingHandoff()
            }
        }
    }

    private func consumePendingRouting() {
        guard !lockState.isLocked else { return }
        if let token = navigation.pendingHandoffToken {
            detailPresentation = .token(token)
            navigation.clearPendingHandoff()
            pendingIDRefreshAttempted = nil
            return
        }
        guard let id = navigation.pendingHandoffID else {
            pendingIDRefreshAttempted = nil
            return
        }
        let handoff = viewModel.handoff(id: id)
        let routeAction = InboxPendingRouting.actionForPendingHandoffID(
            handoffFound: handoff != nil,
            isLoading: viewModel.isLoading,
            refreshAlreadyAttempted: pendingIDRefreshAttempted == id
        )
        switch routeAction {
        case .present:
            guard let handoff else { return }
            detailPresentation = .handoff(handoff)
            navigation.clearPendingHandoff()
            pendingIDRefreshAttempted = nil
        case .waitForLoad:
            break
        case .refreshInbox:
            pendingIDRefreshAttempted = id
            Task {
                await viewModel.loadInbox()
                consumePendingRouting()
            }
        case .abandonRoute:
            navigation.clearPendingHandoff()
            pendingIDRefreshAttempted = nil
        }
    }

    @ViewBuilder
    private var lockedContent: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock.fill")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text("Unlock the vault to view inbox")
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
                Text("Inbox")
                    .font(.title2.bold())
                Spacer()
                Button("Refresh") {
                    Task { await viewModel.loadInbox() }
                }
                .disabled(viewModel.isLoading)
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
            if let name = viewModel.lastImportedSecretName {
                Text("Imported as “\(name)”")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if viewModel.isLoading && viewModel.handoffs.isEmpty {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if viewModel.handoffs.isEmpty {
                Text("No incoming handoffs")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(viewModel.handoffs) { handoff in
                    HStack(alignment: .top, spacing: 8) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(handoff.title)
                                .lineLimit(2)
                            if let from = handoff.createdByEmail {
                                Text("From \(from)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            HStack(spacing: 6) {
                                Text(handoff.status)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                if let delivery = handoff.delivery {
                                    Text("· \(delivery)")
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            Text("Received \(Self.dateFormatter.string(from: handoff.createdAt))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 4)
                        if viewModel.canImport(handoff) {
                            Button("Import") {
                                Task { _ = await viewModel.importHandoff(id: handoff.id) }
                            }
                            .disabled(viewModel.isImportingID == handoff.id)
                        } else if handoff.importedAt != nil || handoff.status == "imported" {
                            Text("Imported")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        detailPresentation = .handoff(handoff)
                    }
                }
            }
        }
        .padding()
    }
}