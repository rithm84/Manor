import Observation
import SwiftUI

/// Short notices above the tab bar, optionally with Undo. The same API as the Mac app's, so shared stores can use it.
@MainActor
@Observable
public final class ToastCenter {
  public struct Toast: Identifiable, Equatable {
    public let id = UUID()
    public let message: String
    public let actionLabel: String?
    let action: (() -> Void)?
    public static func == (lhs: Toast, rhs: Toast) -> Bool { lhs.id == rhs.id }
  }

  public private(set) var current: Toast?
  @ObservationIgnored private var dismissal: Task<Void, Never>?

  public init() {}

  /// Shows a notice. With an action (usually Undo) it stays for six seconds, otherwise four.
  public func show(_ message: String, actionLabel: String? = nil, action: (() -> Void)? = nil) {
    let toast = Toast(message: message, actionLabel: actionLabel, action: action)
    current = toast
    dismissal?.cancel()
    dismissal = Task { [weak self] in
      try? await Task.sleep(for: .seconds(action == nil ? 4 : 6))
      if !Task.isCancelled, self?.current == toast { self?.current = nil }
    }
  }

  public func showError(_ error: Error) { show(error.localizedDescription) }

  /// Shows a notice with Undo. `undoManager` is accepted for the Mac's API and unused on iPhone, where Undo is the
  /// toast's button (and shaking, which the system offers in text fields).
  public func showUndoable(_ message: String, undoName: String, undoManager: UndoManager? = nil, undo: @escaping () -> Void) {
    var done = false
    show(message, actionLabel: "Undo") {
      guard !done else { return }
      done = true
      undo()
    }
  }

  public func perform(_ toast: Toast) {
    toast.action?()
    if current == toast { current = nil }
  }

  public func dismiss() { current = nil }
}

/// Draws the current toast above the tab bar as a floating glass capsule.
struct ToastOverlay: View {
  @Environment(ToastCenter.self) private var toasts

  var body: some View {
    VStack {
      Spacer()
      if let toast = toasts.current {
        HStack(spacing: Space.s3) {
          Text(toast.message).font(.subheadline).foregroundStyle(Palette.ink).lineLimit(2)
          Spacer(minLength: 0)
          if let label = toast.actionLabel {
            Button(label) { toasts.perform(toast) }
              .font(.subheadline.weight(.semibold))
              .foregroundStyle(Palette.primary)
          }
        }
        .padding(.horizontal, Space.s4)
        .padding(.vertical, Space.s3)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, Space.s4)
        .padding(.bottom, 96)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .id(toast.id)
        .onTapGesture { toasts.dismiss() }
      }
    }
    .animation(Motion.settle, value: toasts.current)
    .allowsHitTesting(toasts.current != nil)
  }
}

/// The Mac's Edit > Undo registration, with the same API so shared stores compile. iPhone has no Edit menu, so the
/// action runs only from a toast's Undo button.
@MainActor
public final class UndoableAction {
  private var undo: (() -> Void)?

  private init(_ undo: @escaping () -> Void) { self.undo = undo }

  @discardableResult
  public static func register(_ name: String, on manager: UndoManager? = nil, _ undo: @escaping () -> Void) -> UndoableAction {
    UndoableAction(undo)
  }

  /// Runs the undo once.
  public func run() {
    guard let undo else { return }
    self.undo = nil
    undo()
  }
}
