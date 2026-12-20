import AuthenticationServices
import CryptoKit
import ManorKit
import SwiftUI

/// Sign in with Apple through the system's native sheet. An Apple ID new to Manor is asked for the invitation password,
/// then signs in again with the same Apple sign-in to create the account, as on the Mac.
struct SignInView: View {
  let session: ManorSession
  let initialError: String?
  @State private var password = ""
  @State private var busy = false
  @State private var error: String?
  /// The raw nonce for the sheet in flight; Apple signs its SHA-256 into the token, and Supabase checks the pair.
  @State private var nonce = ""
  @Environment(\.colorScheme) private var colorScheme

  private var inviting: Bool { session.pendingInvitation != nil }

  var body: some View {
    VStack(spacing: Space.s6) {
      Spacer()
      ManorLogo(width: 64)
      VStack(spacing: Space.s2) {
        Text(inviting ? "Make yourself at home." : "Welcome to Manor.")
          .font(.display(.largeTitle)).foregroundStyle(Palette.ink).multilineTextAlignment(.center)
        Text(inviting ? "This Apple ID is new to Manor. Enter your invitation password to create your account."
                      : "Your plans, notes, and daily perspective. Together in one place.")
          .font(.body).foregroundStyle(Palette.inkMuted).multilineTextAlignment(.center)
      }
      Spacer()
      VStack(spacing: Space.s3) {
        if inviting {
          SecureField("Invitation password", text: $password)
            .textContentType(.password)
            .padding(Space.s4)
            .background(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).fill(Palette.surfaceSoft))
        }
        if inviting {
          Button(action: redeem) {
            HStack(spacing: Space.s2) {
              if busy || session.isAuthenticating { ProgressView().tint(Palette.surfaceCanvas) }
              Text(busy || session.isAuthenticating ? "Creating your account…" : "Create account")
            }
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(Palette.surfaceCanvas)
            .background(Capsule().fill(Palette.ink))
          }
          .disabled(busy || password.isEmpty)
        } else {
          SignInWithAppleButton(.continue) { request in
            nonce = Self.randomNonce()
            request.requestedScopes = [.fullName, .email]
            request.nonce = Self.sha256(nonce)
          } onCompletion: { result in
            completeApple(result)
          }
          .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
          .frame(height: 50)
          .clipShape(Capsule())
          .disabled(busy || session.isAuthenticating)
          .overlay { if busy || session.isAuthenticating { ProgressView() } }
        }
        if inviting {
          Button("Use a different Apple ID") { session.cancelInvitation(); password = ""; error = nil }
            .font(.subheadline.weight(.medium))
        }
        if let error {
          Text(error).font(.footnote).foregroundStyle(Palette.error).multilineTextAlignment(.center)
        }
      }
    }
    .padding(.horizontal, Space.s6)
    .padding(.bottom, Space.s6)
    .background(Palette.surfaceCanvas.ignoresSafeArea())
    .onAppear { error = initialError }
  }

  private func completeApple(_ result: Result<ASAuthorization, Error>) {
    switch result {
    case .success(let authorization):
      guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
            let data = credential.identityToken, let token = String(data: data, encoding: .utf8) else {
        error = "Apple didn't finish signing you in. Try again."
        return
      }
      let raw = nonce
      run { try await session.signInWithApple(idToken: token, nonce: raw) }
    case .failure(let failure):
      guard let code = (failure as? ASAuthorizationError)?.code else { error = failure.localizedDescription; return }
      switch code {
      case .canceled: return
      case .notInteractive, .failed, .invalidResponse, .unknown:
        // Usually Apple's sign-in service not being reachable, as on networks that filter Apple's servers.
        error = "Apple couldn't sign you in right now. Try again in a moment, or on another network."
      default:
        error = "Apple couldn't sign you in. Try again."
      }
    }
  }

  private func redeem() {
    run {
      try await session.redeemInvitation(password: password)
      password = ""
    }
  }

  private func run(_ work: @escaping () async throws -> Void) {
    busy = true
    error = nil
    Task {
      defer { busy = false }
      do { try await work() } catch { self.error = error.localizedDescription }
    }
  }

  /// 32 random characters from a URL-safe alphabet.
  static func randomNonce() -> String {
    let alphabet = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-._")
    var bytes = [UInt8](repeating: 0, count: 32)
    _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
    return String(bytes.map { alphabet[Int($0) % alphabet.count] })
  }

  static func sha256(_ value: String) -> String {
    SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
  }
}
