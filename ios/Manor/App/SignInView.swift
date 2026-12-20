import ManorKit
import SwiftUI

/// Sign in with Apple. An Apple ID new to Manor is asked for the invitation password, then signs in again to
/// create the account, as on the Mac.
struct SignInView: View {
  let session: ManorSession
  let initialError: String?
  @State private var password = ""
  @State private var busy = false
  @State private var error: String?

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
        Button(action: submit) {
          HStack(spacing: Space.s2) {
            if busy || session.isAuthenticating { ProgressView().tint(Palette.surfaceCanvas) }
            else { Image(systemName: "apple.logo") }
            Text(busy || session.isAuthenticating ? "Connecting…" : "Continue with Apple")
          }
          .font(.headline)
          .frame(maxWidth: .infinity, minHeight: 50)
          .foregroundStyle(Palette.surfaceCanvas)
          .background(Capsule().fill(Palette.ink))
        }
        .disabled(busy || (inviting && password.isEmpty))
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

  private func submit() {
    busy = true
    error = nil
    Task {
      defer { busy = false }
      do {
        if inviting { try await session.redeemInvitation(password: password) } else { try await session.signInWithApple() }
        password = ""
      } catch {
        self.error = error.localizedDescription
      }
    }
  }
}
