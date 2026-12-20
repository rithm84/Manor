import ManorKit
import SwiftUI

/// A small tinted label: a context, an estimate, a priority, a due time.
struct Pill: View {
  let text: String
  var systemImage: String?
  let tone: HomeTone

  var body: some View {
    HStack(spacing: 4) {
      if let systemImage { Image(systemName: systemImage).imageScale(.small) }
      Text(text).lineLimit(1)
    }
    .font(.footnote.weight(.medium))
    .foregroundStyle(tone.foreground)
    .padding(.horizontal, 7)
    .padding(.vertical, 3)
    .background(RoundedRectangle(cornerRadius: Radius.chip, style: .continuous).fill(tone.tint))
  }
}

/// A context's pill: its icon and color, or a neutral pill for a name no context has.
struct ContextPill: View {
  let name: String
  let contexts: [TaskContext]

  var body: some View {
    if let context = contexts.first(where: { $0.name == name }) {
      Pill(text: context.name, systemImage: context.icon.systemImage, tone: HomeTone(context.color))
    } else {
      Pill(text: name, tone: .neutral)
    }
  }
}

/// A section's signature: a solid colored label and a muted count.
struct GroupLabel: View {
  let text: String
  let tone: HomeTone
  var count: Int?

  var body: some View {
    HStack(spacing: Space.s2) {
      Text(text)
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Palette.pillText)
        .padding(.horizontal, Space.s2)
        .padding(.vertical, 3)
        .background(RoundedRectangle(cornerRadius: Radius.chip, style: .continuous).fill(tone.solid))
      if let count {
        Text("\(count)").font(.subheadline.weight(.medium)).foregroundStyle(Palette.inkMuted).tabular()
          .contentTransition(.numericText())
      }
    }
    .textCase(nil)
  }
}

/// Lays children left to right, wrapping onto new lines: the chip rows under a task.
struct FlowLayout: Layout {
  var spacing: CGFloat = 6
  /// The bounds it's placed in can be rounded a fraction of a point narrower than the width it reported, which would
  /// wrap the last item of a full row in placement but not in sizing, overlapping whatever sits below.
  private static let tolerance: CGFloat = 1

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let width = proposal.width ?? .infinity
    var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
    for view in subviews {
      let size = view.sizeThatFits(.unspecified)
      if x > 0, x + size.width > width + Self.tolerance { x = 0; y += row + spacing; row = 0 }
      x += size.width + spacing
      row = max(row, size.height)
      widest = max(widest, x - spacing)
    }
    return CGSize(width: min(widest, width), height: y + row)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
    for view in subviews {
      let size = view.sizeThatFits(.unspecified)
      if x > bounds.minX, x + size.width > bounds.maxX + Self.tolerance { x = bounds.minX; y += row + spacing; row = 0 }
      view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
      x += size.width + spacing
      row = max(row, size.height)
    }
  }
}

/// The account button at the top of every tab: your initial, opening Settings.
struct AccountButton: View {
  @Environment(AppContext.self) private var context
  @State private var showingSettings = false

  var body: some View {
    Button { showingSettings = true } label: {
      Text(String(context.account.name.prefix(1)).uppercased())
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Palette.pillText)
        .frame(width: 30, height: 30)
        .background(Circle().fill(Palette.primary))
    }
    .accessibilityLabel("Settings")
    .sheet(isPresented: $showingSettings) { SettingsSheet() }
  }
}

extension View {
  /// The account button in a tab's top-leading corner.
  func accountToolbar() -> some View {
    toolbar { ToolbarItem(placement: .topBarLeading) { AccountButton() } }
  }
}

extension View {
  /// Keeps a view alive but out of sight, touch, and VoiceOver when it isn't the one shown, so switching back to it
  /// doesn't rebuild it.
  func shown(_ visible: Bool) -> some View {
    opacity(visible ? 1 : 0)
      .allowsHitTesting(visible)
      .accessibilityHidden(!visible)
  }
}
