import SwiftUI
import UserNotifications

@main
struct VaultBreakiOSApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var sessionModel = AppSessionModel()
    @StateObject private var lockState: VaultLockState
    @StateObject private var pushModel = PushRegistrationModel()
    @StateObject private var navigation = AppNavigationModel()

    init() {
        #if DEBUG
        let envUnlock = ProcessInfo.processInfo.environment["VAULTBREAK_MAESTRO_UNLOCK"] == "1"
        // Maestro `launchApp.arguments` → `-VAULTBREAK_MAESTRO_UNLOCK` (+ optional value)
        let argUnlock = ProcessInfo.processInfo.arguments.contains("-VAULTBREAK_MAESTRO_UNLOCK")
        if envUnlock || argUnlock {
            _lockState = StateObject(wrappedValue: VaultLockState(authenticator: AlwaysAllowLocalAuthenticator()))
        } else {
            _lockState = StateObject(wrappedValue: VaultLockState())
        }
        #else
        _lockState = StateObject(wrappedValue: VaultLockState())
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView(
                sessionModel: sessionModel,
                lockState: lockState,
                pushModel: pushModel,
                navigation: navigation
            )
            .environmentObject(sessionModel)
            .environmentObject(lockState)
            .preferredColorScheme(.dark)
            .onAppear {
                appDelegate.sessionModel = sessionModel
                appDelegate.pushModel = pushModel
                appDelegate.navigation = navigation
            }
            .onOpenURL { url in
                switch sessionModel.handleOpenURL(url) {
                case .handoffLink(let token):
                    navigation.selectInbox(pendingHandoffToken: token)
                case .handoffInboxID(let id):
                    navigation.selectInbox(pendingHandoffID: id)
                case .open:
                    navigation.selectInbox()
                default:
                    break
                }
            }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    weak var sessionModel: AppSessionModel?
    weak var pushModel: PushRegistrationModel?
    weak var navigation: AppNavigationModel?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        pushModel?.didRegister(deviceToken: deviceToken)
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        pushModel?.didFailToRegister(error: error)
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if let handoffId = response.notification.request.content.userInfo["handoffId"] as? String,
           !handoffId.isEmpty {
            navigation?.selectInbox(pendingHandoffID: handoffId)
        } else {
            navigation?.selectInbox()
        }
        completionHandler()
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}
