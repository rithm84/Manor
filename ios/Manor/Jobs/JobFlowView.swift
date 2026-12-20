import ManorKit
import SwiftUI

/// The application flow as a Sankey diagram, drawn top to bottom so the stages stack down the phone and the width
/// only has to hold the branches. Each stage's count is written on it; tapping a stage highlights its paths.
struct JobFlowView: View {
  let data: JobFlowData
  @State private var selected: JobFlowStage?

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Space.s4) {
        if data.isEmpty {
          ContentUnavailableView("No applications yet", systemImage: "point.3.connected.trianglepath.dotted",
                                 description: Text("Once you apply to roles, their path through each stage shows here."))
        } else {
          Text(summary).font(.subheadline).foregroundStyle(Palette.inkMuted).tabular()
          GeometryReader { proxy in
            diagram(size: proxy.size)
          }
          .frame(height: CGFloat(max(4, depth)) * 120)
          .padding(.bottom, Self.labelLine)
          legend
        }
      }
      .padding(Space.s4)
    }
    // The board's background, so switching between the two doesn't flash the whole screen.
    .background(Color(.systemGroupedBackground))
  }

  /// How many levels the flow has, which sets the chart's height. Counted from the links rather than a full layout.
  private var depth: Int {
    var level: [JobFlowStage: Int] = [:]
    var changed = true
    while changed {
      changed = false
      for link in data.links where (level[link.target] ?? 0) < (level[link.source] ?? 0) + 1 {
        level[link.target] = (level[link.source] ?? 0) + 1
        changed = true
      }
    }
    return (level.values.max() ?? 0) + 1
  }

  private var summary: String {
    let responded = data.links.filter { $0.source == .applied && $0.target == .responded }.reduce(0) { $0 + $1.value }
    return "\(data.applicationTotal), \(responded) responded"
  }

  /// Lays out left to right at the transposed size, then swaps x and y, so the flow runs downward.
  private func diagram(size: CGSize) -> some View {
    let layout = JobFlowLayout(data: data, size: CGSize(width: size.height, height: size.width),
                               nodeWidth: 10, nodePadding: 18, horizontalInset: 28, verticalInset: 8)
    let swap = CGAffineTransform(a: 0, b: 1, c: 1, d: 0, tx: 0, ty: 0)
    let lowered = Self.loweredLabels(layout.nodes.map { ($0.stage, $0.rect.applying(swap)) })
    return ZStack(alignment: .topLeading) {
      Canvas { context, _ in
        for ribbon in layout.ribbons {
          let path = Path(JobFlowLayout.path(for: ribbon)).applying(swap)
          let lit = selected == nil || ribbon.link.source == selected || ribbon.link.target == selected
          context.fill(path, with: .color(ribbon.link.target.tone.opacity(lit ? 0.32 : 0.08)))
        }
        for node in layout.nodes {
          let rect = node.rect.applying(swap)
          context.fill(Path(roundedRect: rect, cornerRadius: 3), with: .color(node.stage.tone.opacity(selected == nil || selected == node.stage ? 1 : 0.35)))
        }
      }
      ForEach(layout.nodes) { node in
        let rect = node.rect.applying(swap)
        VStack(spacing: 0) {
          Text(node.stage.label).font(.footnote.weight(.semibold)).foregroundStyle(Palette.ink)
          Text("\(node.value)").font(.footnote).foregroundStyle(Palette.inkMuted).tabular()
        }
        .padding(.horizontal, 6).padding(.vertical, 2)
        .background(RoundedRectangle(cornerRadius: Radius.chip, style: .continuous).fill(Palette.surfaceCanvas.opacity(0.9)))
        .fixedSize()
        .position(x: rect.midX, y: rect.maxY + 18 + (lowered.contains(node.stage) ? Self.labelLine : 0))
        .onTapGesture { withAnimation(Motion.base) { selected = selected == node.stage ? nil : node.stage } }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(node.stage.label): \(node.value) \(node.stage.unit(node.value))")
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel("Application flow")
  }

  /// The height of one label line: a lowered label sits this far below the usual spot.
  static let labelLine: CGFloat = 40
  /// The narrowest center-to-center spacing that keeps two labels from touching.
  private static let labelSpacing: CGFloat = 92

  /// Stages whose label drops a line, so labels under close nodes on one level don't overlap. Each label takes
  /// whichever line has more room since the last label on it.
  static func loweredLabels(_ nodes: [(JobFlowStage, CGRect)]) -> Set<JobFlowStage> {
    var lowered: Set<JobFlowStage> = []
    let levels = Dictionary(grouping: nodes) { Int($0.1.minY.rounded()) }
    for level in levels.values {
      var lastTop = -CGFloat.infinity, lastLow = -CGFloat.infinity
      for (stage, rect) in level.sorted(by: { $0.1.midX < $1.1.midX }) {
        let x = rect.midX
        if x - lastTop >= labelSpacing || x - lastTop >= x - lastLow {
          lastTop = x
        } else {
          lowered.insert(stage)
          lastLow = x
        }
      }
    }
    return lowered
  }

  private var legend: some View {
    let entries: [(String, JobFlowStage)] = [("Waiting", .noResponse), ("Responded", .responded), ("OA", .oa), ("Interviews", .interview1), ("Rejected", .rejected)]
    return FlowLayout(spacing: Space.s3) {
      ForEach(entries, id: \.0) { entry in
        HStack(spacing: 5) {
          RoundedRectangle(cornerRadius: 2).fill(entry.1.tone).frame(width: 9, height: 9)
          Text(entry.0).font(.footnote).foregroundStyle(Palette.inkMuted)
        }
      }
    }
  }
}

extension JobFlowStage {
  /// The node and ribbon color of a stage, as on the Mac.
  var tone: Color {
    switch self {
    case .applied, .noResponse: return Palette.scaleResting
    case .responded, .offer: return Palette.completion
    case .oa: return Palette.chartOa
    case .interview1, .interview2, .interview3: return Palette.thisWeekPlum
    case .rejected: return Palette.overdueError
    }
  }
}
