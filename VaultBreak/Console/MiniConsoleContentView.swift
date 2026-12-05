import SwiftUI

struct MiniConsoleContentView: View {
    @ObservedObject var sessionModel: AppSessionModel
    @ObservedObject var lockState: VaultLockState
    @ObservedObject var navigation: ConsoleNavigationModel
    @ObservedObject var secretsViewModel: ConsoleSecretsViewModel
    @ObservedObject var handoffsViewModel: ConsoleHandoffsViewModel
    @ObservedObject var inboxViewModel: ConsoleInboxViewModel

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $navigation.selectedTab) {
                SecretsListView(viewModel: secretsViewModel, lockState: lockState)
                    .tabItem {
                        Label("Secrets", systemImage: "key")
                    }
                    .tag(ConsoleNavigationModel.Tab.secrets)
                HandoffsListView(
                    viewModel: handoffsViewModel,
                    lockState: lockState,
                    secretsViewModel: secretsViewModel
                )
                .tabItem {
                    Label("Handoffs", systemImage: "arrow.left.arrow.right")
                }
                .tag(ConsoleNavigationModel.Tab.handoffs)
                InboxListView(
                    viewModel: inboxViewModel,
                    lockState: lockState,
                    navigation: navigation
                )
                .tabItem {
                    Label("Inbox", systemImage: "tray")
                }
                .tag(ConsoleNavigationModel.Tab.inbox)
            }
            statusStrip
        }
    }

    private var statusStrip: some View {
        HStack(spacing: 12) {
            Text(SessionDisplay.consoleEmail(from: sessionModel.session))
                .lineLimit(1)
                .truncationMode(.middle)
            Text("·")
                .foregroundStyle(.secondary)
            Text(apiHostLabel)
                .lineLimit(1)
                .truncationMode(.middle)
            Text("·")
                .foregroundStyle(.secondary)
            Text(lockState.isLocked ? "Locked" : "Unlocked")
                .foregroundStyle(lockState.isLocked ? .secondary : .primary)
            Spacer(minLength: 0)
        }
        .font(.caption)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color(nsColor: .separatorColor).opacity(0.15))
    }

    private var apiHostLabel: String {
        guard let session = sessionModel.session else {
            return SessionDisplay.placeholder
        }
        return SessionDisplay.apiURLHost(from: session.apiUrl)
    }
}
