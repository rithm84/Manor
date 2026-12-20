import ManorKit
import SwiftUI

/// Jobs: the pipeline as stage sections or as the application flow, with listings one tap away.
struct JobsTab: View {
  @Environment(AppContext.self) private var context
  @State private var store: JobsStore?

  var body: some View {
    NavigationStack {
      Group {
        if let store { JobsScreen(store: store) } else { ProgressView() }
      }
      .accountToolbar()
    }
    .task {
      if store == nil { store = JobsStore(gateway: context.gateway, today: { [context] in context.today }) }
      store?.start()
    }
  }
}

enum JobsMode: String, CaseIterable, Identifiable {
  case board = "Board", flow = "Flow"
  var id: String { rawValue }
}

enum RoleSheet: Identifiable {
  case create
  case edit(JobRole)
  var id: String {
    switch self {
    case .create: return "create"
    case .edit(let role): return role.id
    }
  }
}

private struct JobsScreen: View {
  let store: JobsStore
  @Environment(AppContext.self) private var context
  @AppStorage("phone.jobs.mode") private var mode = JobsMode.board
  @State private var sheet: RoleSheet?
  @State private var collapsed: Set<JobColumn> = []
  /// The flow is built the first time it's shown, then kept.
  @State private var flowBuilt = false

  var body: some View {
    // Both views stay alive and only the shown one is visible, so switching doesn't rebuild either and stall the
    // switch's animation.
    ZStack {
      board.shown(mode == .board)
      if flowBuilt || mode == .flow {
        JobFlowView(data: store.flowData)
          .shown(mode == .flow)
          .onAppear { flowBuilt = true }
      }
    }
    .navigationTitle(mode.rawValue)
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .principal) {
        Picker("View", selection: $mode) { ForEach(JobsMode.allCases) { Text($0.rawValue).tag($0) } }
          .pickerStyle(.segmented)
          // Sized to its labels, so the glass groups beside it keep their gap on every iPhone width.
          .fixedSize()
      }
      ToolbarItemGroup(placement: .topBarTrailing) {
        NavigationLink { ListingsView(store: store) } label: { Image(systemName: "list.bullet.rectangle") }
          .accessibilityLabel("Listings")
        Button { sheet = .create } label: { Image(systemName: "plus") }.accessibilityLabel("New role")
      }
    }
    .sheet(item: $sheet) { RoleEditorSheet(store: store, mode: $0) }
  }

  /// Stages stack down the page, and a stage with more roles than fit scrolls inside its own card, like the Mac's
  /// columns, so a long stage doesn't push the rest of the board off the screen.
  private var board: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: Space.s4) {
        if let error = store.loadError ?? store.persistError {
          Text(error).font(.subheadline).foregroundStyle(Palette.error).padding(.horizontal, Space.s4)
        }
        ForEach(JobColumn.allCases) { column in
          let cards = store.columns[column] ?? []
          VStack(alignment: .leading, spacing: Space.s2) {
            stageHeader(column, count: cards.count)
            if !collapsed.contains(column) {
              stageCard(column, cards: cards)
                .transition(.opacity)
            }
          }
        }
      }
      .padding(.horizontal, Space.s4)
      .padding(.vertical, Space.s3)
    }
    .background(Color(.systemGroupedBackground))
    .refreshable { await store.reload() }
  }

  /// About three and a half rows: the cut-off row shows the stage scrolls.
  private static let stageHeight: CGFloat = 340

  private func stageHeader(_ column: JobColumn, count: Int) -> some View {
    Button {
      withAnimation(Motion.base) {
        if collapsed.contains(column) { collapsed.remove(column) } else { collapsed.insert(column) }
      }
    } label: {
      HStack(spacing: Space.s2) {
        JobGroupLabel(text: column.label, tone: column.tone, count: count)
        Image(systemName: "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(Palette.inkMuted)
          .rotationEffect(.degrees(collapsed.contains(column) ? -90 : 0))
        Spacer()
      }
      .padding(.horizontal, Space.s4)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityHint(collapsed.contains(column) ? "Shows this stage" : "Hides this stage")
  }

  private func stageCard(_ column: JobColumn, cards: [JobBoardCard]) -> some View {
    let rows = VStack(alignment: .leading, spacing: 0) {
      if cards.isEmpty {
        Text(column.emptyLine).font(.subheadline).foregroundStyle(Palette.inkMuted)
          .padding(.horizontal, Space.s4).padding(.vertical, Space.s3)
      }
      ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
        Button { sheet = .edit(card.role) } label: {
          JobRow(card: card)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Space.s4).padding(.vertical, Space.s3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu { menu(card.role) }
        if index < cards.count - 1 { Divider().padding(.leading, Space.s4) }
      }
    }
    // Short stages take their natural height; longer ones scroll inside the capped card.
    return ViewThatFits(in: .vertical) {
      rows
      ScrollView { rows }.scrollBounceBehavior(.basedOnSize)
    }
    .frame(maxHeight: Self.stageHeight)
    .background(RoundedRectangle(cornerRadius: Radius.cardLarge, style: .continuous).fill(Color(.secondarySystemGroupedBackground)))
    .clipShape(RoundedRectangle(cornerRadius: Radius.cardLarge, style: .continuous))
  }

  @ViewBuilder private func menu(_ role: JobRole) -> some View {
    Menu {
      ForEach(JobStage.allCases) { stage in
        if stage != role.fields.stage {
          Button(stage.label) {
            var fields = role.fields
            fields.stage = stage
            sheet = .edit(JobRole(id: role.id, fields: fields, createdAt: role.createdAt, updatedAt: role.updatedAt, revision: role.revision))
          }
        }
      }
    } label: { Label("Move to", systemImage: "arrow.right.circle") }
    if role.fields.stage == .oa && role.fields.oaCompletedDate == nil {
      Button { Task { await store.markOaDone(role.id) } } label: { Label("Mark OA done", systemImage: "checkmark.circle") }
    }
    if let url = URL(string: role.fields.postingLink), !role.fields.postingLink.isEmpty {
      Button { context.openExternal(url) } label: { Label("Open posting", systemImage: "safari") }
    }
    Divider()
    Button(role: .destructive) { Task { await store.trash(role.id, toasts: context.toasts) } } label: { Label("Delete", systemImage: "trash") }
  }
}

/// A role: company and title, and the date that matters next.
private struct JobRow: View {
  let card: JobBoardCard

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(card.role.fields.company).font(.body.weight(.semibold)).foregroundStyle(Palette.ink)
      Text(card.role.fields.role).font(.subheadline).foregroundStyle(Palette.inkBody).lineLimit(2)
      if !card.detail.isEmpty {
        Text(card.detail)
          .font(.footnote.weight(.medium))
          .foregroundStyle((card.detailTone ?? .neutral).foreground)
          .padding(.horizontal, 7).padding(.vertical, 3)
          .background(RoundedRectangle(cornerRadius: Radius.chip, style: .continuous).fill((card.detailTone ?? .neutral).fill))
      }
    }
    .padding(.vertical, 2)
  }
}

