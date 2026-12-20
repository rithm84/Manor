import ManorKit
import SwiftUI

/// Manor for iPhone: the same account and records as the Mac app, laid out for a phone.
@main
struct ManorPhoneApp: App {
  @State private var model = PhoneModel()

  init() { NavigationTitleStyle.apply() }

  var body: some Scene {
    WindowGroup {
      RootView()
        .environment(model)
        .task { await model.start() }
        // Sign-in returns on the build's scheme (`manor-staging://auth/callback`), as does a developer sign-in link.
        .onOpenURL { url in Task { await model.session?.completeSignIn(from: url) } }
    }
  }
}

/// The app-wide state: the session and, once signed in, the account's context.
@MainActor
@Observable
final class PhoneModel {
  let session: ManorSession?
  let configError: String?
  let toasts = ToastCenter()
  private(set) var context: AppContext?

  init() {
    do {
      let session = ManorSession(config: try AppConfig.load())
      MirrorModule.install(on: session)
      NotesPhoneRuntime.install(on: session)
      self.session = session
      configError = nil
    } catch {
      session = nil
      configError = error.localizedDescription
    }
  }

  func start() async {
    await session?.start()
  }

  /// The signed-in account's context, kept while the same account stays signed in.
  func context(for account: ManorAccount) -> AppContext? {
    guard let session, let gateway = session.gateway else { return nil }
    if let context, context.account.id == account.id, context.gateway === gateway {
      if context.account != account { context.account = account }
      return context
    }
    let created = AppContext(session: session, gateway: gateway, account: account, toasts: toasts)
    context = created
    return created
  }
}
