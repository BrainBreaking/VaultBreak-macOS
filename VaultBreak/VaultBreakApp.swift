import AppKit
import SwiftUI

@main
struct VaultBreakApp: App {
    @NSApplicationDelegateAdaptor(VaultBreakAppDelegate.self) private var appDelegate
    @StateObject private var sessionModel: AppSessionModel
    @StateObject private var vaultLock: VaultLockState
    @StateObject private var handoffModel: HandoffAttentionModel
    @StateObject private var pushModel: MacPushRegistrationModel

    init() {
        let session = AppSessionModel()
        let vaultLock = VaultLockState()
        session.onOpenVault = {
            MiniConsolePresenter.open(sessionModel: session, lockState: vaultLock)
        }
        ApplicationURLHandler.onOpenURL = { url in
            Task { @MainActor in
                let action = session.handleOpenURL(url)
                MiniConsolePresenter.routeIncomingURLAction(action, sessionModel: session, lockState: vaultLock)
            }
        }
        _sessionModel = StateObject(wrappedValue: session)
        _vaultLock = StateObject(wrappedValue: vaultLock)
        _handoffModel = StateObject(wrappedValue: HandoffAttentionModel(sessionModel: session))
        _pushModel = StateObject(wrappedValue: MacPushRegistrationModel())
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarContentView(
                model: sessionModel,
                lockState: vaultLock,
                handoffModel: handoffModel,
                pushModel: pushModel
            )
                .onAppear {
                    appDelegate.pushModel = pushModel
                    pushModel.attach(sessionModel: sessionModel)
                    if sessionModel.isSignedIn {
                        pushModel.requestAndRegister()
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    sessionModel.reload()
                }
        } label: {
            MenuBarExtraLabel(model: sessionModel, lockState: vaultLock, handoffModel: handoffModel)
        }
        .menuBarExtraStyle(.window)
    }
}
