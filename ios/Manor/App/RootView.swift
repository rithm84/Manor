import ManorKit
import SwiftUI

/// Starting, signed out, or signed in: the session decides which screen shows.
struct RootView: View {
  @Environment(PhoneModel.self) private var model
  @AppStorage(Appearance.key) private var appearance = Appearance.system

  var body: some View {
    Group {
      if let session = model.session {
        switch session.state {
        case .starting:
          ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).background(Palette.surfaceCanvas)
        case .signedOut(let message):
          SignInView(session: session, initialError: message)
        case .signedIn(let account):
          if let context = model.context(for: account) {
            MainTabs()
              .environment(context)
              .id(account.id)
          } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
          }
        }
      } else {
        ContentUnavailableView("Manor isn't configured", systemImage: "exclamationmark.triangle",
                               description: Text(model.configError ?? "This build has no Manor backend."))
      }
    }
    .environment(model.toasts)
    .overlay { ToastOverlay().environment(model.toasts) }
    .tint(Palette.primary)
    .preferredColorScheme(appearance.colorScheme)
  }
}

/// The five sections, in a native tab bar that shrinks while you scroll.
struct MainTabs: View {
  @Environment(AppContext.self) private var context
  @AppStorage("phone.tab") private var tab = PhoneTab.home

  var body: some View {
    TabView(selection: $tab) {
      Tab("Home", systemImage: "house", value: PhoneTab.home) { HomeTab() }
      Tab("Tracking", systemImage: "checkmark.circle", value: PhoneTab.tracking) { TrackingTab() }
      Tab("Focus", systemImage: "timer", value: PhoneTab.focus) { FocusTab() }
      Tab("Jobs", systemImage: "briefcase", value: PhoneTab.jobs) { JobsTab() }
      Tab("Library", systemImage: "books.vertical", value: PhoneTab.library) { LibraryTab() }
    }
    .tabBarMinimizeBehavior(.onScrollDown)
    // A running or paused timer stays one tap away on every tab.
    .tabViewBottomAccessory(isEnabled: context.pomodoro.active != nil) {
      FocusAccessory { tab = .focus }
    }
    .task { await context.pomodoro.run(context: context) }
  }
}

enum PhoneTab: String { case home, tracking, focus, jobs, library }
