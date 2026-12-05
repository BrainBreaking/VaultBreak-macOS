import SwiftUI

struct SignInView: View {
    @ObservedObject var sessionModel: AppSessionModel
    @StateObject private var signIn = DeviceSignInModel()

    var body: some View {
        ZStack {
            BrainBreakingTheme.ink.ignoresSafeArea()
            VStack(spacing: 24) {
                Spacer()
                Text("VaultBreak")
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(BrainBreakingTheme.sand)
                Text("Pocket vault for secrets and handoffs.")
                    .font(.subheadline)
                    .foregroundStyle(BrainBreakingTheme.muted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)

                content

                Spacer()
            }
            .padding()
        }
    }

    @ViewBuilder
    private var content: some View {
        switch signIn.state {
        case .idle:
            Button("Sign in") {
                signIn.start { try sessionModel.applySession($0) }
            }
            .buttonStyle(AccentButtonStyle())
        case .starting:
            ProgressView("Starting…")
                .tint(BrainBreakingTheme.accent)
                .foregroundStyle(BrainBreakingTheme.sand)
        case .waiting(let userCode):
            VStack(spacing: 12) {
                Text("Confirm code")
                    .foregroundStyle(BrainBreakingTheme.muted)
                Text(userCode)
                    .font(.title.monospaced().weight(.semibold))
                    .foregroundStyle(BrainBreakingTheme.sand)
                Text("Complete sign-in in the browser window.")
                    .font(.caption)
                    .foregroundStyle(BrainBreakingTheme.muted)
                    .multilineTextAlignment(.center)
                Button("Cancel", role: .cancel) { signIn.cancel() }
                    .foregroundStyle(BrainBreakingTheme.muted)
            }
        case .failed(let message):
            VStack(spacing: 12) {
                Text(message)
                    .foregroundStyle(BrainBreakingTheme.accent)
                    .multilineTextAlignment(.center)
                Button("Try again") {
                    signIn.start { try sessionModel.applySession($0) }
                }
                .buttonStyle(AccentButtonStyle())
            }
        }
    }
}

struct AccentButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(BrainBreakingTheme.sand)
            .padding(.horizontal, 28)
            .padding(.vertical, 12)
            .background(configuration.isPressed ? BrainBreakingTheme.accentHover : BrainBreakingTheme.accent)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
