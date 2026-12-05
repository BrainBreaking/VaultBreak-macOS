import AppKit

@MainActor
enum ApplicationURLHandler {
    static var onOpenURL: ((URL) -> Void)?
}

final class VaultBreakAppDelegate: NSObject, NSApplicationDelegate {
    weak var pushModel: MacPushRegistrationModel?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        Task { @MainActor in
            LoginItemService.applyConsentMigrationIfNeeded()
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            Task { @MainActor in
                ApplicationURLHandler.onOpenURL?(url)
            }
        }
    }

    func application(_ application: NSApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { @MainActor in
            pushModel?.didRegister(deviceToken: deviceToken)
        }
    }

    func application(_ application: NSApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        Task { @MainActor in
            pushModel?.didFailToRegister(error: error)
        }
    }
}
