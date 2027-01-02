import AuthenticationServices
import CryptoKit
import Foundation

/// One Apple sign-in attempt. Apple signs the hashed nonce into its token and Supabase checks it
/// against the raw one, so a stolen token can't be replayed.
struct AppleSignIn: Equatable, Sendable {
    let nonce: String

    init(nonce: String = AppleSignIn.randomNonce()) {
        self.nonce = nonce
    }

    var hashedNonce: String {
        SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    func prepare(_ request: ASAuthorizationAppleIDRequest) {
        request.requestedScopes = [.email]
        request.nonce = hashedNonce
    }

    /// Nil when the person closed Apple's sheet, which isn't an error.
    static func identityToken(from result: Result<ASAuthorization, Error>) throws -> String? {
        switch result {
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let data = credential.identityToken,
                  let token = String(data: data, encoding: .utf8)
            else { throw failed }
            return token
        case .failure(let error):
            if (error as? ASAuthorizationError)?.code == .canceled { return nil }
            throw failed
        }
    }

    private static let failed = APIError(
        status: 0, code: "sign_in", message: "Apple sign-in didn't work. Try again."
    )

    private static func randomNonce() -> String {
        // SystemRandomNumberGenerator is cryptographically secure on Apple platforms.
        (0..<32).map { _ in String(format: "%02x", UInt8.random(in: .min ... .max)) }.joined()
    }
}
