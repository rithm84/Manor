import Alfred
import AppKit
import Carbon.HIToolbox
import SwiftUI

/// Hosts Alfred while enabled. In Prep mode, Dock quit and Command-Q hide Manor and leave Alfred listening.
/// The menu can reopen Manor or quit for real. System shutdown and updates always quit.
@MainActor @Observable
final class AlfredBridge {
  static let shared = AlfredBridge()

  private weak var model: AppModel?
  private var openWindow: OpenWindowAction?
  /// Set by "Quit Manor" and the updater so the next terminate goes through.
  private var allowsQuit = false
  /// Windows hidden by a Dock quit, shown again by "Open Manor".
  private var hiddenWindows: [NSWindow] = []

  private static let enabledKey = "manor.alfred.enabled"
  var isEnabled = UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true {
    didSet {
      guard oldValue != isEnabled else { return }
      UserDefaults.standard.set(isEnabled, forKey: Self.enabledKey)
      if isEnabled {
        AlfredHost.shared.start()
      } else {
        AlfredDialogModel.shared.close()
        AlfredDialogModel.shared.assistant.stop()
        AlfredHost.shared.stop()
      }
    }
  }

  private init() {}

  func start() {
    let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "Manor"
    AlfredHost.shared.configure(.init(
      appName: name,
      openManor: { [weak self] in self?.openManor() },
      openSettings: { [weak self] in self?.openSettings() },
      quitManor: { [weak self] in self?.quit() },
      handleInApp: { action in AlfredDialogModel.shared.handleHotkey(action) }
    ))
    if isEnabled { AlfredHost.shared.start() }
  }

  /// The main window registers itself so Alfred can reopen it and navigate to Settings.
  func attach(model: AppModel, openWindow: OpenWindowAction) {
    self.model = model
    self.openWindow = openWindow
  }

  /// Lets the next terminate through (the updater's relaunch); `false` withdraws it if the install failed.
  func allowQuit(_ allowed: Bool = true) { allowsQuit = allowed }

  func quit() {
    allowsQuit = true
    NSApp.terminate(nil)
  }

  // MARK: Termination

  func terminateReply() -> NSApplication.TerminateReply {
    guard !allowsQuit, AlfredHost.shared.keepsRunningWhenManorQuits, !Self.isSystemQuit else { return .terminateNow }
    hideManor()
    return .terminateCancel
  }

  /// Logout, restart, and shutdown send a quit Apple event with a reason; a Dock quit and Command-Q don't.
  private static var isSystemQuit: Bool {
    guard let event = NSAppleEventManager.shared().currentAppleEvent,
          event.eventClass == kCoreEventClass, event.eventID == kAEQuitApplication else { return false }
    return event.attributeDescriptor(forKeyword: AEKeyword(kAEQuitReason)) != nil
  }

  private func hideManor() {
    hiddenWindows = NSApp.windows.filter { $0.isVisible && !($0 is NSPanel) && $0.canBecomeMain }
    for window in hiddenWindows { window.orderOut(nil) }
    NSApp.setActivationPolicy(.accessory)
  }

  // MARK: Reopening

  func openManor() {
    if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
    let windows = hiddenWindows.isEmpty ? NSApp.windows.filter { !($0 is NSPanel) && $0.canBecomeMain } : hiddenWindows
    hiddenWindows = []
    if !windows.isEmpty {
      windows.forEach { $0.makeKeyAndOrderFront(nil) }
    } else {
      openWindow?(id: "main")
    }
    NSApp.activate()
  }

  /// Opening Manor again (Finder, Spotlight, or the Dock) while it's hidden brings the window back.
  func handleReopen() -> Bool {
    guard NSApp.activationPolicy() != .regular || !hiddenWindows.isEmpty else { return true }
    openManor()
    return false
  }

  private func openSettings() {
    openManor()
    guard let context = model?.context else { return }
    context.navigate(to: .settings)
    context.linkTarget = (.settings, ["alfred"], [:])
  }
}

/// Hands the main window's `openWindow` action and the app model to the bridge.
struct AlfredWindowHook: View {
  let model: AppModel
  @Environment(\.openWindow) private var openWindow

  var body: some View {
    Color.clear.frame(width: 0, height: 0)
      .onAppear { AlfredBridge.shared.attach(model: model, openWindow: openWindow) }
  }
}
