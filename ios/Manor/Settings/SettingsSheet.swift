import ManorKit
import SwiftUI

/// Settings on iPhone: your account, appearance, and sign-out. Everything else (connections, Alfred, agents) is on
/// the Mac.
struct SettingsSheet: View {
  @Environment(AppContext.self) private var context
  @Environment(\.dismiss) private var dismiss
  @AppStorage(Appearance.key) private var appearance = Appearance.system
  @State private var confirmSignOut = false
  @State private var signOutMessage: String?

  var body: some View {
    NavigationStack {
      Form {
        Section {
          HStack(spacing: Space.s3) {
            Text(String(context.account.name.prefix(1)).uppercased())
              .font(.title3.weight(.semibold))
              .foregroundStyle(Palette.pillText)
              .frame(width: 44, height: 44)
              .background(Circle().fill(Palette.primary))
            VStack(alignment: .leading, spacing: 2) {
              Text(context.account.name).font(.headline)
              Text(context.account.email).font(.subheadline).foregroundStyle(Palette.inkMuted)
            }
          }
          LabeledContent("Time zone", value: TimeZone(identifier: context.account.timezone)?
            .localizedName(for: .generic, locale: .current) ?? context.account.timezone)
        }
        Section("Appearance") {
          Picker("Theme", selection: $appearance) {
            ForEach(Appearance.allCases) { Text($0.label).tag($0) }
          }
          .pickerStyle(.segmented)
        }
        Section {
          Button("Sign out", role: .destructive) { confirmSignOut = true }
          if let signOutMessage { Text(signOutMessage).font(.footnote).foregroundStyle(Palette.error) }
        } footer: {
          Text("Your data stays in your Manor account. Connected agents stay connected.")
        }
        Section {
          LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
        }
      }
      .navigationTitle("Settings")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
      .confirmationDialog("Sign out of Manor?", isPresented: $confirmSignOut, titleVisibility: .visible) {
        Button("Sign out", role: .destructive) {
          Task {
            if let message = await context.session.signOut() { signOutMessage = message } else { dismiss() }
          }
        }
      } message: {
        Text("This iPhone forgets its copy of your account. Sign in with Apple whenever you like.")
      }
    }
  }
}

/// Light, dark, or following the system.
enum Appearance: String, CaseIterable, Identifiable {
  case system, light, dark
  static let key = "phone.appearance"
  var id: String { rawValue }
  var label: String {
    switch self {
    case .system: return "System"
    case .light: return "Light"
    case .dark: return "Dark"
    }
  }
  var colorScheme: ColorScheme? {
    switch self {
    case .system: return nil
    case .light: return .light
    case .dark: return .dark
    }
  }
}
