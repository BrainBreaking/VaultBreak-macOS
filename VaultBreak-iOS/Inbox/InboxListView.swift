import SwiftUI

struct InboxListView: View {
    @ObservedObject var lockState: VaultLockState
    @ObservedObject var navigation: AppNavigationModel
    @StateObject private var viewModel: InboxViewModel
    @State private var detailPresentation: InboxDetailPresentation?
    /// Prevents infinite reload when pending handoff id is absent from server after one refresh.
    @State private var pendingIDRefreshAttempted: String?

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    init(sessionModel: AppSessionModel, lockState: VaultLockState, navigation: AppNavigationModel) {
        self.lockState = lockState
        self.navigation = navigation
        _viewModel = StateObject(wrappedValue: InboxViewModel(clientFactory: {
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
            .navigationTitle("Inbox")
            .task {
                if !lockState.isLocked {
                    await viewModel.load()
                    consumePendingRouting()
                }
            }
            .onChange(of: lockState.isLocked) { _, locked in
                if !locked {
                    Task {
                        await viewModel.load()
                        consumePendingRouting()
                    }
                }
            }
            .onChange(of: navigation.pendingHandoffToken) { _, _ in
                consumePendingRouting()
            }
            .onChange(of: navigation.pendingHandoffID) { _, newID in
                if newID != pendingIDRefreshAttempted {
                    pendingIDRefreshAttempted = nil
                }
                consumePendingRouting()
            }
            .onChange(of: viewModel.handoffs.map(\.id)) { _, _ in
                consumePendingRouting()
            }
            .sheet(item: $detailPresentation) { presentation in
                InboxDetailView(viewModel: viewModel, presentation: presentation) {
                    navigation.clearPendingHandoff()
                }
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
                await viewModel.load()
                consumePendingRouting()
            }
        case .abandonRoute:
            navigation.clearPendingHandoff()
            pendingIDRefreshAttempted = nil
        }
    }

    private var lockedPlaceholder: some View {
        VStack(spacing: 12) {
            Text("Vault locked")
                .font(.title3.weight(.semibold))
                .foregroundStyle(BrainBreakingTheme.sand)
            Text("Unlock with Face ID to view inbox.")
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
            .accessibilityLabel(lockState.isUnlocking ? "Unlocking vault" : "Unlock")
        }
    }

    private var listContent: some View {
        List {
            if let loadError = viewModel.loadError {
                Text(loadError).foregroundStyle(BrainBreakingTheme.accent)
            }
            if let actionError = viewModel.actionError {
                Text(actionError).foregroundStyle(BrainBreakingTheme.accent)
            }
            if let name = viewModel.lastImportedSecretName {
                Text("Imported as “\(name)”")
                    .font(.caption)
                    .foregroundStyle(BrainBreakingTheme.muted)
            }
            if viewModel.isLoading && viewModel.handoffs.isEmpty {
                ProgressView()
                    .tint(BrainBreakingTheme.accent)
                    .frame(maxWidth: .infinity)
            } else if viewModel.handoffs.isEmpty {
                Text("No incoming handoffs")
                    .foregroundStyle(BrainBreakingTheme.muted)
            } else {
                ForEach(viewModel.handoffs) { handoff in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(handoff.title)
                            .foregroundStyle(BrainBreakingTheme.sand)
                        if let from = handoff.createdByEmail {
                            Text("From \(from)")
                                .font(.caption)
                                .foregroundStyle(BrainBreakingTheme.muted)
                        }
                        HStack(spacing: 8) {
                            Text(handoff.status)
                                .font(.caption)
                                .foregroundStyle(BrainBreakingTheme.muted)
                            if let delivery = handoff.delivery {
                                Text("· \(delivery)")
                                    .font(.caption2)
                                    .foregroundStyle(BrainBreakingTheme.muted)
                            }
                            Spacer()
                            if viewModel.canImport(handoff) {
                                Button {
                                    Task { _ = await viewModel.importHandoff(id: handoff.id) }
                                } label: {
                                    if viewModel.isImportingID == handoff.id {
                                        HStack(spacing: 6) {
                                            ProgressView()
                                            Text("Importing…")
                                        }
                                    } else {
                                        Text("Import")
                                    }
                                }
                                .tint(BrainBreakingTheme.accent)
                                .disabled(viewModel.isImportingID == handoff.id)
                                .accessibilityLabel(
                                    viewModel.isImportingID == handoff.id ? "Importing…" : "Import"
                                )
                            } else if handoff.importedAt != nil || handoff.status == "imported" {
                                Text("Imported")
                                    .font(.caption)
                                    .foregroundStyle(BrainBreakingTheme.muted)
                            }
                        }
                        Text("Received \(Self.dateFormatter.string(from: handoff.createdAt))")
                            .font(.caption2)
                            .foregroundStyle(BrainBreakingTheme.muted)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        detailPresentation = .handoff(handoff)
                    }
                    .listRowBackground(BrainBreakingTheme.surface)
                }
            }
        }
        .accessibilityIdentifier("inbox.list")
        .scrollContentBackground(.hidden)
        .refreshable { await viewModel.load() }
    }
}