private struct JobGroupLabel: View {
  let text: String
  let tone: JobTone
  let count: Int

  var body: some View {
    HStack(spacing: Space.s2) {
      Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.pillText)
        .padding(.horizontal, Space.s2).padding(.vertical, 3)
        .background(RoundedRectangle(cornerRadius: Radius.chip, style: .continuous).fill(tone.foreground))
      Text("\(count)").font(.subheadline.weight(.medium)).foregroundStyle(Palette.inkMuted).tabular()
    }
    .textCase(nil)
  }
}

extension JobTone {
  var foreground: Color {
    switch self {
    case .today: return Palette.pillToday
    case .tomorrow: return Palette.pillTomorrow
    case .week: return Palette.pillWeek
    case .neutral: return Palette.inkBody
    case .gold: return Palette.gold
    case .plum: return Palette.thisWeekPlum
    case .success: return Palette.success
    case .info: return Palette.frozenInfo
    case .forest: return Palette.forest
    case .overdue: return Palette.pillOverdue
    }
  }

  var fill: Color {
    switch self {
    case .today: return Palette.pillTodayTint
    case .tomorrow: return Palette.pillTomorrowTint
    case .week: return Palette.pillWeekTint
    case .neutral: return Palette.surfaceSoft
    case .gold: return Palette.goldSoft
    case .plum: return Palette.thisWeekPlumTint
    case .success: return Palette.successSoft
    case .info: return Palette.frozenInfoTint
    case .forest: return Palette.forestSoft
    case .overdue: return Palette.pillOverdueTint
    }
  }
}

extension JobColumn {
  var emptyLine: String {
    switch self {
    case .toApply: return "Nothing saved"
    case .applied: return "No applications"
    case .oa: return "No assessments"
    case .interview: return "No interviews"
    case .decided: return "No decisions yet"
    }
  }
}
