import AppKit
import Foundation
import UserNotifications

@MainActor
final class MacPushRegistrationModel: ObservableObject {
    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published private(set) var lastError: String?
    @Published private(set) var deviceTokenHex: String?

    private weak var sessionModel: AppSessionModel?

    func attach(sessionModel: AppSessionModel) {
        self.sessionModel = sessionModel
    }

    func requestAndRegister() {
        Task {
            let center = UNUserNotificationCenter.current()
            do {
                let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
                let settings = await center.notificationSettings()
                authorizationStatus = settings.authorizationStatus
                guard granted else { return }
                NSApplication.shared.registerForRemoteNotifications()
            } catch {
                lastError = error.localizedDescription
            }
        }
    }

    func didRegister(deviceToken: Data) {
        let hex = deviceToken.map { String(format: "%02x", $0) }.joined()
        deviceTokenHex = hex
        sessionModel?.lastApnsToken = hex
        Task {
            guard let client = try? sessionModel?.makeAPIClient() else { return }
            do {
                try await client.registerApnsDevice(token: hex, platform: "macos")
                lastError = nil
            } catch {
                lastError = "Could not register for push"
            }
        }
    }

    func didFailToRegister(error: Error) {
        lastError = error.localizedDescription
    }
}