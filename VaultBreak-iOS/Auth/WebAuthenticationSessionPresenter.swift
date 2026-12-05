import AuthenticationServices
import UIKit

@MainActor
protocol WebAuthenticationCancelling: AnyObject {
    func cancel()
}

@MainActor
protocol WebAuthenticationStarting: AnyObject {
    @discardableResult
    func start(
        url: URL,
        callbackScheme: String,
        completion: @escaping @MainActor (Result<URL, Error>) -> Void
    ) throws -> WebAuthenticationCancelling
}

enum WebAuthenticationSessionStartError: Error {
    case couldNotStart
    case missingCallback
}

@MainActor
final class WebAuthenticationSessionPresenter: NSObject, WebAuthenticationStarting,
    ASWebAuthenticationPresentationContextProviding
{
    func start(
        url: URL,
        callbackScheme: String,
        completion: @escaping @MainActor (Result<URL, Error>) -> Void
    ) throws -> WebAuthenticationCancelling {
        let session = ASWebAuthenticationSession(url: url, callbackURLScheme: callbackScheme) { callback, error in
            Task { @MainActor in
                if let callback {
                    completion(.success(callback))
                } else if let error {
                    completion(.failure(error))
                } else {
                    completion(.failure(WebAuthenticationSessionStartError.missingCallback))
                }
            }
        }
        session.presentationContextProvider = self
        session.prefersEphemeralWebBrowserSession = false
        guard session.start() else {
            throw WebAuthenticationSessionStartError.couldNotStart
        }
        return WebAuthenticationSessionHandle(session: session)
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let key = scenes.flatMap(\.windows).first(where: \.isKeyWindow) {
            return key
        }
        return scenes.flatMap(\.windows).first ?? ASPresentationAnchor()
    }
}

@MainActor
private final class WebAuthenticationSessionHandle: WebAuthenticationCancelling {
    private var session: ASWebAuthenticationSession?

    init(session: ASWebAuthenticationSession) {
        self.session = session
    }

    func cancel() {
        session?.cancel()
        session = nil
    }
}
