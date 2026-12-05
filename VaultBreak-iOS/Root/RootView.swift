import SwiftUI

struct RootView: View {
    @ObservedObject var sessionModel: AppSessionModel
    @ObservedObject var lockState: VaultLockState
    @ObservedObject var pushModel: PushRegistrationModel
    @ObservedObject var navigation: AppNavigationModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if sessionModel.isSignedIn {
                signedInTabs
            } else {
                SignInView(sessionModel: sessionModel)
            }
        }
        .onAppear {
            pushModel.attach(sessionModel: sessionModel)
            if sessionModel.isSignedIn {
                pushModel.requestAndRegister()
            }
        }
        .onChange(of: sessionModel.isSignedIn) { _, signedIn in
            if signedIn {
                pushModel.attach(sessionModel: sessionModel)
                pushModel.requestAndRegister()
                lockState.lock()
            } else {
                lockState.lock()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                lockState.lock()
            }
        }
    }

    private var signedInTabs: some View {
        TabView(selection: $navigation.selectedTab) {
            SecretsListView(sessionModel: sessionModel, lockState: lockState)
                .accessibilityIdentifier("tab.secrets.content")
                .tabItem {
                    Label("Secrets", systemImage: "key.fill")
                        .accessibilityIdentifier("tab.secrets")
                }
                .tag(AppNavigationModel.Tab.secrets)

            InboxListView(sessionModel: sessionModel, lockState: lockState, navigation: navigation)
                .accessibilityIdentifier("tab.inbox.content")
                .tabItem {
                    Label("Inbox", systemImage: "tray.fill")
                        .accessibilityIdentifier("tab.inbox")
                }
                .tag(AppNavigationModel.Tab.inbox)

            AccountView(sessionModel: sessionModel, lockState: lockState, pushModel: pushModel)
                .tabItem { Label("Account", systemImage: "person.crop.circle") }
                .tag(AppNavigationModel.Tab.account)
        }
        .tint(BrainBreakingTheme.accent)
    }
}
